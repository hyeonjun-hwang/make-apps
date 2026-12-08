import '../models/enums.dart';

/// 세트 값 규칙(서버 CHECK 제약과 같다).
abstract final class SetRules {
  static const double maxWeightKg = 999.75;
  static const int maxReps = 999;

  /// 0 ≤ kg ≤ 999.75 && kg*4 정수
  static bool isValidWeight(double kg) {
    if (kg.isNaN || kg < 0 || kg > maxWeightKg) return false;
    final quarters = kg * 4;
    return (quarters - quarters.roundToDouble()).abs() < 1e-9;
  }

  /// 1~999
  static bool isValidReps(int reps) => reps >= 1 && reps <= maxReps;

  /// weightReps: 둘 다 있음, repsOnly: reps 있음
  static bool canComplete(RecordType type, {double? weightKg, int? reps}) =>
      switch (type) {
        RecordType.weightReps => weightKg != null && reps != null,
        RecordType.repsOnly => reps != null,
      };

  static const weightErrorMessage = '무게는 0~999.75kg, 0.25 단위로 입력해 주세요';
  static const repsErrorMessage = '횟수는 1~999 사이로 입력해 주세요';
}
