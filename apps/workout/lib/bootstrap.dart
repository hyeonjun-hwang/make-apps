import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/misc.dart';

import 'data/data_providers.dart';
import 'data/local/workout_database.dart';
import 'data/repositories/drift_exercise_repository.dart';
import 'data/repositories/drift_stats_repository.dart';
import 'data/repositories/drift_workout_repository.dart';
import 'domain/domain.dart';

/// 앱 시작 때: 폰 DB를 열고, 도메인 provider(화면이 쓰는 인터페이스)에 실제
/// 구현(drift 리포지토리·동기화 엔진)을 연결한다.
Future<List<Override>> createAppOverrides({WorkoutDatabase? database}) async {
  final db = database ?? WorkoutDatabase.open();
  return [workoutDatabaseProvider.overrideWithValue(db), ...domainOverrides()];
}

/// [workoutDatabaseProvider]를 쓰는 도메인 구현 연결(테스트에서도 재사용).
List<Override> domainOverrides() => [
  exerciseRepositoryProvider.overrideWith(
    (ref) => DriftExerciseRepository(
      db: ref.watch(workoutDatabaseProvider),
      clock: ref.watch(clockProvider),
      onChanged: () => ref.read(syncEngineProvider).scheduleSync(),
    ),
  ),
  workoutRepositoryProvider.overrideWith(
    (ref) => DriftWorkoutRepository(
      db: ref.watch(workoutDatabaseProvider),
      clock: ref.watch(clockProvider),
      currentUserId: () => currentUserIdOf(ref),
      onChanged: () => ref.read(syncEngineProvider).scheduleSync(),
    ),
  ),
  statsRepositoryProvider.overrideWith(
    (ref) => DriftStatsRepository(
      db: ref.watch(workoutDatabaseProvider),
      clock: ref.watch(clockProvider),
    ),
  ),
  syncServiceProvider.overrideWith((ref) => ref.watch(syncEngineProvider)),
  signOutCleanupProvider.overrideWith(
    (ref) =>
        () => ref.read(syncEngineProvider).resetForSignOut(),
  ),
];
