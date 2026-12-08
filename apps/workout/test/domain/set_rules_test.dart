import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

void main() {
  test('무게: 0~999.75, 0.25 단위', () {
    for (final ok in [0.0, 0.25, 42.5, 100.75, 999.75]) {
      expect(SetRules.isValidWeight(ok), isTrue, reason: '$ok');
    }
    for (final bad in [42.3, 1000.0, -1.0, 999.8, 0.1, double.nan]) {
      expect(SetRules.isValidWeight(bad), isFalse, reason: '$bad');
    }
  });

  test('횟수: 1~999', () {
    expect(SetRules.isValidReps(1), isTrue);
    expect(SetRules.isValidReps(999), isTrue);
    expect(SetRules.isValidReps(0), isFalse);
    expect(SetRules.isValidReps(1000), isFalse);
  });

  test('canComplete', () {
    expect(
      SetRules.canComplete(RecordType.weightReps, weightKg: 40, reps: 10),
      isTrue,
    );
    expect(SetRules.canComplete(RecordType.weightReps, reps: 10), isFalse);
    expect(SetRules.canComplete(RecordType.weightReps, weightKg: 40), isFalse);
    expect(SetRules.canComplete(RecordType.repsOnly, reps: 10), isTrue);
    expect(SetRules.canComplete(RecordType.repsOnly), isFalse);
  });
}
