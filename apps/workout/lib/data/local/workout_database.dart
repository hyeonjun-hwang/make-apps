import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'default_exercises.dart';
import 'tables.dart';

export 'tables.dart';

part 'workout_database.g.dart';

/// 폰(로컬) DB. 화면은 이 DB만 읽고, 서버와는 동기화 엔진이 맞춘다.
///
/// 테이블을 바꾸면 `melos run gen:workout`으로 `workout_database.g.dart`를
/// 다시 만들고 git에 올린다. 출시 후 바꿀 때는 [schemaVersion]을 올리고
/// [migration]의 `onUpgrade`에 변경을 적는다.
@DriftDatabase(tables: [Exercises, Workouts, WorkoutExercises, Sets, SyncState])
class WorkoutDatabase extends _$WorkoutDatabase {
  WorkoutDatabase(super.executor);

  /// 앱용: 폰 저장소의 `workout` DB 파일을 연다.
  factory WorkoutDatabase.open() =>
      WorkoutDatabase(driftDatabase(name: 'workout'));

  static const _syncStateId = 1;

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      for (final sql in const [
        'CREATE INDEX workouts_date_idx ON workouts (workout_date)',
        'CREATE INDEX workout_exercises_workout_idx ON workout_exercises (workout_id)',
        'CREATE INDEX workout_exercises_exercise_idx ON workout_exercises (exercise_id)',
        'CREATE INDEX sets_workout_exercise_idx ON sets (workout_exercise_id)',
      ]) {
        await customStatement(sql);
      }
      await _insertDefaultExercises();
      await into(syncState)
          .insert(const SyncStateCompanion(id: Value(_syncStateId)));
    },
  );

  Future<void> _insertDefaultExercises() async {
    final ts = defaultExercisesTimestampMs;
    await batch((b) {
      b.insertAll(exercises, [
        for (final e in defaultExercises)
          ExercisesCompanion.insert(
            id: e.id,
            name: e.name,
            bodyPart: e.bodyPart.wire,
            recordType: e.recordType.wire,
            isCustom: const Value(false),
            createdAtMs: ts,
            updatedAtMs: ts,
          ),
      ], mode: InsertMode.insertOrIgnore);
    });
  }

  // ── 동기화 상태

  Future<SyncStateRow> readSyncState() async {
    final row = await (select(
      syncState,
    )..where((t) => t.id.equals(_syncStateId))).getSingleOrNull();
    if (row != null) return row;
    await into(syncState).insert(
      const SyncStateCompanion(id: Value(_syncStateId)),
      mode: InsertMode.insertOrIgnore,
    );
    return const SyncStateRow(id: _syncStateId, pullCursor: 0);
  }

  Future<void> writeSyncState(SyncStateCompanion values) async {
    await readSyncState();
    await (update(
      syncState,
    )..where((t) => t.id.equals(_syncStateId))).write(values);
  }

  /// 아직 서버에 안 보낸 행 수(거부된 행 제외).
  Stream<int> watchPendingCount() {
    final query = customSelect(
      'SELECT '
      '(SELECT COUNT(*) FROM exercises WHERE is_dirty = 1 AND sync_rejected = 0 AND is_custom = 1) + '
      '(SELECT COUNT(*) FROM workouts WHERE is_dirty = 1 AND sync_rejected = 0) + '
      '(SELECT COUNT(*) FROM workout_exercises WHERE is_dirty = 1 AND sync_rejected = 0) + '
      '(SELECT COUNT(*) FROM sets WHERE is_dirty = 1 AND sync_rejected = 0) AS n',
      readsFrom: {exercises, workouts, workoutExercises, sets},
    );
    return query.watchSingle().map((row) => row.read<int>('n'));
  }

  /// 로그아웃·다른 사용자 로그인 때: 기본 종목 외 모든 행 삭제 + 동기화 상태 초기화.
  Future<void> clearUserData() => transaction(() async {
    await delete(sets).go();
    await delete(workoutExercises).go();
    await delete(workouts).go();
    await (delete(exercises)..where((t) => t.isCustom.equals(true))).go();
    await _insertDefaultExercises();
    await writeSyncState(
      const SyncStateCompanion(
        ownerUserId: Value(null),
        pullCursor: Value(0),
        lastSyncedAtMs: Value(null),
      ),
    );
  });

  /// 로그인한 사용자가 이 DB의 주인과 다르면 정리한 뒤 주인을 바꾼다.
  /// 정리했으면 true.
  Future<bool> ensureOwner(String userId) => transaction(() async {
    final state = await readSyncState();
    if (state.ownerUserId == userId) return false;
    final cleared = state.ownerUserId != null;
    if (cleared) await clearUserData();
    await writeSyncState(SyncStateCompanion(ownerUserId: Value(userId)));
    return cleared;
  });
}
