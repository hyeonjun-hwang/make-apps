import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/data/local/workout_database.dart';
import 'package:workout/data/sync/sync_engine.dart';
import 'package:workout/data/sync/sync_models.dart';
import 'package:workout/domain/domain.dart';

import 'fake_sync_server.dart';
import 'test_helpers.dart';

/// 폰 한 대 + 동기화 엔진.
class SyncedDevice extends Device {
  SyncedDevice(FakeSyncServer server, {required String super.userId, super.now})
    : api = FakeSyncApi(server, userId) {
    engine = SyncEngine(
      db: db,
      api: api,
      clock: clock,
      currentUserId: _currentUser,
      onAuthExpired: () async => authExpiredCalls++,
      autoRetry: false,
    );
  }

  final FakeSyncApi api;

  String? _currentUser() => userId;
  late final SyncEngine engine;
  int authExpiredCalls = 0;

  Future<SyncStatus> statusWhere(bool Function(SyncStatus) test) =>
      engine.watchStatus().firstWhere(test).timeout(const Duration(seconds: 5));

  @override
  Future<void> close() async {
    await engine.dispose();
    await super.close();
  }
}

final today = DateTime(2026, 11, 2);

Future<String> recordSet(
  Device d,
  DateTime date,
  String exerciseId,
  double? kg,
  int reps,
) async {
  await d.workouts.addExercises(date, [exerciseId]);
  final entry = (await d.workouts.getDay(date))!.entries.last;
  final s = await d.workouts.addSet(entry.id);
  await d.workouts.updateSet(s.id, weightKg: kg, reps: reps);
  await d.workouts.setCompleted(s.id, completed: true);
  return s.id;
}

Future<int> dirtyCount(WorkoutDatabase db) async {
  final rows = await db
      .customSelect(
        'SELECT (SELECT COUNT(*) FROM workouts WHERE is_dirty = 1) + '
        '(SELECT COUNT(*) FROM workout_exercises WHERE is_dirty = 1) + '
        '(SELECT COUNT(*) FROM sets WHERE is_dirty = 1) + '
        '(SELECT COUNT(*) FROM exercises WHERE is_dirty = 1) AS n',
      )
      .getSingle();
  return rows.read<int>('n');
}

