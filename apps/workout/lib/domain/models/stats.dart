import 'enums.dart';
import 'exercise.dart';
import 'workout.dart';

/// 오늘 또는 어제까지 이어진 완료 운동일. 기록 없음은 완료 운동일이 없음이다.
class StreakStats {
  const StreakStats({
    required this.streakDays,
    required this.workedToday,
    required this.hasAnyWorkout,
  });
  final int streakDays;
  final bool workedToday;
  final bool hasAnyWorkout;
}

/// 전체 기록에서 계산한 추정값과 그 근거 세트. valueKg는 반올림 전 값이다.
class EstimatedOneRepMax {
  const EstimatedOneRepMax({
    required this.valueKg,
    required this.weightKg,
    required this.reps,
    required this.date,
  });
  final double valueKg;
  final double weightKg;
  final int reps;
  final DateTime date;
}

/// 이번 주 통계.
class WeekStats {
  const WeekStats({
    required this.weekStart,
    required this.workoutDays,
    required this.totalVolumeKg,
    required this.previousWeekVolumeKg,
  });

  /// 월요일
  final DateTime weekStart;
  final int workoutDays;
  final double totalVolumeKg;
  final double previousWeekVolumeKg;

  /// totalVolumeKg - previousWeekVolumeKg
  double get volumeDeltaKg => totalVolumeKg - previousWeekVolumeKg;
}

/// 주별 운동 횟수(막대 그래프 하나).
class WeeklyCount {
  const WeeklyCount({required this.weekStart, required this.workoutDays});

  final DateTime weekStart;
  final int workoutDays;

  /// 일요일
  DateTime get weekEnd =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
}

/// 통계 화면의 종목 목록 한 줄.
class ExerciseStatsItem {
  const ExerciseStatsItem({
    required this.exercise,
    required this.lastDate,
    this.bestWeightKg,
    this.bestReps,
  });

  final Exercise exercise;

  /// 완료 세트가 있는 마지막 날
  final DateTime lastDate;

  /// weightReps 종목: 전체 기간 최고 무게
  final double? bestWeightKg;

  /// repsOnly 종목: 전체 기간 최고 횟수
  final int? bestReps;
}

/// 그래프 기간.
enum StatsPeriod {
  oneMonth('1개월'),
  threeMonths('3개월'),
  oneYear('1년'),
  all('전체');

  const StatsPeriod(this.label);

  final String label;

  /// 포함 시작일(오늘 기준 n개월 전 같은 날, all이면 null)
  DateTime? startFrom(DateTime today) {
    final months = switch (this) {
      StatsPeriod.oneMonth => 1,
      StatsPeriod.threeMonths => 3,
      StatsPeriod.oneYear => 12,
      StatsPeriod.all => null,
    };
    if (months == null) return null;
    final y = today.year;
    final m = today.month - months;
    // 그 달에 같은 날이 없으면(예: 3/31의 1개월 전) 그 달 마지막 날.
    final lastDay = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, today.day > lastDay ? lastDay : today.day);
  }
}

/// 종목 그래프 지표.
enum ExerciseMetric {
  maxWeight('최고 무게'),
  totalVolume('총 볼륨'),
  maxReps('최고 횟수'),
  totalReps('총 횟수');

  const ExerciseMetric(this.label);

  final String label;

  /// weightReps: [maxWeight, totalVolume], repsOnly: [maxReps, totalReps]
  static List<ExerciseMetric> forType(RecordType t) => switch (t) {
    RecordType.weightReps => const [maxWeight, totalVolume],
    RecordType.repsOnly => const [maxReps, totalReps],
  };

  /// maxWeight / maxReps
  static ExerciseMetric defaultFor(RecordType t) => switch (t) {
    RecordType.weightReps => maxWeight,
    RecordType.repsOnly => maxReps,
  };
}

/// 그래프의 점 하나.
class ProgressPoint {
  const ProgressPoint({required this.date, required this.value});

  final DateTime date;
  final double value;

  @override
  String toString() => 'ProgressPoint($date, $value)';
}

/// 개인 최고 기록.
class PersonalRecord {
  const PersonalRecord({required this.date, required this.reps, this.weightKg});

  final DateTime date;
  final int reps;

  /// repsOnly면 null
  final double? weightKg;
}

/// 종목 기록 목록 한 줄(하루).
class ExerciseHistoryItem {
  const ExerciseHistoryItem({required this.date, required this.sets});

  final DateTime date;

  /// 완료 세트만
  final List<WorkoutSet> sets;
}

/// 종목 상세 통계.
class ExerciseProgress {
  const ExerciseProgress({
    required this.exercise,
    required this.points,
    required this.history,
    this.best,
    this.estimatedOneRepMax,
  });

  final Exercise exercise;

  /// 기간 안, 날짜 오름차순, 운동한 날마다 1개
  final List<ProgressPoint> points;

  /// 기간 안, 최신순
  final List<ExerciseHistoryItem> history;

  /// 전체 기간 (PRD 5.4: 무게 동률→횟수 많은 쪽→최근 날짜)
  final PersonalRecord? best;

  /// 선택 기간·지표와 무관한 전체 기록 기준. 계산할 세트가 없으면 null.
  final EstimatedOneRepMax? estimatedOneRepMax;
}
