import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:workout/domain/domain.dart';

import 'watch.dart';

/// 정해 둔 값을 돌려주는 가짜 통계. S9 요청 인자를 [progressCalls]에 남긴다.
class FakeStatsRepository implements StatsRepository {
  FakeStatsRepository({required this.today});

  final DateTime Function() today;

  WeekStats? weekStats;
  StreakStats streak = const StreakStats(
    streakDays: 0,
    workedToday: false,
    hasAnyWorkout: false,
  );

  @override
  Stream<StreakStats> watchCurrentStreak({required DateTime today}) =>
      watchComputed(_changes.stream, () => streak);
  List<WeeklyCount>? weeklyCounts;
  List<ExerciseStatsItem> statsList = const [];

  /// S9 응답을 만든다. 없으면 빈 진행 데이터.
  ExerciseProgress Function(ExerciseProgressQuery q)? progress;

  final progressCalls = <ExerciseProgressQuery>[];
  final _changes = StreamController<void>.broadcast();

  void changed() => _changes.add(null);

  @override
  Stream<WeekStats> watchWeekStats(DateTime anyDayInWeek) => watchComputed(
    _changes.stream,
    () =>
        weekStats ??
        WeekStats(
          weekStart: DateUtil.startOfWeek(anyDayInWeek),
          workoutDays: 0,
          totalVolumeKg: 0,
          previousWeekVolumeKg: 0,
        ),
  );

  @override
  Stream<List<WeeklyCount>> watchWeeklyCounts({
    required DateTime endingWeekOf,
    int weeks = 8,
  }) => watchComputed(_changes.stream, () {
    if (weeklyCounts != null) return weeklyCounts!;
    final last = DateUtil.startOfWeek(endingWeekOf);
    return [
      for (var i = weeks - 1; i >= 0; i--)
        WeeklyCount(weekStart: DateUtil.addDays(last, -7 * i), workoutDays: 0),
    ];
  });

  @override
  Stream<List<ExerciseStatsItem>> watchExerciseStatsList() =>
      watchComputed(_changes.stream, () => statsList);

  @override
  Stream<ExerciseProgress> watchExerciseProgress({
    required String exerciseId,
    required StatsPeriod period,
    required ExerciseMetric metric,
    required DateTime today,
  }) {
    final q = (exerciseId: exerciseId, period: period, metric: metric);
    progressCalls.add(q);
    return watchComputed(_changes.stream, () {
      final build = progress;
      if (build != null) return build(q);
      final item = statsList.firstWhere((i) => i.exercise.id == exerciseId);
      return ExerciseProgress(
        exercise: item.exercise,
        points: const [],
        history: const [],
      );
    });
  }
}
