import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

const bench = Exercise(
  id: 'bench',
  name: '벤치프레스',
  bodyPart: BodyPart.chest,
  recordType: RecordType.weightReps,
  isCustom: false,
);
const squat = Exercise(
  id: 'squat',
  name: '바벨 백스쿼트',
  bodyPart: BodyPart.legs,
  recordType: RecordType.weightReps,
  isCustom: false,
);
const pullup = Exercise(
  id: 'pullup',
  name: '풀업',
  bodyPart: BodyPart.back,
  recordType: RecordType.repsOnly,
  isCustom: false,
);

var _seq = 0;
WorkoutSet s(double? kg, int? reps, {bool done = true}) => WorkoutSet(
  id: 's${_seq++}',
  position: _seq,
  weightKg: kg,
  reps: reps,
  isCompleted: done,
);

WorkoutExerciseEntry e(
  Exercise ex,
  List<WorkoutSet> sets, {
  int position = 0,
}) => WorkoutExerciseEntry(
  id: 'we${_seq++}',
  position: position,
  exercise: ex,
  sets: sets,
);

WorkoutDay day(DateTime date, List<WorkoutExerciseEntry> entries) =>
    WorkoutDay(id: 'w${date.toIso8601String()}', date: date, entries: entries);

void main() {
  // 2026-11-02 = 월요일
  final mon = DateTime(2026, 11, 2);

  group('주간 통계', () {
    test('월·수·금에 완료 세트 → 이번 주 3회', () {
      final days = [
        day(mon, [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 11, 4), [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 11, 6), [
          e(bench, [s(40, 10)]),
        ]),
      ];
      expect(
        StatsCalculator.weekStats(days, DateTime(2026, 11, 5)).workoutDays,
        3,
      );
    });

    test('일요일 23:59는 그 주, 월요일 00:00은 다음 주', () {
      final days = [
        day(DateTime(2026, 11, 8, 23, 59), [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 11, 9), [
          e(bench, [s(40, 10)]),
        ]),
      ];
      expect(StatsCalculator.weekStats(days, mon).workoutDays, 1);
      expect(
        StatsCalculator.weekStats(days, DateTime(2026, 11, 9)).workoutDays,
        1,
      );
      final counts = StatsCalculator.weeklyCounts(
        days,
        endingWeekOf: DateTime(2026, 11, 9),
        weeks: 2,
      );
      expect(counts.map((c) => c.workoutDays), [1, 1]);
    });

    test('미완료 세트만 있는 날은 횟수에 안 들어간다', () {
      final days = [
        day(mon, [
          e(bench, [s(40, 10, done: false)]),
        ]),
        day(DateTime(2026, 11, 3), [
          e(bench, [s(40, 10)]),
        ]),
      ];
      expect(StatsCalculator.weekStats(days, mon).workoutDays, 1);
    });

    test('볼륨과 지난주 대비', () {
      final days = [
        day(DateTime(2026, 10, 27), [
          e(bench, [s(40, 10), s(40, 10)]),
        ]), // 지난주 800
        day(mon, [
          e(bench, [s(50, 10), s(50, 10, done: false)]),
          e(pullup, [s(null, 12)]),
        ]), // 500
        day(DateTime(2026, 11, 5), [
          e(squat, [s(100, 15)]),
        ]), // 1500
      ];
      final w = StatsCalculator.weekStats(days, DateTime(2026, 11, 8));
      expect(w.weekStart, mon);
      expect(w.totalVolumeKg, 2000);
      expect(w.previousWeekVolumeKg, 800);
      expect(w.volumeDeltaKg, 1200);
    });

    test('최근 8주, 오래된 주 → 최근 주, 빈 주는 0', () {
      final days = [
        day(DateTime(2026, 9, 14), [
          e(bench, [s(40, 10)]),
        ]), // 8주 전 주(9/14 월)
        day(DateTime(2026, 10, 20), [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 10, 22), [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 9, 7), [
          e(bench, [s(40, 10)]),
        ]), // 범위 밖
      ];
      final counts = StatsCalculator.weeklyCounts(
        days,
        endingWeekOf: DateTime(2026, 11, 4),
      );
      expect(counts, hasLength(8));
      expect(counts.first.weekStart, DateTime(2026, 9, 14));
      expect(counts.last.weekStart, mon);
      expect(counts.last.weekEnd, DateTime(2026, 11, 8));
      expect(counts.map((c) => c.workoutDays), [1, 0, 0, 0, 0, 2, 0, 0]);
    });
  });

  group('종목 목록', () {
    test('완료 세트가 있는 종목만, 최근 순, 최고 기록', () {
      final days = [
        day(DateTime(2026, 10, 1), [
          e(bench, [s(60, 5)]),
          e(pullup, [s(null, 15)]),
        ]),
        day(DateTime(2026, 10, 10), [
          e(squat, [s(100, 5)]),
        ]),
        day(DateTime(2026, 10, 20), [
          e(bench, [s(55, 8)]),
          e(squat, [s(100, 5, done: false)]),
        ]),
      ];
      final items = StatsCalculator.exerciseStatsList(days);
      expect(items.map((i) => i.exercise.id), ['bench', 'squat', 'pullup']);
      expect(items[0].lastDate, DateTime(2026, 10, 20));
      expect(items[0].bestWeightKg, 60);
      expect(items[0].bestReps, isNull);
      expect(items[1].lastDate, DateTime(2026, 10, 10));
      expect(items[2].bestReps, 15);
      expect(items[2].bestWeightKg, isNull);
    });
  });

  group('종목 기록 변화', () {
    final today = DateTime(2026, 11, 2);
    final days = [
      day(DateTime(2026, 10, 26), [
        e(bench, [s(45, 10), s(50, 8)]),
      ]),
      day(DateTime(2026, 10, 28), [
        e(bench, [s(55, 6), s(70, 1, done: false)]),
      ]),
      day(DateTime(2026, 10, 30), [
        e(bench, [s(60, 5)]),
      ]),
    ];

    test('50 → 55 → 60 최고 무게 그래프, PR 60kg', () {
      final p = StatsCalculator.exerciseProgress(
        days,
        bench,
        period: StatsPeriod.threeMonths,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.points.map((x) => x.value), [50, 55, 60]);
      expect(p.points.map((x) => x.date), [
        DateTime(2026, 10, 26),
        DateTime(2026, 10, 28),
        DateTime(2026, 10, 30),
      ]);
      expect(p.best?.weightKg, 60);
      expect(p.best?.reps, 5);
      expect(p.best?.date, DateTime(2026, 10, 30));
      expect(p.history.map((h) => h.date).first, DateTime(2026, 10, 30));
      expect(p.history[1].sets, hasLength(1), reason: '미완료 세트 제외');
    });

    test('총 볼륨 지표', () {
      final p = StatsCalculator.exerciseProgress(
        days,
        bench,
        period: StatsPeriod.all,
        metric: ExerciseMetric.totalVolume,
        today: today,
      );
      expect(p.points.map((x) => x.value), [850, 330, 300]);
    });

    test('1개월 기간은 오늘 기준 1개월 전 같은 날부터', () {
      final more = [
        day(DateTime(2026, 10, 1), [
          e(bench, [s(40, 10)]),
        ]),
        day(DateTime(2026, 10, 2), [
          e(bench, [s(42.5, 10)]),
        ]),
        ...days,
      ];
      expect(StatsPeriod.oneMonth.startFrom(today), DateTime(2026, 10, 2));
      final p = StatsCalculator.exerciseProgress(
        more,
        bench,
        period: StatsPeriod.oneMonth,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.points.map((x) => x.value), [42.5, 50, 55, 60]);
      final all = StatsCalculator.exerciseProgress(
        more,
        bench,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(all.points, hasLength(5));
    });

    test('기간 시작일: 3개월·1년·전체, 말일 보정', () {
      expect(StatsPeriod.threeMonths.startFrom(today), DateTime(2026, 8, 2));
      expect(StatsPeriod.oneYear.startFrom(today), DateTime(2025, 11, 2));
      expect(StatsPeriod.all.startFrom(today), isNull);
      expect(
        StatsPeriod.oneMonth.startFrom(DateTime(2026, 3, 31)),
        DateTime(2026, 2, 28),
      );
    });

    test('repsOnly: 최고 횟수 / 총 횟수, PR 무게 null', () {
      final pd = [
        day(DateTime(2026, 10, 26), [
          e(pullup, [s(null, 8), s(null, 10)]),
        ]),
        day(DateTime(2026, 10, 28), [
          e(pullup, [s(null, 12)]),
        ]),
      ];
      final max = StatsCalculator.exerciseProgress(
        pd,
        pullup,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxReps,
        today: today,
      );
      expect(max.points.map((x) => x.value), [10, 12]);
      expect(max.best?.reps, 12);
      expect(max.best?.weightKg, isNull);
      final total = StatsCalculator.exerciseProgress(
        pd,
        pullup,
        period: StatsPeriod.all,
        metric: ExerciseMetric.totalReps,
        today: today,
      );
      expect(total.points.map((x) => x.value), [18, 12]);
      expect(ExerciseMetric.forType(RecordType.repsOnly), [
        ExerciseMetric.maxReps,
        ExerciseMetric.totalReps,
      ]);
      expect(
        ExerciseMetric.defaultFor(RecordType.weightReps),
        ExerciseMetric.maxWeight,
      );
    });

    test('PR 동률: 무게 같으면 횟수 많은 쪽, 그것도 같으면 최근 날짜', () {
      final pd = [
        day(DateTime(2026, 10, 1), [
          e(bench, [s(60, 5)]),
        ]),
        day(DateTime(2026, 10, 5), [
          e(bench, [s(60, 8)]),
        ]),
        day(DateTime(2026, 10, 9), [
          e(bench, [s(60, 8)]),
        ]),
        day(DateTime(2026, 10, 12), [
          e(bench, [s(60, 3)]),
        ]),
      ];
      final p = StatsCalculator.exerciseProgress(
        pd,
        bench,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.best?.reps, 8);
      expect(p.best?.date, DateTime(2026, 10, 9));
    });

    test('기록 없는 종목은 빈 결과', () {
      final p = StatsCalculator.exerciseProgress(
        days,
        squat,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      );
      expect(p.points, isEmpty);
      expect(p.history, isEmpty);
      expect(p.best, isNull);
    });
  });

  test('WorkoutSummary.fromDay: 40kg×10 완료 2 + 미완료 1 → 2세트·800kg', () {
    final d = day(mon, [
      e(bench, [s(40, 10), s(40, 10), s(40, 10, done: false)]),
      e(pullup, [s(null, 5, done: false)], position: 1),
      e(bench, [], position: 2),
    ]);
    final sum = WorkoutSummary.fromDay(d);
    expect(sum.completedSetCount, 2);
    expect(sum.totalVolumeKg, 800);
    expect(sum.exerciseCount, 3);
    expect(sum.bodyParts, [BodyPart.chest, BodyPart.back]);
    expect(sum.exerciseNames, ['벤치프레스', '풀업', '벤치프레스']);
    expect(sum.isWorkoutDay, isTrue);
  });

  test('WorkoutSet.volumeKg: 완료 세트만, repsOnly는 0', () {
    expect(s(40, 10).volumeKg, 400);
    expect(s(40, 10, done: false).volumeKg, 0);
    expect(s(null, 10).volumeKg, 0);
  });
}
