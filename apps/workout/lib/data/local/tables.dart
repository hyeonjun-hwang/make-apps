import 'package:drift/drift.dart';

// 폰(로컬) DB 테이블. 서버 테이블(apps/backend/migrations/0001_workout.sql)과
// 같은 컬럼 + 동기화용 컬럼. 로컬엔 user_id가 없다(한 폰 = 한 사용자).
// 타임스탬프는 UTC epoch 밀리초 int, 날짜는 'YYYY-MM-DD' text.

/// 동기화용 공통 컬럼.
mixin SyncColumns on Table {
  IntColumn get createdAtMs => integer()();
  IntColumn get updatedAtMs => integer()();
  IntColumn get deletedAtMs => integer().nullable()();

  /// 서버에 아직 안 보낸 변경이 있음
  BoolColumn get isDirty => boolean().withDefault(const Constant(false))();

  /// 서버가 거부한 행(더 보내지 않음)
  BoolColumn get syncRejected => boolean().withDefault(const Constant(false))();
}

@DataClassName('ExerciseRow')
class Exercises extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get bodyPart => text()();
  TextColumn get recordType => text()();
  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();

  /// 내가 만든 종목(서버 user_id가 있음)
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('WorkoutRow')
class Workouts extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get workoutDate => text()();
  TextColumn get memo => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('WorkoutExerciseRow')
class WorkoutExercises extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get workoutId => text()();
  TextColumn get exerciseId => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SetRow')
class Sets extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get workoutExerciseId => text()();
  IntColumn get position => integer()();
  RealColumn get weightKg => real().nullable()();
  IntColumn get reps => integer().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 동기화 상태(항상 id = 1 한 행).
@DataClassName('SyncStateRow')
class SyncState extends Table {
  IntColumn get id => integer()();

  /// 이 폰 DB의 기록 주인(로그인 사용자 id). 다른 사용자가 로그인하면 정리한다.
  TextColumn get ownerUserId => text().nullable()();
  IntColumn get pullCursor => integer().withDefault(const Constant(0))();
  IntColumn get lastSyncedAtMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
