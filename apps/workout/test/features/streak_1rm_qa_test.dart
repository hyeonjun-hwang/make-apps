import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

void main() {
  testWidgets('S8 연속 카드는 이번 주 아래이며 변경 알림으로 갱신', (tester) async {
    final deps = TestDeps();
    deps.stats.streak = const StreakStats(
      streakDays: 2,
      workedToday: false,
      hasAnyWorkout: true,
    );
    await pumpApp(tester, deps: deps);
    await tester.tap(find.text('통계'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('연속 운동')).dy,
      greaterThan(tester.getTopLeft(find.text('이번 주 0회 운동')).dy),
    );
    expect(find.text('2일 연속'), findsOneWidget);
    expect(find.text('오늘 운동하면 3일이 돼요'), findsOneWidget);
    deps.stats.streak = const StreakStats(
      streakDays: 3,
      workedToday: true,
      hasAnyWorkout: true,
    );
    deps.stats.changed();
    await tester.pumpAndSettle();
    expect(find.text('3일 연속'), findsOneWidget);
    expect(find.text('오늘까지 이어졌어요'), findsOneWidget);
    expect(find.text('오늘 운동하면 3일이 돼요'), findsNothing);
  });

  testWidgets('R20/R22 무게 종목 후보 감소 후 마지막 후보 없으면 카드 숨김', (tester) async {
    final deps = TestDeps();
    double? value = 70;
    deps.stats.statsList = [
      ExerciseStatsItem(exercise: TestExercises.bench, lastDate: testToday),
    ];
    deps.stats.progress = (_) => ExerciseProgress(
      exercise: TestExercises.bench,
      points: const [],
      history: const [],
      estimatedOneRepMax: value == null
          ? null
          : EstimatedOneRepMax(
              valueKg: value,
              weightKg: value == 70 ? 50 : 40,
              reps: value == 70 ? 12 : 10,
              date: testToday,
            ),
    );
    await pumpApp(tester, deps: deps, location: '/stats/exercise/e-bench');
    expect(find.text('70kg'), findsOneWidget);
    value = 160 / 3;
    deps.stats.changed();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('orm-value'))).data,
      '53.3kg',
    );
    value = null;
    deps.stats.changed();
    await tester.pumpAndSettle();
    expect(find.text('예상 최대 무게'), findsNothing);
    expect(find.byKey(const Key('orm-value')), findsNothing);
    expect(find.byTooltip('예상 최대 무게 설명 보기'), findsNothing);
  });
}
