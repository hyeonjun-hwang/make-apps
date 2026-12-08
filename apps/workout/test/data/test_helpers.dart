import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:workout/data/local/workout_database.dart';
import 'package:workout/data/repositories/drift_exercise_repository.dart';
import 'package:workout/data/repositories/drift_stats_repository.dart';
import 'package:workout/data/repositories/drift_workout_repository.dart';

const benchId = 'e0000000-0000-4000-8000-000000000001';
const inclineBenchId = 'e0000000-0000-4000-8000-000000000002';
const deadliftId = 'e0000000-0000-4000-8000-000000000011';
const pullupId = 'e0000000-0000-4000-8000-000000000018';
const squatId = 'e0000000-0000-4000-8000-000000000021';
const latPulldownId = 'e0000000-0000-4000-8000-000000000012';

WorkoutDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return WorkoutDatabase(NativeDatabase.memory());
}

/// 폰 한 대(메모리 DB + 리포지토리들).
class Device {
  Device({required this.userId, DateTime? now})
    : db = memoryDatabase(),
      clock = FixedClock(now ?? DateTime(2026, 11, 2, 9)) {
    workouts = DriftWorkoutRepository(
      db: db,
      clock: clock,
      currentUserId: () => userId,
      onChanged: () => changes++,
    );
    exercises = DriftExerciseRepository(
      db: db,
      clock: clock,
      onChanged: () => changes++,
    );
    stats = DriftStatsRepository(db: db, clock: clock);
  }

  final WorkoutDatabase db;
  final FixedClock clock;
  String? userId;
  int changes = 0;
  late final DriftWorkoutRepository workouts;
  late final DriftExerciseRepository exercises;
  late final DriftStatsRepository stats;

  /// 시계를 흘려보낸다(기본 1초).
  void tick([Duration by = const Duration(seconds: 1)]) =>
      clock.value = clock.value.add(by);

  Future<void> close() => db.close();
}
