import 'dart:async';
import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../domain/domain.dart';
import '../local/workout_database.dart';
import 'sync_api.dart';
import 'sync_models.dart';

/// 폰 DB ↔ 서버 동기화(행 단위 LWW + 소프트 삭제 + server_seq 커서 pull).
///
/// - push: `is_dirty`이고 거부되지 않은 행을 exercises(내 종목만) → workouts →
///   workout_exercises → sets 순서로 최대 500행씩 보낸다. 응답의
///   applied+ignored 중 **보낼 때와 updated_at이 같은 행만** dirty를 푼다
///   (보내는 사이 다시 고친 행은 다음 번에 또 보냄). rejected는
///   `sync_rejected=true`로 표시하고 더 보내지 않는다.
/// - pull: `pull_cursor`부터 has_more가 false가 될 때까지. 로컬 dirty 행은
///   서버 쪽 updated_at이 더 늦을 때만 덮어쓴다. 페이지마다 같은 트랜잭션에서
///   커서를 저장한다.
/// - 실패: NetworkException → offline, UnauthorizedException → authRequired
///   (+[onAuthExpired]), 그 외 → error. offline/error는 5초부터 두 배씩(최대 5분)
///   자동 재시도.
class SyncEngine implements SyncService {
  SyncEngine({
    required this.db,
    required this.api,
    required this.clock,
    this.currentUserId,
    this.onAuthExpired,
    this.debounce = const Duration(seconds: 3),
    this.retryBaseDelay = const Duration(seconds: 5),
    this.maxRetryDelay = const Duration(minutes: 5),
    this.autoRetry = true,
  }) {
    _pendingSub = db.watchPendingCount().listen(
      (n) => _emit(_status.copyWith(pendingCount: n)),
      onError: (Object _) {},
    );
    db.readSyncState().then((state) {
      final ms = state.lastSyncedAtMs;
      if (ms != null && _status.lastSyncedAt == null) {
        _emit(_status.copyWith(lastSyncedAt: _localFromMs(ms)));
      }
    }, onError: (Object _) {});
  }

  static const maxPushRows = 500;
  static const maxPushRounds = 20;
  static const _maxPullPages = 10000;

  final WorkoutDatabase db;
  final WorkoutSyncApi api;
  final Clock clock;

  /// 로그인 사용자 id. 주어졌는데 null을 돌려주면(로그아웃 상태) 동기화하지 않는다.
  final String? Function()? currentUserId;

  /// 토큰 갱신 후에도 401일 때(세션 만료) 부른다.
  final Future<void> Function()? onAuthExpired;

  final Duration debounce;
  final Duration retryBaseDelay;
  final Duration maxRetryDelay;
  final bool autoRetry;

  final _controller = StreamController<SyncStatus>.broadcast();
  SyncStatus _status = SyncStatus.initial;
  StreamSubscription<int>? _pendingSub;
  Future<void>? _running;
  bool _rerun = false;
  Timer? _debounceTimer;
  Timer? _retryTimer;
  int _failures = 0;
  bool _disposed = false;

  /// 로그아웃 정리 때 올라간다. 진행 중이던 동기화가 정리 뒤에 데이터를
  /// 다시 쓰지 않도록, 네트워크 응답을 받은 뒤 이 값이 바뀌었으면 버린다.
  int _epoch = 0;

  SyncStatus get status => _status;

  @override
  Stream<SyncStatus> watchStatus() => Stream.multi((controller) {
    controller.add(_status);
    final sub = _controller.stream.listen(controller.add);
    controller.onCancel = sub.cancel;
  });

