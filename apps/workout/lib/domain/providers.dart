import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/exercise.dart';
import 'models/stats.dart';
import 'models/sync_status.dart';
import 'models/workout.dart';
import 'repositories/exercise_repository.dart';
import 'repositories/stats_repository.dart';
import 'repositories/sync_service.dart';
import 'repositories/workout_repository.dart';

// 기본 구현은 throw. 실제 구현은 lib/bootstrap.dart가 override,
// 테스트는 가짜로 override 한다.
final exerciseRepositoryProvider = Provider<ExerciseRepository>(
  (ref) => throw UnimplementedError('bootstrap에서 override'),
);
final workoutRepositoryProvider = Provider<WorkoutRepository>(
  (ref) => throw UnimplementedError('bootstrap에서 override'),
);
final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => throw UnimplementedError('bootstrap에서 override'),
);
final syncServiceProvider = Provider<SyncService>(
  (ref) => throw UnimplementedError('bootstrap에서 override'),
);

/// 오늘(날짜만). clockProvider(app_data) 기반. 앱이 다시 앞으로 나오면 invalidate된다.
final todayProvider = Provider<DateTime>((ref) {
  final now = ref.watch(clockProvider).now();
  final today = DateUtil.dateOnly(now);
  final timer = Timer(
    DateUtil.addDays(today, 1).difference(now),
    ref.invalidateSelf,
  );
  ref.onDispose(timer.cancel);
  return today;
});

typedef DateRange = ({DateTime from, DateTime to});
typedef PreviousRecordQuery = ({String exerciseId, DateTime before});
typedef ExerciseProgressQuery = ({
  String exerciseId,
  StatsPeriod period,
  ExerciseMetric metric,
});

final workoutDayProvider = StreamProvider.autoDispose
    .family<WorkoutDay?, DateTime>(
      (ref, date) => ref.watch(workoutRepositoryProvider).watchDay(date),
    );

final workoutSummaryProvider = StreamProvider.autoDispose
    .family<WorkoutSummary?, DateTime>(
      (ref, date) => ref.watch(workoutRepositoryProvider).watchSummary(date),
    );

final workoutDatesProvider = StreamProvider.autoDispose
    .family<Set<DateTime>, DateRange>(
      (ref, r) => ref
          .watch(workoutRepositoryProvider)
          .watchWorkoutDates(from: r.from, to: r.to),
    );

final monthSummariesProvider = StreamProvider.autoDispose
    .family<List<WorkoutSummary>, DateTime>(
      (ref, month) =>
          ref.watch(workoutRepositoryProvider).watchMonthSummaries(month),
    );

final previousRecordProvider = StreamProvider.autoDispose
    .family<PreviousExerciseRecord?, PreviousRecordQuery>(
      (ref, q) => ref
          .watch(workoutRepositoryProvider)
          .watchPreviousRecord(exerciseId: q.exerciseId, before: q.before),
    );

final pickerExercisesProvider = StreamProvider.autoDispose<List<Exercise>>(
  (ref) => ref.watch(exerciseRepositoryProvider).watchPickerExercises(),
);

final customExercisesProvider = StreamProvider.autoDispose<List<Exercise>>(
  (ref) => ref.watch(exerciseRepositoryProvider).watchCustomExercises(),
);

final weekStatsProvider = StreamProvider.autoDispose<WeekStats>(
  (ref) => ref
      .watch(statsRepositoryProvider)
      .watchWeekStats(ref.watch(todayProvider)),
);

final currentStreakProvider = StreamProvider.autoDispose<StreakStats>(
  (ref) => ref
      .watch(statsRepositoryProvider)
      .watchCurrentStreak(today: ref.watch(todayProvider)),
);

final weeklyCountsProvider = StreamProvider.autoDispose<List<WeeklyCount>>(
  (ref) => ref
      .watch(statsRepositoryProvider)
      .watchWeeklyCounts(endingWeekOf: ref.watch(todayProvider)),
);

final exerciseStatsListProvider =
    StreamProvider.autoDispose<List<ExerciseStatsItem>>(
      (ref) => ref.watch(statsRepositoryProvider).watchExerciseStatsList(),
    );

final exerciseProgressProvider = StreamProvider.autoDispose
    .family<ExerciseProgress, ExerciseProgressQuery>(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchExerciseProgress(
            exerciseId: q.exerciseId,
            period: q.period,
            metric: q.metric,
            today: ref.watch(todayProvider),
          ),
    );

final syncStatusProvider = StreamProvider<SyncStatus>(
  (ref) => ref.watch(syncServiceProvider).watchStatus(),
);
