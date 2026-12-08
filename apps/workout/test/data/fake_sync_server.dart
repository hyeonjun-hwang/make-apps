import 'package:app_core/app_core.dart';
import 'package:workout/data/local/default_exercises.dart';
import 'package:workout/data/sync/sync_api.dart';
import 'package:workout/data/sync/sync_models.dart';

/// 메모리 LWW 서버(§3.2·§3.3 규칙을 단순하게 흉내 냄).
class FakeSyncServer {
  FakeSyncServer({bool seedDefaults = true}) {
    if (seedDefaults) {
      for (final e in defaultExercises) {
        _put(SyncTables.exercises, {
          'id': e.id,
          'user_id': null,
          'name': e.name,
          'body_part': e.bodyPart.wire,
          'record_type': e.recordType.wire,
          'is_hidden': false,
          'created_at': '2026-11-02T00:00:00.000Z',
          'updated_at': '2026-11-02T00:00:00.000Z',
          'deleted_at': null,
        });
      }
    }
  }

  final tables = {for (final t in SyncTables.all) t: <String, JsonRow>{}};
  int _seq = 0;

  /// pull 한 페이지 최대 행 수(테스트에서 줄여 페이지 넘김 확인).
  int pageSize = 500;

  /// 이 id들은 invalid_value로 거부.
  final rejectIds = <String>{};

  /// 받은 push 본문 기록.
  final pushes = <PushPayload>[];

  void _put(String table, JsonRow row) {
    tables[table]![row['id'] as String] = {...row, 'server_seq': ++_seq};
  }

  List<JsonRow> rowsOf(String table, String userId) =>
      tables[table]!.values.where((r) => r['user_id'] == userId).toList();

  PushResult push(String userId, PushPayload payload) {
    pushes.add(payload);
    final applied = <String>[];
    final ignored = <String>[];
    final rejected = <RejectedRow>[];
    for (final table in SyncTables.all) {
      for (final row in payload.rowsOf(table)) {
        final id = row['id'] as String;
        if (rejectIds.contains(id)) {
          rejected.add(
            RejectedRow(
              table: table,
              id: id,
              code: 'invalid_value',
              message: '저장할 수 없는 값이 있어요',
            ),
          );
          continue;
        }
        final existing = tables[table]![id];
        if (existing != null && existing['user_id'] != userId) {
          rejected.add(
            RejectedRow(
              table: table,
              id: id,
              code: 'forbidden',
              message: '수정할 수 없는 기록이에요',
            ),
          );
          continue;
        }
        if (table == SyncTables.workouts) {
          final clash = tables[table]!.values.any(
            (r) =>
                r['user_id'] == userId &&
                r['workout_date'] == row['workout_date'] &&
                r['id'] != id,
          );
          if (clash) {
            rejected.add(
              RejectedRow(
                table: table,
                id: id,
                code: 'workout_date_conflict',
                message: '같은 날짜의 기록이 이미 있어요',
              ),
            );
            continue;
          }
        }
        final incomingAt = msFromIso(row['updated_at']);
        if (existing != null &&
            msFromIso(existing['updated_at']) >= incomingAt) {
          ignored.add(id);
          continue;
        }
        _put(table, {
          ...row,
          'user_id': userId,
          if (existing != null) 'created_at': existing['created_at'],
        });
        applied.add(id);
      }
    }
    return PushResult(applied: applied, ignored: ignored, rejected: rejected);
  }

  PullResult pull(String userId, int since, int limit) {
    final size = limit < pageSize ? limit : pageSize;
    final all =
        <({String table, JsonRow row})>[
          for (final table in SyncTables.all)
            for (final r in tables[table]!.values)
              if ((r['server_seq'] as int) > since &&
                  (r['user_id'] == userId ||
                      (table == SyncTables.exercises && r['user_id'] == null)))
                (table: table, row: r),
        ]..sort(
          (a, b) => (a.row['server_seq'] as int).compareTo(
            b.row['server_seq'] as int,
          ),
        );
    final page = all.take(size).toList();
    List<JsonRow> of(String t) => [
      for (final p in page)
        if (p.table == t) p.row,
    ];
    return PullResult(
      exercises: of(SyncTables.exercises),
      workouts: of(SyncTables.workouts),
      workoutExercises: of(SyncTables.workoutExercises),
      sets: of(SyncTables.sets),
      nextCursor: page.isEmpty ? since : page.last.row['server_seq'] as int,
      hasMore: all.length > size,
    );
  }
}

enum FailMode { none, beforeApply, afterApply }

/// 한 사용자로 [FakeSyncServer]에 붙는 [WorkoutSyncApi]. 실패를 흉내 낼 수 있다.
class FakeSyncApi implements WorkoutSyncApi {
  FakeSyncApi(this.server, this.userId);

  final FakeSyncServer server;
  String userId;

  bool offline = false;
  bool unauthorized = false;
  FailMode failNextPush = FailMode.none;
  int pullCalls = 0;

  /// push 결과를 돌려주기 직전에 부른다(전송 중 수정 흉내).
  Future<void> Function()? beforePushResponse;

  void _check() {
    if (offline) throw const NetworkException();
    if (unauthorized) throw const UnauthorizedException();
  }

  @override
  Future<PushResult> push(PushPayload payload) async {
    _check();
    final mode = failNextPush;
    failNextPush = FailMode.none;
    if (mode == FailMode.beforeApply) throw const NetworkException();
    // JSON 왕복으로 실제 직렬화 형식을 확인한다.
    final result = server.push(userId, PushPayload.fromJson(payload.toJson()));
    if (mode == FailMode.afterApply) throw const NetworkException();
    final hook = beforePushResponse;
    beforePushResponse = null;
    if (hook != null) await hook();
    return PushResult.fromJson(result.toJson());
  }

  @override
  Future<PullResult> pull({required int since, int limit = 500}) async {
    _check();
    pullCalls++;
    return PullResult.fromJson(server.pull(userId, since, limit).toJson());
  }
}