void main() {
  late FakeSyncServer server;
  final devices = <SyncedDevice>[];

  SyncedDevice device({String userId = 'user-1', DateTime? now}) {
    final d = SyncedDevice(server, userId: userId, now: now);
    devices.add(d);
    return d;
  }

  setUp(() => server = FakeSyncServer());
  tearDown(() async {
    for (final d in devices) {
      await d.close();
    }
    devices.clear();
  });

  test('push 페이로드 형식(§3.2): 4개 키, user_id 없음, ISO UTC 밀리초, 내 종목만', () async {
    final d = device();
    final custom = await d.exercises.createCustom(
      name: '케이블 풀오버',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
    );
    await recordSet(d, today, benchId, 42.5, 10);
    await d.engine.syncNow();

    final json = server.pushes.first.toJson();
    expect(
      json.keys,
      containsAll(['exercises', 'workouts', 'workout_exercises', 'sets']),
    );
    final p = server.pushes.first;
    expect(p.exercises.map((r) => r['id']), [custom.id]);
    final iso = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$');
    expect(p.exercises.single.keys.toSet(), {
      'id',
      'name',
      'body_part',
      'record_type',
      'is_hidden',
      'created_at',
      'updated_at',
      'deleted_at',
    });
    final w = p.workouts.single;
    expect(w.keys.toSet(), {
      'id',
      'workout_date',
      'memo',
      'created_at',
      'updated_at',
      'deleted_at',
    });
    expect(w['workout_date'], '2026-11-02');
    expect(w['id'], workoutIdFor('user-1', today));
    expect(w['updated_at'], matches(iso));
    expect(p.workoutExercises.single.keys.toSet(), {
      'id',
      'workout_id',
      'exercise_id',
      'position',
      'created_at',
      'updated_at',
      'deleted_at',
    });
    final s = p.sets.single;
    expect(s.keys.toSet(), {
      'id',
      'workout_exercise_id',
      'position',
      'weight_kg',
      'reps',
      'is_completed',
      'created_at',
      'updated_at',
      'deleted_at',
    });
    expect((s['weight_kg'], s['reps'], s['is_completed']), (42.5, 10, true));
    expect(s['deleted_at'], isNull);
    for (final row in [
      ...p.exercises,
      ...p.workouts,
      ...p.workoutExercises,
      ...p.sets,
    ]) {
      expect(row.containsKey('user_id'), isFalse);
      expect(row.containsKey('server_seq'), isFalse);
    }
    expect(await dirtyCount(d.db), 0);
    expect(d.engine.status.phase, SyncPhase.idle);
    expect(d.engine.status.lastSyncedAt, isNotNull);
  });

  test('applied·ignored 뒤 dirty 해제, 전송 중 수정된 행은 다시 보낸다', () async {
    final d = device();
    final setId = await recordSet(d, today, benchId, 40, 10);
    d.api.beforePushResponse = () async {
      d.tick();
      await d.workouts.updateSet(setId, weightKg: 45, reps: 10);
      final row = await (d.db.select(
        d.db.sets,
      )..where((t) => t.id.equals(setId))).getSingle();
      expect(row.isDirty, isTrue);
    };
    await d.engine.syncNow();
    expect(server.pushes, hasLength(2));
    expect(server.pushes[1].sets.single['weight_kg'], 45.0);
    expect(server.tables[SyncTables.sets]![setId]!['weight_kg'], 45.0);
    expect(await dirtyCount(d.db), 0);
  });

  test('ignored(서버가 더 최신)도 dirty를 풀고, pull로 서버 값을 받는다', () async {
    final d = device();
    final setId = await recordSet(d, today, benchId, 40, 10);
    await d.engine.syncNow();
    // 다른 기기가 더 나중에 고친 값을 서버에 직접 넣는다
    final serverRow = Map<String, Object?>.from(
      server.tables[SyncTables.sets]![setId]!,
    );
    server.push(
      'user-1',
      PushPayload(
        sets: [
          {
              ...serverRow,
              'weight_kg': 60.0,
              'updated_at': '2030-01-01T00:00:00.000Z',
            }
            ..remove('server_seq')
            ..remove('user_id'),
        ],
      ),
    );
    // 이 기기는 옛 시각으로 수정
    await d.workouts.updateSet(setId, weightKg: 50, reps: 10);
    await d.engine.syncNow();
    expect(await dirtyCount(d.db), 0);
    final local = (await d.workouts.getDay(today))!.entries.single.sets.single;
    expect(local.weightKg, 60);
  });

  test('rejected 행은 대기 건수에서 빠지고 나머지는 정상 반영', () async {
    final d = device();
    final setId = await recordSet(d, today, benchId, 40, 10);
    server.rejectIds.add(setId);
    await d.engine.syncNow();
    final row = await (d.db.select(
      d.db.sets,
    )..where((t) => t.id.equals(setId))).getSingle();
    expect((row.syncRejected, row.isDirty), (true, false));
    expect(server.tables[SyncTables.sets]![setId], isNull);
    expect(server.rowsOf(SyncTables.workouts, 'user-1'), hasLength(1));
    expect(server.rowsOf(SyncTables.workoutExercises, 'user-1'), hasLength(1));
    final status = await d.statusWhere((s) => s.pendingCount == 0);
    expect(status.phase, SyncPhase.idle);
    // 다시 동기화해도 거부된 행은 안 보낸다
    final before = server.pushes.length;
    await d.engine.syncNow();
    expect(server.pushes.length, before);
  });

  test('pull은 has_more가 끝날 때까지 페이지를 넘기고 커서를 저장한다', () async {
    final a = device();
    for (var i = 0; i < 5; i++) {
      await recordSet(a, DateTime(2026, 10, 20 + i), benchId, 40, 10);
    }
    await a.engine.syncNow();

    server.pageSize = 7;
    final b = device();
    await b.engine.syncNow();
    expect(b.api.pullCalls, greaterThan(5));
    final maxSeq = server.tables.values
        .expand((t) => t.values)
        .map((r) => r['server_seq'] as int)
        .reduce((x, y) => x > y ? x : y);
    expect((await b.db.readSyncState()).pullCursor, maxSeq);
    for (var i = 0; i < 5; i++) {
      expect(
        (await b.workouts.getDay(DateTime(2026, 10, 20 + i)))
            ?.entries
            .single
            .sets
            .single
            .weightKg,
        40,
      );
    }
    expect(await b.db.select(b.db.exercises).get(), hasLength(54));
    // 다음 pull은 커서 이후만
    final calls = b.api.pullCalls;
    await b.engine.syncNow();
    expect(b.api.pullCalls, calls + 1);
  });

  group('pull LWW', () {
    Future<(SyncedDevice, String)> setup() async {
      final a = device();
      final setId = await recordSet(a, today, benchId, 40, 10);
      await a.engine.syncNow();
      return (a, setId);
    }

    void serverEdit(String setId, double kg, String updatedAt) {
      final row =
          Map<String, Object?>.from(server.tables[SyncTables.sets]![setId]!)
            ..remove('server_seq')
            ..remove('user_id');
      server.push(
        'user-1',
        PushPayload(
          sets: [
            {...row, 'weight_kg': kg, 'updated_at': updatedAt},
          ],
        ),
      );
    }

    test('로컬에 없으면 삽입', () async {
      await setup();
      final b = device();
      await b.engine.debugPullOnly();
      expect(
        (await b.workouts.getDay(today))?.entries.single.sets.single.weightKg,
        40,
      );
    });

    test('로컬이 dirty 아니면 덮어쓴다', () async {
      final (a, setId) = await setup();
      serverEdit(setId, 55, '2026-11-02T05:00:00.000Z');
      await a.engine.debugPullOnly();
      expect(
        (await a.workouts.getDay(today))!.entries.single.sets.single.weightKg,
        55,
      );
    });

    test('로컬이 dirty면 서버가 더 늦을 때만 덮어쓰고 dirty 해제', () async {
      final (a, setId) = await setup();
      await a.workouts.updateSet(setId, weightKg: 45, reps: 10);
      serverEdit(setId, 50, '2020-01-01T00:00:00.000Z'); // 로컬보다 이른 서버 값

      await a.engine.debugPullOnly();
      var row = await (a.db.select(
        a.db.sets,
      )..where((t) => t.id.equals(setId))).getSingle();
      expect(
        (row.weightKg, row.isDirty),
        (45.0, true),
        reason: '서버가 더 이르면 로컬 유지',
      );

      serverEdit(setId, 70, '2030-01-01T00:00:00.000Z');
      await a.engine.debugPullOnly();
      row = await (a.db.select(
        a.db.sets,
      )..where((t) => t.id.equals(setId))).getSingle();
      expect((row.weightKg, row.isDirty), (70.0, false));
    });
  });

  group('두 기기', () {
    test('A 기록 → B에 보인다', () async {
      final a = device();
      final b = device();
      await recordSet(a, today, benchId, 40, 10);
      await a.engine.syncNow();
      await b.engine.syncNow();
      final day = await b.workouts.getDay(today);
      expect(day?.entries.single.exercise.id, benchId);
      expect(day?.id, workoutIdFor('user-1', today));
    });

    test('둘 다 오프라인으로 같은 날 다른 종목 → 둘 다 보인다(같은 workout id)', () async {
      final a = device();
      final b = device(now: DateTime(2026, 11, 2, 10));
      a.api.offline = true;
      b.api.offline = true;
      await recordSet(a, today, benchId, 40, 10);
      await recordSet(b, today, squatId, 100, 5);
      await a.engine.syncNow();
      expect(a.engine.status.phase, SyncPhase.offline);
      a.api.offline = false;
      b.api.offline = false;
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();
      for (final d in [a, b]) {
        final day = (await d.workouts.getDay(today))!;
        expect(day.id, workoutIdFor('user-1', today));
        expect(day.entries.map((e) => e.exercise.id).toSet(), {
          benchId,
          squatId,
        });
      }
      expect(server.rowsOf(SyncTables.workouts, 'user-1'), hasLength(1));
    });

    test('같은 세트를 다르게 수정 → 나중 값이 이긴다', () async {
      final a = device();
      final b = device();
      final setId = await recordSet(a, today, benchId, 40, 10);
      await a.engine.syncNow();
      await b.engine.syncNow();
      a.tick(const Duration(minutes: 1));
      await a.workouts.updateSet(setId, weightKg: 50, reps: 10);
      b.clock.value = a.clock.value.add(const Duration(minutes: 1));
      await b.workouts.updateSet(setId, weightKg: 60, reps: 8);
      await b.engine.syncNow();
      await a.engine.syncNow();
      await b.engine.syncNow();
      for (final d in [a, b]) {
        final s = (await d.workouts.getDay(today))!.entries.single.sets.single;
        expect((s.weightKg, s.reps), (60.0, 8));
      }
    });

    test('삭제가 전파된다', () async {
      final a = device();
      final b = device();
      await recordSet(a, today, benchId, 40, 10);
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(await b.workouts.getDay(today), isNotNull);
      a.tick();
      await a.workouts.deleteDay(today);
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(await b.workouts.getDay(today), isNull);
      expect(
        await b.workouts.watchWorkoutDates(from: today, to: today).first,
        isEmpty,
      );
    });
  });

  group('push 도중 네트워크 오류', () {
    for (final mode in [FailMode.beforeApply, FailMode.afterApply]) {
      test('$mode → 중복·유실 없이 다음 sync에 완료', () async {
        final d = device();
        await recordSet(d, today, benchId, 40, 10);
        await recordSet(d, DateTime(2026, 11, 1), squatId, 100, 5);
        d.api.failNextPush = mode;
        await d.engine.syncNow();
        expect(d.engine.status.phase, SyncPhase.offline);
        expect(await dirtyCount(d.db), greaterThan(0));
        await d.engine.syncNow();
        expect(d.engine.status.phase, SyncPhase.idle);
        expect(await dirtyCount(d.db), 0);
        expect(server.rowsOf(SyncTables.workouts, 'user-1'), hasLength(2));
        expect(
          server.rowsOf(SyncTables.workoutExercises, 'user-1'),
          hasLength(2),
        );
        expect(server.rowsOf(SyncTables.sets, 'user-1'), hasLength(2));
      });
    }
  });

  group('상태', () {
    test('오프라인 + 대기 N건', () async {
      final d = device();
      d.api.offline = true;
      await recordSet(d, today, benchId, 40, 10);
      await d.engine.syncNow();
      final status = await d.statusWhere(
        (s) => s.phase == SyncPhase.offline && s.pendingCount > 0,
      );
      expect(status.pendingCount, 3); // workout + 종목 + 세트
    });

    test('401 → authRequired + 세션 만료 처리, 폰 기록은 그대로', () async {
      final d = device();
      await recordSet(d, today, benchId, 40, 10);
      d.api.unauthorized = true;
      await d.engine.syncNow();
      expect(d.engine.status.phase, SyncPhase.authRequired);
      expect(d.authExpiredCalls, 1);
      expect(await d.workouts.getDay(today), isNotNull);
    });

    test('로그아웃 상태면 동기화하지 않는다', () async {
      final d = device();
      d.userId = null;
      await d.engine.syncNow();
      expect(server.pushes, isEmpty);
      expect(d.api.pullCalls, 0);
    });

    test('실행 중에 syncNow를 또 부르면 끝난 뒤 한 번 더 돈다', () async {
      final d = device();
      await recordSet(d, today, benchId, 40, 10);
      final first = d.engine.syncNow();
      final second = d.engine.syncNow();
      await Future.wait([first, second]);
      expect(d.api.pullCalls, 2);
    });

    test('syncNow는 예상 못한 오류도 던지지 않고 error 상태', () async {
      final d = device();
      await recordSet(d, today, benchId, 40, 10);
      d.api.beforePushResponse = () async => throw StateError('boom');
      await d.engine.syncNow();
      expect(d.engine.status.phase, SyncPhase.error);
    });
  });

  group('정리', () {
    test('로그아웃 정리 훅은 기본 종목만 남긴다', () async {
      final d = device();
      await d.exercises.createCustom(
        name: '내 운동',
        bodyPart: BodyPart.other,
        recordType: RecordType.repsOnly,
      );
      await recordSet(d, today, benchId, 40, 10);
      await d.engine.syncNow();
      await d.engine.resetForSignOut();
      expect(await d.db.select(d.db.workouts).get(), isEmpty);
      expect(await d.db.select(d.db.workoutExercises).get(), isEmpty);
      expect(await d.db.select(d.db.sets).get(), isEmpty);
      final ex = await d.db.select(d.db.exercises).get();
      expect(ex, hasLength(54));
      expect(ex.every((e) => !e.isCustom), isTrue);
      final state = await d.db.readSyncState();
      expect(
        (state.ownerUserId, state.pullCursor, state.lastSyncedAtMs),
        (null, 0, null),
      );
      expect(d.engine.status.lastSyncedAt, isNull);
    });

    test('다른 사용자가 로그인하면 이전 사용자 기록을 지운다', () async {
      final d = device();
      await recordSet(d, today, benchId, 40, 10);
      await d.engine.syncNow();
      expect((await d.db.readSyncState()).ownerUserId, 'user-1');

      d.userId = 'user-2';
      d.api.userId = 'user-2';
      await d.engine.onSignedIn('user-2');
      expect(await d.workouts.getDay(today), isNull);
      expect((await d.db.readSyncState()).ownerUserId, 'user-2');
      expect(server.rowsOf(SyncTables.workouts, 'user-2'), isEmpty);
    });

    test('같은 사용자가 다시 로그인하면 기록을 지우지 않는다', () async {
      final d = device();
      d.api.offline = true;
      await recordSet(d, today, benchId, 40, 10);
      await d.engine.onSignedIn('user-1');
      expect(await d.db.ensureOwner('user-1'), isFalse);
      expect(await d.workouts.getDay(today), isNotNull);
    });
  });

  test('pull로 받은 내 종목은 is_custom, 기본 종목은 아님', () async {
    final a = device();
    final custom = await a.exercises.createCustom(
      name: '케이블 풀오버',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
    );
    await a.engine.syncNow();
    final b = device();
    await b.engine.syncNow();
    final mine = await b.exercises.watchCustomExercises().first;
    expect(mine.map((e) => e.id), [custom.id]);
    final bench = await (b.db.select(
      b.db.exercises,
    )..where((t) => t.id.equals(benchId))).getSingle();
    expect(bench.isCustom, isFalse);
    expect(Value(bench.isDirty), const Value(false));
  });
}
