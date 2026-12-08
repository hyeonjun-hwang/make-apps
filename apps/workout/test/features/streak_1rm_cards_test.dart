import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

void main() {
  testWidgets('글자 200%에서도 새 카드·설명 시트 줄바꿈', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final deps = TestDeps();
    deps.stats.streak = const StreakStats(
      streakDays: 1000,
      workedToday: false,
      hasAnyWorkout: true,
    );
    deps.stats.statsList = [
      ExerciseStatsItem(exercise: TestExercises.bench, lastDate: testToday),
    ];
    deps.stats.progress = (_) => ExerciseProgress(
      exercise: TestExercises.bench,
      points: const [],
      history: const [],
      estimatedOneRepMax: EstimatedOneRepMax(
        valueKg: 1234.5,
        weightKg: 999.75,
        reps: 8,
        date: testToday,
      ),
    );
    await pumpApp(tester, deps: deps);
    await tester.tap(find.text('통계'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    router(tester).push('/stats/exercise/e-bench');
    await tester.pumpAndSettle();
    final info = find.byTooltip('예상 최대 무게 설명 보기');
    await tester.scrollUntilVisible(info, 200);
    await tester.tap(info);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('확인'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
  });
  final cases = <(StreakStats, String, String)>[
    (
      const StreakStats(streakDays: 5, workedToday: true, hasAnyWorkout: true),
      '5일 연속',
      '오늘까지 이어졌어요',
    ),
    (
      const StreakStats(streakDays: 4, workedToday: false, hasAnyWorkout: true),
      '4일 연속',
      '오늘 운동하면 5일이 돼요',
    ),
    (
      const StreakStats(streakDays: 0, workedToday: false, hasAnyWorkout: true),
      '0일',
      '오늘 운동하면 다시 시작돼요',
    ),
    (
      const StreakStats(
        streakDays: 0,
        workedToday: false,
        hasAnyWorkout: false,
      ),
      '아직 기록이 없어요',
      '운동을 기록하면 연속 운동일이 보여요',
    ),
  ];
  for (final c in cases) {
    testWidgets('S8 ${c.$2}', (tester) async {
      final deps = TestDeps();
      deps.stats.streak = c.$1;
      await pumpApp(tester, deps: deps);
      await tester.tap(find.text('통계'));
      await tester.pumpAndSettle();
      expect(find.text('연속 운동'), findsOneWidget);
      expect(find.text(c.$2), findsOneWidget);
      expect(find.text(c.$3), findsOneWidget);
    });
  }
  for (final value in [72.8333333333, 41.25, 57.75, 60.0]) {
    testWidgets('S9 $value 반올림·근거·설명 시트', (tester) async {
      final deps = TestDeps();
      deps.stats.statsList = [
        ExerciseStatsItem(exercise: TestExercises.bench, lastDate: testToday),
      ];
      deps.stats.progress = (_) => ExerciseProgress(
        exercise: TestExercises.bench,
        points: const [],
        history: const [],
        estimatedOneRepMax: EstimatedOneRepMax(
          valueKg: value,
          weightKg: 57.5,
          reps: 8,
          date: DateTime(2026, 11, 28),
        ),
      );
      await pumpApp(tester, deps: deps, location: '/stats/exercise/e-bench');
      expect(find.text('예상 최대 무게'), findsOneWidget);
      expect(find.text('57.5kg×8 기준 · 11월 28일'), findsOneWidget);
      final expected = {
        72.8333333333: '72.8kg',
        41.25: '41.3kg',
        57.75: '57.8kg',
        60.0: '60kg',
      }[value];
      expect(
        tester.widget<Text>(find.byKey(const Key('orm-value'))).data,
        expected,
      );
      await tester.tap(find.byTooltip('예상 최대 무게 설명 보기'));
      await tester.pumpAndSettle();
      expect(find.text('예상 최대 무게란?'), findsOneWidget);
      expect(find.text('계산 방법'), findsOneWidget);
      expect(find.text('계산 방법 (Epley 공식)'), findsNothing);
      final formulaBox = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('무게 × (1 + 횟수 ÷ 30)'),
              matching: find.byType(Container),
            )
            .first,
      );
      final background = (formulaBox.decoration! as BoxDecoration).color!;
      final formulaContext = tester.element(find.text('무게 × (1 + 횟수 ÷ 30)'));
      final theme = Theme.of(formulaContext);
      expect(background, theme.colorScheme.surfaceContainerHighest);
      final foreground = DefaultTextStyle.of(formulaContext).style.color!;
      final light = background.computeLuminance();
      final dark = foreground.computeLuminance();
      expect((light + 0.05) / (dark + 0.05), greaterThanOrEqualTo(4.5));
      expect(find.text('무게 × (1 + 횟수 ÷ 30)'), findsOneWidget);
      expect(
        find.text(
          '지금까지 기록한 세트로 계산한, 한 번에 들 수 있는 최대 무게(1RM)예요. 1~12회 한 세트로만 계산하고, 실제로 든 무게와는 다를 수 있어요.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect(find.text('예상 최대 무게란?'), findsNothing);
    });
  }
  testWidgets('후보 없는 S9에는 카드와 안내 없음', (tester) async {
    final deps = TestDeps();
    deps.stats.statsList = [
      ExerciseStatsItem(exercise: TestExercises.pullUp, lastDate: testToday),
    ];
    deps.stats.progress = (_) => ExerciseProgress(
      exercise: TestExercises.pullUp,
      points: const [],
      history: const [],
    );
    await pumpApp(tester, deps: deps, location: '/stats/exercise/e-pullup');
    expect(find.text('예상 최대 무게'), findsNothing);
    expect(find.byTooltip('예상 최대 무게 설명 보기'), findsNothing);
  });
}
