import 'package:app_core/app_core.dart';

import '../models/enums.dart';
import '../models/exercise.dart';
import '../models/stats.dart';
import '../models/workout.dart';

/// 통계 계산(순수 함수, PRD 5.4). StatsRepository 구현이 사용한다.
/// 모든 값은 **완료 세트만** 반영한다.
abstract final class StatsCalculator {
  static StreakStats currentStreak(
    List<WorkoutDay> days, {
    required DateTime today,
  }) {
    final now = DateUtil.dateOnly(today);
    final dates = {
      for (final day in days)
        if (_isWorkoutDay(day) && !DateUtil.isAfterDay(day.date, now))
          DateUtil.toDateKey(day.date),
    };
    final workedToday = dates.contains(DateUtil.toDateKey(now));
    var cursor = workedToday ? now : DateUtil.addDays(now, -1);
    var count = 0;
    while (dates.contains(DateUtil.toDateKey(cursor))) {
      count++;
      cursor = DateUtil.addDays(cursor, -1);
    }
    return StreakStats(
      streakDays: count,
      workedToday: workedToday,
      hasAnyWorkout: dates.isNotEmpty,
    );
  }

  /// Epley. 1회는 실제 무게 그대로, 완료된 1~12회·양수 무게만 대상.
  static double? estimatedOneRepMaxKg(WorkoutSet set) {
    final weight = set.weightKg;
    final reps = set.reps;
    if (!set.isCompleted ||
        weight == null ||
        !weight.isFinite ||
        weight <= 0 ||
        reps == null ||
        reps < 1 ||
        reps > 12) {
      return null;
    }
    // 입력은 0.25kg 단위라 정수 곱을 먼저 하면 동률 후보의 부동소수점
    // 오차를 피할 수 있다. weight × (1 + reps / 30)과 같은 Epley 식이다.
    return reps == 1 ? weight : weight * (30 + reps) / 30;
  }

  static WeekStats weekStats(List<WorkoutDay> days, DateTime anyDayInWeek) {
    final monday = DateUtil.startOfWeek(anyDayInWeek);
    final previousMonday = DateUtil.addDays(monday, -7);
    final thisWeek = _inWeek(days, monday);
    return WeekStats(
      weekStart: monday,
      workoutDays: thisWeek.where(_isWorkoutDay).length,
      totalVolumeKg: _volume(thisWeek),
      previousWeekVolumeKg: _volume(_inWeek(days, previousMonday)),
    );
  }

  static List<WeeklyCount> weeklyCounts(
    List<WorkoutDay> days, {
    required DateTime endingWeekOf,
    int weeks = 8,
  }) {
    final lastMonday = DateUtil.startOfWeek(endingWeekOf);
    return List.unmodifiable([
      for (var i = weeks - 1; i >= 0; i--)
        () {
          final monday = DateUtil.addDays(lastMonday, -7 * i);
          return WeeklyCount(
            weekStart: monday,
            workoutDays: _inWeek(days, monday).where(_isWorkoutDay).length,
          );
        }(),
    ]);
  }

  static List<ExerciseStatsItem> exerciseStatsList(List<WorkoutDay> days) {
    final byExercise = <String, _ExerciseAcc>{};
    for (final day in days) {
      for (final entry in day.entries) {
        final done = entry.sets.where((s) => s.isCompleted).toList();
        if (done.isEmpty) continue;
        final acc = byExercise.putIfAbsent(
          entry.exercise.id,
          () => _ExerciseAcc(entry.exercise, day.date),
        );
        if (!day.date.isBefore(acc.lastDate)) {
          acc
            ..lastDate = day.date
            ..exercise = entry.exercise;
        }
        for (final s in done) {
          final w = s.weightKg;
          final r = s.reps;
          if (w != null && (acc.bestWeight == null || w > acc.bestWeight!)) {
            acc.bestWeight = w;
          }
          if (r != null && (acc.bestReps == null || r > acc.bestReps!)) {
            acc.bestReps = r;
          }
        }
      }
    }
    final items = [
      for (final acc in byExercise.values)
        ExerciseStatsItem(
          exercise: acc.exercise,
          lastDate: acc.lastDate,
          bestWeightKg: acc.exercise.recordType == RecordType.weightReps
              ? acc.bestWeight
              : null,
          bestReps: acc.exercise.recordType == RecordType.repsOnly
              ? acc.bestReps
              : null,
        ),
    ];
    items.sort((a, b) {
      final byDate = b.lastDate.compareTo(a.lastDate);
      return byDate != 0 ? byDate : a.exercise.name.compareTo(b.exercise.name);
    });
    return List.unmodifiable(items);
  }

