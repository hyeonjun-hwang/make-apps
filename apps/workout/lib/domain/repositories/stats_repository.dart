import '../models/stats.dart';

/// 통계(계산은 stats_calculator.dart, 완료 세트만 반영).
abstract interface class StatsRepository {
  Stream<StreakStats> watchCurrentStreak({required DateTime today});

  Stream<WeekStats> watchWeekStats(DateTime anyDayInWeek);

  /// endingWeekOf가 속한 주까지 최근 weeks주, 오래된 주→최근 주, 기록 없는 주는 0
  Stream<List<WeeklyCount>> watchWeeklyCounts({
    required DateTime endingWeekOf,
    int weeks = 8,
  });

  /// 완료 세트가 있는 종목만, lastDate 내림차순
  Stream<List<ExerciseStatsItem>> watchExerciseStatsList();

  Stream<ExerciseProgress> watchExerciseProgress({
    required String exerciseId,
    required StatsPeriod period,
    required ExerciseMetric metric,
    required DateTime today,
  });
}
