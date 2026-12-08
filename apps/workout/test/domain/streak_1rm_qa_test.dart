import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import 'stats_calculator_test.dart' as f;

void main() {
  final today = DateTime(2026, 12, 8);
  WorkoutDay record(int date, List<WorkoutSet> sets) =>
      f.day(DateTime(2026, 12, date), [f.e(f.bench, sets)]);

  test('S08 미완료만 있는 날은 스트릭 0', () {
    final value = StatsCalculator.currentStreak([
      record(8, [f.s(40, 10, done: false)]),
    ], today: today);
    expect(value.streakDays, 0);
    expect(value.workedToday, isFalse);
  });
  test('S10 어제 미완료만 있으면 오늘과 그제는 연결되지 않음', () {
    final value = StatsCalculator.currentStreak([
      record(6, [f.s(40, 10)]),
      record(7, [f.s(40, 10, done: false)]),
      record(8, [f.s(40, 10)]),
    ], today: today);
    expect(value.streakDays, 1);
  });
  test('S11/S12 완료·미완료와 여러 종목 항목이 섞여도 하루', () {
    final value = StatsCalculator.currentStreak([
      f.day(today, [
        f.e(f.bench, [f.s(40, 10), f.s(40, 10, done: false)]),
        f.e(f.bench, [f.s(50, 8)], position: 1),
        f.e(f.pullup, [f.s(null, 10)], position: 2),
      ]),
    ], today: today);
    expect(value.streakDays, 1);
    expect(value.workedToday, isTrue);
  });
  test('S16 평년 2월 말 이틀은 연속', () {
    expect(
      StatsCalculator.currentStreak([
        f.day(DateTime(2026, 2, 28), [
          f.e(f.bench, [f.s(40, 10)]),
        ]),
        f.day(DateTime(2026, 3, 1), [
          f.e(f.bench, [f.s(40, 10)]),
        ]),
      ], today: DateTime(2026, 3, 1)).streakDays,
      2,
    );
  });

  final cases = <(String, List<WorkoutSet>, double, double, int)>[
    ('R14', [f.s(40, 12), f.s(100, 10, done: false)], 56, 40, 12),
    ('R16', [f.s(60, 1), f.s(50, 10), f.s(45, 12)], 200 / 3, 50, 10),
    (
      'R19',
      [f.s(40, 12), f.s(100, 13), f.s(0, 12), f.s(100, 1, done: false)],
      56,
      40,
      12,
    ),
  ];
  for (final c in cases) {
    test('${c.$1} 후보 최대와 근거는 제외 세트에 영향받지 않음', () {
      final p = StatsCalculator.exerciseProgress(
        [record(8, c.$2)],
        f.bench,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.estimatedOneRepMax?.valueKg, closeTo(c.$3, 0.000001));
      expect(p.estimatedOneRepMax?.weightKg, c.$4);
      expect(p.estimatedOneRepMax?.reps, c.$5);
    });
  }
  test('R17/R18 같은 날짜 재추가 종목도 후보 최대, 다른 종목과 격리', () {
    final records = [
      f.day(today, [
        f.e(f.bench, [f.s(40, 10)]),
        f.e(f.bench, [f.s(50, 12)], position: 1),
        f.e(f.squat, [f.s(100, 12)], position: 2),
      ]),
    ];
    for (final c in [(f.bench, 70), (f.squat, 140)]) {
      final p = StatsCalculator.exerciseProgress(
        records,
        c.$1,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.estimatedOneRepMax?.valueKg, c.$2);
    }
  });
}