  static ExerciseProgress exerciseProgress(
    List<WorkoutDay> days,
    Exercise exercise, {
    required StatsPeriod period,
    required ExerciseMetric metric,
    required DateTime today,
  }) {
    // 날짜별 이 종목의 완료 세트(종목 순 → 세트 순).
    final perDay = <({DateTime date, List<WorkoutSet> sets})>[];
    final sortedDays = [...days]..sort((a, b) => a.date.compareTo(b.date));
    for (final day in sortedDays) {
      final sets = [
        for (final entry in day.entries)
          if (entry.exercise.id == exercise.id)
            ...entry.sets.where((s) => s.isCompleted),
      ];
      if (sets.isNotEmpty) {
        perDay.add((date: DateUtil.dateOnly(day.date), sets: sets));
      }
    }

    final start = period.startFrom(DateUtil.dateOnly(today));
    final inPeriod = start == null
        ? perDay
        : perDay.where((d) => !d.date.isBefore(start)).toList();

    final points = <ProgressPoint>[];
    for (final d in inPeriod) {
      final value = _metricValue(metric, d.sets);
      if (value != null) points.add(ProgressPoint(date: d.date, value: value));
    }

    return ExerciseProgress(
      exercise: exercise,
      points: List.unmodifiable(points),
      history: List.unmodifiable([
        for (final d in inPeriod.reversed)
          ExerciseHistoryItem(date: d.date, sets: List.unmodifiable(d.sets)),
      ]),
      best: _best(exercise.recordType, perDay),
      estimatedOneRepMax: _estimatedBest(exercise.recordType, perDay),
    );
  }

  // ── 내부

  static EstimatedOneRepMax? _estimatedBest(
    RecordType type,
    List<({DateTime date, List<WorkoutSet> sets})> perDay,
  ) {
    if (type != RecordType.weightReps) return null;
    EstimatedOneRepMax? best;
    for (final day in perDay) {
      for (final set in day.sets) {
        final value = estimatedOneRepMaxKg(set);
        if (value == null) continue;
        if (best == null ||
            value > best.valueKg ||
            (value == best.valueKg && day.date.isAfter(best.date))) {
          best = EstimatedOneRepMax(
            valueKg: value,
            weightKg: set.weightKg!,
            reps: set.reps!,
            date: day.date,
          );
        }
      }
    }
    return best;
  }

  static bool _isWorkoutDay(WorkoutDay day) =>
      day.entries.any((e) => e.completedSetCount > 0);

  static double _volume(Iterable<WorkoutDay> days) => days.fold(
    0,
    (sum, d) => sum + d.entries.fold(0.0, (s, e) => s + e.volumeKg),
  );

  static Iterable<WorkoutDay> _inWeek(List<WorkoutDay> days, DateTime monday) {
    final sunday = DateUtil.addDays(monday, 6);
    return days.where((d) {
      final date = DateUtil.dateOnly(d.date);
      return !date.isBefore(monday) && !date.isAfter(sunday);
    });
  }

  static double? _metricValue(ExerciseMetric metric, List<WorkoutSet> sets) {
    switch (metric) {
      case ExerciseMetric.maxWeight:
        final weights = sets.map((s) => s.weightKg).whereType<double>();
        return weights.isEmpty ? null : weights.reduce((a, b) => a > b ? a : b);
      case ExerciseMetric.totalVolume:
        return sets.fold<double>(0, (sum, s) => sum + s.volumeKg);
      case ExerciseMetric.maxReps:
        final reps = sets.map((s) => s.reps).whereType<int>();
        return reps.isEmpty
            ? null
            : reps.reduce((a, b) => a > b ? a : b).toDouble();
      case ExerciseMetric.totalReps:
        return sets.fold<double>(0, (sum, s) => sum + (s.reps ?? 0));
    }
  }

  /// 전체 기간 최고 기록. 무게 동률 → 횟수 많은 쪽 → 최근 날짜.
  /// 횟수만 종목은 최고 횟수(동률 → 최근 날짜).
  static PersonalRecord? _best(
    RecordType type,
    List<({DateTime date, List<WorkoutSet> sets})> perDay,
  ) {
    PersonalRecord? best;
    for (final d in perDay) {
      for (final s in d.sets) {
        final reps = s.reps;
        if (reps == null) continue;
        if (type == RecordType.weightReps) {
          final w = s.weightKg;
          if (w == null) continue;
          final candidate = PersonalRecord(
            date: d.date,
            reps: reps,
            weightKg: w,
          );
          if (best == null ||
              w > best.weightKg! ||
              (w == best.weightKg! && reps > best.reps) ||
              (w == best.weightKg! &&
                  reps == best.reps &&
                  !d.date.isBefore(best.date))) {
            best = candidate;
          }
        } else {
          if (best == null ||
              reps > best.reps ||
              (reps == best.reps && !d.date.isBefore(best.date))) {
            best = PersonalRecord(date: d.date, reps: reps);
          }
        }
      }
    }
    return best;
  }
}

class _ExerciseAcc {
  _ExerciseAcc(this.exercise, this.lastDate);

  Exercise exercise;
  DateTime lastDate;
  double? bestWeight;
  int? bestReps;
}
