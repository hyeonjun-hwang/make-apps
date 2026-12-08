import 'package:app_core/app_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import 'stats_calculator_test.dart' as f;

void main() {
  final today = DateTime(2026, 12, 8);
  List<WorkoutDay> days(List<DateTime> dates) => [
    for (final date in dates)
      f.day(date, [
        f.e(f.bench, [f.s(40, 10)]),
      ]),
  ];

  group('연속 운동', () {
    final cases = <(List<int>, int, bool)>[
      ([], 0, false),
      ([0], 1, true),
      ([-2, -1], 2, false),
      ([-2, -1, 0], 3, true),
      ([-3, -2], 0, false),
      ([-3, -2, 0], 1, true),
      ([-4, -3, -1, 0], 2, true),
      ([0, 0, -1, 1], 2, true),
    ];
    for (final c in cases) {
      test('${c.$1} → ${c.$2}일', () {
        final result = StatsCalculator.currentStreak(
          days([for (final offset in c.$1) DateUtil.addDays(today, offset)]),
          today: today,
        );
        expect(result.streakDays, c.$2);
        expect(result.workedToday, c.$3);
        expect(result.hasAnyWorkout, c.$1.any((n) => n <= 0));
      });
    }
    for (final end in [
      DateTime(2026, 12, 1),
      DateTime(2027, 1, 1),
      DateTime(2028, 3, 1),
      DateTime(2026, 3, 1),
    ]) {
      test('월·연·윤일 경계 $end', () {
        expect(
          StatsCalculator.currentStreak(
            days([end, DateUtil.addDays(end, -1), DateUtil.addDays(end, -2)]),
            today: end,
          ).streakDays,
          3,
        );
      });
    }
    test('미완료만 있으면 기록 없음, 횟수만·0kg·13회 완료도 운동일', () {
      final incomplete = f.day(today, [
        f.e(f.bench, [f.s(40, 10, done: false)]),
      ]);
      expect(
        StatsCalculator.currentStreak([incomplete], today: today).hasAnyWorkout,
        false,
      );
      for (final entry in [
        f.e(f.pullup, [f.s(null, 12)]),
        f.e(f.bench, [f.s(0, 10)]),
        f.e(f.bench, [f.s(40, 13)]),
      ]) {
        expect(
          StatsCalculator.currentStreak([
            f.day(today, [entry]),
          ], today: today).streakDays,
          1,
        );
      }
    });
    test('오늘 미완료면 어제까지 유지, 자정 지나면 유예 종료', () {
      final records = days([DateTime(2026, 12, 6), DateTime(2026, 12, 7)])
        ..add(
          f.day(today, [
            f.e(f.bench, [f.s(40, 10, done: false)]),
          ]),
        );
      expect(
        StatsCalculator.currentStreak(records, today: today).streakDays,
        2,
      );
      expect(
        StatsCalculator.currentStreak(
          records,
          today: DateUtil.addDays(today, 1),
        ).streakDays,
        0,
      );
    });
    test('8주보다 긴 기록과 섞인 순서', () {
      expect(
        StatsCalculator.currentStreak(
          days([for (var i = 0; i < 100; i++) DateUtil.addDays(today, -i)]),
          today: today,
        ).streakDays,
        100,
      );
    });
  });

  group('예상 최대 무게', () {
    test('서로 다른 세트의 같은 추정값도 최근 날짜가 근거', () {
      final recent = DateTime(2026, 12, 8);
      final p = StatsCalculator.exerciseProgress(
        [
          f.day(DateTime(2026, 12, 7), [
            f.e(f.bench, [f.s(1.75, 6)]),
          ]),
          f.day(recent, [
            f.e(f.bench, [f.s(1.5, 12)]),
          ]),
        ],
        f.bench,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: recent,
      );
      expect(p.estimatedOneRepMax?.date, recent);
      expect(p.estimatedOneRepMax?.weightKg, 1.5);
    });
    final cases = <(double, int, double?)>[
      (60, 1, 60),
      (60, 2, 64),
      (60, 12, 84),
      (60, 13, null),
      (0, 10, null),
      (41.25, 1, 41.25),
      (41.25, 10, 55),
      (41.25, 12, 57.75),
      (41.25, 2, 44),
      (41.25, 3, 45.375),
      (40, 8, 50.6666666667),
      (-1, 10, null),
      (40, 0, null),
    ];
    for (final c in cases) {
      test('${c.$1}kg × ${c.$2}', () {
        final value = StatsCalculator.estimatedOneRepMaxKg(f.s(c.$1, c.$2));
        expect(value, c.$3 == null ? isNull : closeTo(c.$3!, 0.000001));
      });
    }
    test('미완료·null 제외', () {
      for (final set in [
        f.s(100, 5, done: false),
        f.s(null, 5),
        f.s(100, null),
      ]) {
        expect(StatsCalculator.estimatedOneRepMaxKg(set), isNull);
      }
    });
    test('전체 기간·모든 세트 최대, 종목 격리, 동률은 최근 근거', () {
      final old = DateTime(2026, 1, 1);
      final recent = DateTime(2026, 2, 1);
      final records = [
        f.day(old, [
          f.e(f.bench, [f.s(50, 12)]),
        ]),
        f.day(recent, [
          f.e(f.bench, [f.s(50, 12)]),
          f.e(f.bench, [f.s(40, 10)]),
        ]),
        f.day(today, [
          f.e(f.bench, [f.s(60, 1), f.s(100, 13), f.s(200, 1, done: false)]),
          f.e(f.squat, [f.s(100, 12)]),
        ]),
      ];
      for (final period in StatsPeriod.values) {
        for (final metric in ExerciseMetric.forType(RecordType.weightReps)) {
          final p = StatsCalculator.exerciseProgress(
            records,
            f.bench,
            period: period,
            metric: metric,
            today: today,
          );
          expect(p.estimatedOneRepMax?.valueKg, 70);
          expect(p.estimatedOneRepMax?.date, recent);
          expect(p.estimatedOneRepMax?.weightKg, 50);
          expect(p.estimatedOneRepMax?.reps, 12);
        }
      }
    });
    test('기록 없음·후보 없음·횟수만이면 null', () {
      for (final exercise in [f.bench, f.pullup]) {
        final p = StatsCalculator.exerciseProgress(
          [
            f.day(today, [
              f.e(exercise, [f.s(0, 10), f.s(40, 13)]),
            ]),
          ],
          exercise,
          period: StatsPeriod.all,
          metric: ExerciseMetric.defaultFor(exercise.recordType),
          today: today,
        );
        expect(p.estimatedOneRepMax, isNull);
      }
      expect(
        StatsCalculator.exerciseProgress(
          [],
          f.bench,
          period: StatsPeriod.all,
          metric: ExerciseMetric.maxWeight,
          today: today,
        ).estimatedOneRepMax,
        isNull,
      );
    });
  });
}
