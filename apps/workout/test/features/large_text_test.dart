import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

/// PRD 공통: 시스템 글자 크기를 키워도 글자가 넘치지 않는다(넘치면 테스트가 실패한다).
void main() {
  for (final location in [
    null,
    '/workout/2026-11-04',
    '/workout/2026-11-04/pick',
    '/workout/2026-11-04/import',
    '/stats/exercise/e-bench',
  ]) {
    testWidgets('글자 2배: ${location ?? '/home'}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final deps = TestDeps();
      deps.workouts
        ..seedEntry(DateTime(2026, 10, 30), TestExercises.bench, [
          (kg: 102.5, reps: 12, done: true),
          (kg: 102.5, reps: 10, done: true),
        ])
        ..seedEntry(testToday, TestExercises.bench, [
          (kg: 102.5, reps: 12, done: true),
          (kg: null, reps: null, done: false),
        ])
        ..seedEntry(testToday, TestExercises.pullUp, [
          (kg: null, reps: 12, done: false),
        ]);
      deps.stats.statsList = [
        ExerciseStatsItem(
          exercise: TestExercises.bench,
          lastDate: DateTime(2026, 11, 4),
          bestWeightKg: 102.5,
        ),
      ];
      deps.stats.progress = (q) => ExerciseProgress(
        exercise: TestExercises.bench,
        points: [
          ProgressPoint(date: DateTime(2026, 10, 30), value: 102.5),
          ProgressPoint(date: DateTime(2026, 11, 4), value: 102.5),
        ],
        history: const [],
        best: PersonalRecord(
          date: DateTime(2026, 11, 4),
          reps: 12,
          weightKg: 102.5,
        ),
      );
      await pumpApp(tester, deps: deps, location: location);
      expect(tester.takeException(), isNull);

      if (location == null) {
        for (final tab in ['기록', '통계', '설정']) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    });
  }
}