  /// 로컬 쓰기 뒤에 부른다: [debounce](기본 3초) 뒤 동기화.
  void scheduleSync() {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () => unawaited(syncNow()));
  }

  @override
  Future<void> syncNow() {
    if (_disposed) return Future.value();
    final running = _running;
    if (running != null) {
      _rerun = true;
      return running;
    }
    _debounceTimer?.cancel();
    final future = _loop().whenComplete(() => _running = null);
    _running = future;
    return future;
  }

  /// 로그인 사용자가 정해졌을 때: 다른 사용자의 기록이 있으면 지우고 주인을 바꾼 뒤 동기화.
  Future<void> onSignedIn(String userId) async {
    try {
      await db.ensureOwner(userId);
    } catch (e) {
      debugPrint('[sync] 주인 확인 실패: $e');
    }
    await syncNow();
  }

  /// 로그아웃·계정 삭제 정리 훅: 예약된 동기화 취소 + 기본 종목 외 모든 행 삭제
  /// + 동기화 상태 초기화.
  Future<void> resetForSignOut() async {
    _epoch++;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _failures = 0;
    await db.clearUserData();
    _emit(
      SyncStatus(phase: SyncPhase.idle, pendingCount: _status.pendingCount),
    );
  }

  /// 테스트용: push 없이 pull만 실행한다(예외는 그대로 던짐).
  @visibleForTesting
  Future<void> debugPullOnly() => _pull(_epoch);

  Future<void> dispose() async {
    _disposed = true;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    await _pendingSub?.cancel();
    await _controller.close();
  }

  // ───────────────────────── 실행

  Future<void> _loop() async {
    do {
      _rerun = false;
      await _runOnce();
    } while (_rerun && !_disposed);
  }

  Future<void> _runOnce() async {
    final userIdOf = currentUserId;
    if (userIdOf != null) {
      final userId = userIdOf();
      if (userId == null) return;
      try {
        await db.ensureOwner(userId);
      } catch (e) {
        debugPrint('[sync] 주인 확인 실패: $e');
      }
    }
    final epoch = _epoch;
    _retryTimer?.cancel();
    _emit(_status.copyWith(phase: SyncPhase.syncing));
    try {
      await _push(epoch);
      await _pull(epoch);
      if (epoch != _epoch) return;
      final nowMs = clock.now().toUtc().millisecondsSinceEpoch;
      await db.writeSyncState(SyncStateCompanion(lastSyncedAtMs: Value(nowMs)));
      _failures = 0;
      _emit(
        _status.copyWith(
          phase: SyncPhase.idle,
          lastSyncedAt: _localFromMs(nowMs),
        ),
      );
    } on NetworkException {
      _emit(_status.copyWith(phase: SyncPhase.offline));
      _scheduleRetry();
    } on UnauthorizedException {
      _emit(_status.copyWith(phase: SyncPhase.authRequired));
      try {
        await onAuthExpired?.call();
      } catch (e) {
        debugPrint('[sync] 세션 만료 처리 실패: $e');
      }
    } catch (e, st) {
      debugPrint('[sync] 동기화 실패: $e\n$st');
      _emit(_status.copyWith(phase: SyncPhase.error));
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (!autoRetry || _disposed) return;
    _failures++;
    final factor = math.pow(2, math.min(_failures - 1, 16)).toInt();
    var delay = retryBaseDelay * factor;
    if (delay > maxRetryDelay) delay = maxRetryDelay;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => unawaited(syncNow()));
  }

  void _emit(SyncStatus status) {
    if (_disposed || status == _status) return;
    _status = status;
    _controller.add(status);
  }

  static DateTime _localFromMs(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms);

  // ───────────────────────── push

  Future<void> _push(int epoch) async {
    for (var round = 0; round < maxPushRounds; round++) {
      final batch = await _collectDirty();
      if (batch.payload.isEmpty) return;
      final result = await api.push(batch.payload);
      if (epoch != _epoch) return;
      await db.transaction(() async {
        final done = {...result.applied, ...result.ignored};
        for (final table in SyncTables.all) {
          final snapshot = batch.snapshot[table]!;
          for (final MapEntry(key: id, value: updatedAt) in snapshot.entries) {
            if (done.contains(id)) await _markClean(table, id, updatedAt);
          }
        }
        for (final r in result.rejected) {
          final id = r.id;
          if (id == null) continue;
          debugPrint('[sync] 서버가 거부함 ${r.table}/$id: ${r.code} ${r.message}');
          final tables = SyncTables.all.contains(r.table)
              ? [r.table]
              : SyncTables.all.where((t) => batch.snapshot[t]!.containsKey(id));
          for (final table in tables) {
            await _markRejected(table, id);
          }
        }
      });
    }
  }

  Future<({PushPayload payload, Map<String, Map<String, int>> snapshot})>
  _collectDirty() async {
    var remaining = maxPushRows;
    final snapshot = {for (final t in SyncTables.all) t: <String, int>{}};

    final exercises =
        await (db.select(db.exercises)
              ..where(
                (t) =>
                    t.isDirty.equals(true) &
                    t.syncRejected.equals(false) &
                    t.isCustom.equals(true),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])
              ..limit(remaining))
            .get();
    remaining -= exercises.length;
    final workouts = remaining <= 0
        ? <WorkoutRow>[]
        : await (db.select(db.workouts)
                ..where(
                  (t) => t.isDirty.equals(true) & t.syncRejected.equals(false),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])
                ..limit(remaining))
              .get();
    remaining -= workouts.length;
    final entries = remaining <= 0
        ? <WorkoutExerciseRow>[]
        : await (db.select(db.workoutExercises)
                ..where(
                  (t) => t.isDirty.equals(true) & t.syncRejected.equals(false),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])
                ..limit(remaining))
              .get();
    remaining -= entries.length;
    final sets = remaining <= 0
        ? <SetRow>[]
        : await (db.select(db.sets)
                ..where(
                  (t) => t.isDirty.equals(true) & t.syncRejected.equals(false),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])
                ..limit(remaining))
              .get();

    for (final r in exercises) {
      snapshot[SyncTables.exercises]![r.id] = r.updatedAtMs;
    }
    for (final r in workouts) {
      snapshot[SyncTables.workouts]![r.id] = r.updatedAtMs;
    }
    for (final r in entries) {
      snapshot[SyncTables.workoutExercises]![r.id] = r.updatedAtMs;
    }
    for (final r in sets) {
      snapshot[SyncTables.sets]![r.id] = r.updatedAtMs;
    }
    return (
      payload: PushPayload(
        exercises: [for (final r in exercises) RowJson.exercise(r)],
        workouts: [for (final r in workouts) RowJson.workout(r)],
        workoutExercises: [for (final r in entries) RowJson.workoutExercise(r)],
        sets: [for (final r in sets) RowJson.set(r)],
      ),
      snapshot: snapshot,
    );
  }

  Future<void> _markClean(String table, String id, int updatedAtMs) =>
      db.customUpdate(
        'UPDATE $table SET is_dirty = 0 WHERE id = ? AND updated_at_ms = ?',
        variables: [Variable.withString(id), Variable.withInt(updatedAtMs)],
        updates: {_tableFor(table)},
      );

  Future<void> _markRejected(String table, String id) => db.customUpdate(
    'UPDATE $table SET is_dirty = 0, sync_rejected = 1 WHERE id = ?',
    variables: [Variable.withString(id)],
    updates: {_tableFor(table)},
  );

  TableInfo<Table, Object?> _tableFor(String table) => switch (table) {
    SyncTables.exercises => db.exercises,
    SyncTables.workouts => db.workouts,
    SyncTables.workoutExercises => db.workoutExercises,
    _ => db.sets,
  };

  // ───────────────────────── pull

  Future<void> _pull(int epoch) async {
    for (var page = 0; page < _maxPullPages; page++) {
      final since = (await db.readSyncState()).pullCursor;
      final result = await api.pull(since: since);
      if (epoch != _epoch) return;
      await db.transaction(() async {
        for (final j in result.exercises) {
          await _apply(
            db.exercises,
            j,
            RowJson.exerciseCompanion,
            (t) => t.id,
            (r) => (r.isDirty, r.updatedAtMs),
          );
        }
        for (final j in result.workouts) {
          await _apply(
            db.workouts,
            j,
            RowJson.workoutCompanion,
            (t) => t.id,
            (r) => (r.isDirty, r.updatedAtMs),
          );
        }
        for (final j in result.workoutExercises) {
          await _apply(
            db.workoutExercises,
            j,
            RowJson.workoutExerciseCompanion,
            (t) => t.id,
            (r) => (r.isDirty, r.updatedAtMs),
          );
        }
        for (final j in result.sets) {
          await _apply(
            db.sets,
            j,
            RowJson.setCompanion,
            (t) => t.id,
            (r) => (r.isDirty, r.updatedAtMs),
          );
        }
        await db.writeSyncState(
          SyncStateCompanion(pullCursor: Value(result.nextCursor)),
        );
      });
      if (!result.hasMore || result.nextCursor <= since) return;
    }
  }

  /// 로컬 없음 → 삽입 / 로컬 not dirty → 덮어쓰기 /
  /// 로컬 dirty → 서버 updated_at이 더 늦을 때만 덮어쓰고 dirty 해제.
  Future<void> _apply<T extends Table, R>(
    TableInfo<T, R> table,
    JsonRow json,
    Insertable<R> Function(JsonRow) toCompanion,
    GeneratedColumn<String> Function(T) idColumn,
    (bool, int) Function(R) dirtyAndUpdated,
  ) async {
    final Insertable<R> companion;
    try {
      companion = toCompanion(json);
    } catch (e) {
      debugPrint('[sync] 받은 행을 읽을 수 없음 ${table.actualTableName}: $e');
      return;
    }
    final id = json['id'] as String;
    final local = await (db.select(
      table,
    )..where((t) => idColumn(t).equals(id))).getSingleOrNull();
    if (local != null) {
      final (dirty, localUpdated) = dirtyAndUpdated(local);
      if (dirty && msFromIso(json['updated_at']) <= localUpdated) return;
    }
    await db.into(table).insertOnConflictUpdate(companion);
  }
}
