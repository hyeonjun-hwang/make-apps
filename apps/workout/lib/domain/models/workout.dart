import 'enums.dart';
import 'exercise.dart';

/// 세트 하나.
class WorkoutSet {
  const WorkoutSet({
    required this.id,
    required this.position,
    this.weightKg,
    this.reps,
    this.isCompleted = false,
  });

  final String id;
  final int position;

  /// repsOnly 종목은 항상 null
  final double? weightKg;
  final int? reps;
  final bool isCompleted;

  /// 완료 세트의 weightKg × reps, 아니면 0 (repsOnly는 0)
  double get volumeKg {
    final w = weightKg;
    final r = reps;
    if (!isCompleted || w == null || r == null) return 0;
    return w * r;
  }

  @override
  bool operator ==(Object other) =>
      other is WorkoutSet &&
      other.id == id &&
      other.position == position &&
      other.weightKg == weightKg &&
      other.reps == reps &&
      other.isCompleted == isCompleted;

  @override
  int get hashCode => Object.hash(id, position, weightKg, reps, isCompleted);

  @override
  String toString() =>
      'WorkoutSet(#$position ${weightKg ?? '-'}kg×${reps ?? '-'}${isCompleted ? ' ✓' : ''})';
}

/// 운동 기록 속 종목 하나(+ 세트들).
class WorkoutExerciseEntry {
  const WorkoutExerciseEntry({
    required this.id,
    required this.position,
    required this.exercise,
    required this.sets,
  });

  /// workout_exercises.id
  final String id;
  final int position;
  final Exercise exercise;

  /// 삭제 안 된 세트, position 순
  final List<WorkoutSet> sets;

  int get completedSetCount => sets.where((s) => s.isCompleted).length;

  double get volumeKg => sets.fold(0, (sum, s) => sum + s.volumeKg);
}

/// 하루치 운동 기록.
class WorkoutDay {
  const WorkoutDay({
    required this.id,
    required this.date,
    this.memo,
    required this.entries,
  });

  final String id;
  final DateTime date;
  final String? memo;

  /// 삭제 안 된 것, position 순
  final List<WorkoutExerciseEntry> entries;
}

/// 목록·카드에 보여 줄 하루 요약.
class WorkoutSummary {
  const WorkoutSummary({
    required this.date,
    required this.exerciseCount,
    required this.completedSetCount,
    required this.totalVolumeKg,
    required this.bodyParts,
    required this.exerciseNames,
  });

  factory WorkoutSummary.fromDay(WorkoutDay day) {
    final parts = <BodyPart>[];
    for (final e in day.entries) {
      if (!parts.contains(e.exercise.bodyPart)) parts.add(e.exercise.bodyPart);
    }
    return WorkoutSummary(
      date: day.date,
      exerciseCount: day.entries.length,
      completedSetCount: day.entries.fold(
        0,
        (sum, e) => sum + e.completedSetCount,
      ),
      totalVolumeKg: day.entries.fold(0, (sum, e) => sum + e.volumeKg),
      bodyParts: List.unmodifiable(parts),
      exerciseNames: List.unmodifiable([
        for (final e in day.entries) e.exercise.name,
      ]),
    );
  }

  final DateTime date;
  final int exerciseCount;
  final int completedSetCount;
  final double totalVolumeKg;

  /// 종목 순서대로 첫 등장 순, 중복 없음
  final List<BodyPart> bodyParts;

  /// 종목 순서대로 전부(화면에서 4개 + "외 N개")
  final List<String> exerciseNames;

  /// completedSetCount > 0
  bool get isWorkoutDay => completedSetCount > 0;
}

/// 이 종목의 지난 기록(가장 최근 날 하루치).
class PreviousExerciseRecord {
  const PreviousExerciseRecord({required this.date, required this.sets});

  final DateTime date;

  /// 그날 그 종목의 완료 세트(같은 종목이 여러 번이면 종목 순→세트 순으로 이어붙임)
  final List<WorkoutSet> sets;
}
