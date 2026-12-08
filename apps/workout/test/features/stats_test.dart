import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

Future<void> _openStats(WidgetTester tester) async {
  await tester.tap(find.text('통계'));
  await tester.pumpAndSettle();
}

final _benchItem = ExerciseStatsItem(
  exercise: TestExercises.bench,
  lastDate: DateTime(2026, 11, 3),
  bestWeightKg: 60,
);
final _pullUpItem = ExerciseStatsItem(
  exercise: TestExercises.pullUp,
  lastDate: DateTime(2026, 10, 30),
  bestReps: 20,
);

ExerciseProgress _benchProgress(int points) => ExerciseProgress(
  exercise: TestExercises.bench,
  points: [
    for (var i = 0; i < points; i++)
      ProgressPoint(date: DateTime(2026, 10, 20 + i * 5), value: 50.0 + i * 5),
  ],
  history: [
    for (var i = points - 1; i >= 0; i--)
      ExerciseHistoryItem(
        date: DateTime(2026, 10, 20 + i * 5),
        sets: [
          WorkoutSet(
            id: 's$i',
            position: 0,
            weightKg: 50.0 + i * 5,
            reps: 10,
            isCompleted: true,
          ),
        ],
      ),
  ],
  best: points == 0
      ? null
      : PersonalRecord(
          date: DateTime(2026, 10, 20 + (points - 1) * 5),
          reps: 10,
          weightKg: 50.0 + (points - 1) * 5,
        ),
);

void main() {
  testWidgets('이번 주 카드: N회 운동·총 볼륨·지난주 대비, 막대 8개', (tester) async {
    final deps = TestDeps();
    deps.stats.weekStats = WeekStats(
      weekStart: DateTime(2026, 11, 2),
      workoutDays: 3,
      totalVolumeKg: 5000,
      previousWeekVolumeKg: 3800,
    );
    await pumpApp(tester, deps: deps);
    await _openStats(tester);

    expect(find.text('이번 주 3회 운동'), findsOneWidget);
    expect(find.text('5,000kg'), findsOneWidget);
    expect(find.text('+1,200kg'), findsOneWidget);

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups, hasLength(8));
    expect(find.byKey(const Key('weekly-selected')), findsOneWidget);
    expect(find.text('11/2~11/8 · 0회'), findsOneWidget);
  });

  testWidgets('지난주보다 줄면 - 표시', (tester) async {
    final deps = TestDeps();
    deps.stats.weekStats = WeekStats(
      weekStart: DateTime(2026, 11, 2),
      workoutDays: 1,
      totalVolumeKg: 500,
      previousWeekVolumeKg: 800,
    );
    await pumpApp(tester, deps: deps);
    await _openStats(tester);
    expect(find.text('-300kg'), findsOneWidget);
  });

  testWidgets('종목이 없으면 빈 문구', (tester) async {
    await pumpApp(tester);
    await _openStats(tester);
    await tester.scrollUntilVisible(find.text('운동을 기록하면 통계가 보여요'), 200);
    expect(find.text('운동을 기록하면 통계가 보여요'), findsOneWidget);
  });

  testWidgets('종목 목록: 최고 기록 문구, 누르면 S9', (tester) async {
    final deps = TestDeps();
    deps.stats.statsList = [_benchItem, _pullUpItem];
    deps.stats.progress = (q) => _benchProgress(3);
    await pumpApp(tester, deps: deps);
    await _openStats(tester);

    final bench = find.byKey(const Key('stats-item-e-bench'));
    await tester.scrollUntilVisible(bench, 200);
    await tester.ensureVisible(bench);
    await tester.pumpAndSettle();
    expect(find.text('최고 60kg'), findsOneWidget);
    expect(find.text('최고 20회'), findsOneWidget);
    expect(find.text('가슴 · 마지막 11/3'), findsOneWidget);

    await tester.tap(bench);
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/stats/exercise/e-bench');
  });

  group('S9', () {
    testWidgets('기간·지표를 바꾸면 provider 인자가 바뀐다', (tester) async {
      final deps = TestDeps();
      deps.stats.statsList = [_benchItem];
      deps.stats.progress = (q) => _benchProgress(3);
      await pumpApp(tester, deps: deps, location: '/stats/exercise/e-bench');

      expect(find.text('벤치프레스'), findsOneWidget);
      expect(deps.stats.progressCalls.last, (
        exerciseId: 'e-bench',
        period: StatsPeriod.threeMonths,
        metric: ExerciseMetric.maxWeight,
      ));
      expect(find.byType(LineChart), findsOneWidget);

      await tester.tap(find.text('1개월'));
      await tester.pumpAndSettle();
      expect(deps.stats.progressCalls.last.period, StatsPeriod.oneMonth);

      await tester.tap(find.text('총 볼륨'));
      await tester.pumpAndSettle();
      expect(deps.stats.progressCalls.last, (
        exerciseId: 'e-bench',
        period: StatsPeriod.oneMonth,
        metric: ExerciseMetric.totalVolume,
      ));
    });

    testWidgets('개인 최고 기록 카드와 날짜별 기록, 누르면 S5', (tester) async {
      final deps = TestDeps();
      deps.stats.statsList = [_benchItem];
      deps.stats.progress = (q) => _benchProgress(3);
      await pumpApp(tester, deps: deps, location: '/stats/exercise/e-bench');

      expect(find.text('개인 최고 무게'), findsOneWidget);
      expect(find.byKey(const Key('pr-value')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('pr-value'))).data,
        '60kg',
      );
      expect(find.text('10회 · 10월 30일'), findsOneWidget);

      final row = find.byKey(const Key('history-2026-10-30'));
      await tester.scrollUntilVisible(row, 200);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(find.text('60kg×10'), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(currentPath(tester), '/workout/2026-10-30');
    });

    testWidgets("점이 1개면 '기록이 2번 이상 쌓이면 그래프가 보여요'", (tester) async {
      final deps = TestDeps();
      deps.stats.statsList = [_benchItem];
      deps.stats.progress = (q) => _benchProgress(1);
      await pumpApp(tester, deps: deps, location: '/stats/exercise/e-bench');

      expect(find.text('기록이 2번 이상 쌓이면 그래프가 보여요'), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
    });

    testWidgets('횟수만 종목은 최고 횟수/총 횟수 지표', (tester) async {
      final deps = TestDeps();
      deps.stats.statsList = [_pullUpItem];
      deps.stats.progress = (q) => ExerciseProgress(
        exercise: TestExercises.pullUp,
        points: [
          ProgressPoint(date: DateTime(2026, 10, 20), value: 12),
          ProgressPoint(date: DateTime(2026, 10, 30), value: 20),
        ],
        history: const [],
        best: PersonalRecord(date: DateTime(2026, 10, 30), reps: 20),
      );
      await pumpApp(tester, deps: deps, location: '/stats/exercise/e-pullup');

      expect(find.text('최고 횟수'), findsWidgets);
      expect(find.text('총 횟수'), findsOneWidget);
      expect(find.text('최고 무게'), findsNothing);
      expect(deps.stats.progressCalls.first.metric, ExerciseMetric.maxReps);
      expect(find.text('개인 최고 횟수'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('pr-value'))).data,
        '20회',
      );
    });
  });
}
