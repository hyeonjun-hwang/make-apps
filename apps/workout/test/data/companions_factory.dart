import 'package:drift/drift.dart';
import 'package:workout/data/local/workout_database.dart';

/// 테스트에서 DB에 행을 직접 넣을 때 쓰는 도우미.
abstract final class WorkoutsCompanionFactory {
  static WorkoutsCompanion workout(String id, String dateKey, int ts) =>
      WorkoutsCompanion.insert(
        id: id,
        workoutDate: dateKey,
        createdAtMs: ts,
        updatedAtMs: ts,
      );

  static WorkoutExercisesCompanion entry(
    String id,
    String workoutId,
    String exerciseId,
    int position,
    int ts,
  ) => WorkoutExercisesCompanion.insert(
    id: id,
    workoutId: workoutId,
    exerciseId: exerciseId,
    position: position,
    createdAtMs: ts,
    updatedAtMs: ts,
  );

  static SetsCompanion set(
    String id,
    String weId,
    int position,
    double? kg,
    int reps,
    int ts,
  ) => SetsCompanion.insert(
    id: id,
    workoutExerciseId: weId,
    position: position,
    weightKg: Value(kg),
    reps: Value(reps),
    isCompleted: const Value(true),
    createdAtMs: ts,
    updatedAtMs: ts,
  );
}
