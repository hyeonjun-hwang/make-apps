import 'package:app_core/app_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/test_harness.dart';

void main() {
  testWidgets('목록·미리보기·불러오기 후 S5로 교체', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(DateTime(2026, 10, 30), TestExercises.bench, [
        (kg: 40, reps: 20, done: true),
        (kg: 45, reps: 15, done: true),
      ])
      ..seedEntry(DateTime(2026, 10, 30), TestExercises.latPulldown, [
        (kg: 50, reps: 12, done: true),
      ])
      ..seedEntry(DateTime(2026, 10, 28), TestExercises.squat, [
        (kg: 80, reps: 5, done: true),
      ]);
    await pumpApp(tester, deps: deps, location: '/workout/2026-11-04/import');

    expect(deps.workouts.pastWorkoutsCalls, [testToday]);
    final newer = find.byKey(const Key('import-item-2026-10-30'));
    final older = find.byKey(const Key('import-item-2026-10-28'));
    expect(tester.getTopLeft(newer).dy, lessThan(tester.getTopLeft(older).dy));
    expect(find.text('가슴 · 등 · 2,075kg'), findsOneWidget);
    expect(find.text('벤치프레스, 랫풀다운'), findsOneWidget);

    await tester.tap(newer);
    await tester.pumpAndSettle();
    expect(find.text('2세트 · 40kg×20, 45kg×15'), findsOneWidget);
    expect(find.text('1세트 · 50kg×12'), findsOneWidget);

    await tester.tap(find.text('이 운동 불러오기'));
    await tester.pumpAndSettle();
    expect(
      deps.workouts.calls,
      contains('importWorkout 2026-10-30 2026-11-04'),
    );
    expect(currentPath(tester), '/workout/2026-11-04');
    // 홈 위에 S5 하나만 남는다(S7은 교체됨).
    router(tester).pop();
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/home');
  });

  testWidgets('S5에서 연 경우 불러온 뒤 S5로 돌아간다', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(DateTime(2026, 10, 30), TestExercises.bench, [
        (kg: 40, reps: 20, done: true),
      ])
      ..seedEntry(testToday, TestExercises.squat);
    await pumpApp(tester, deps: deps, location: '/workout/2026-11-04');

    await tester.tap(find.text('불러오기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-item-2026-10-30')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 운동 불러오기'));
    await tester.pumpAndSettle();

    expect(currentPath(tester), '/workout/2026-11-04');
    // 기존 종목 뒤에 덧붙었다.
    expect(find.text('1'), findsWidgets);
    expect(find.text('가슴 · 벤치프레스'), findsOneWidget);
    expect(find.text('하체 · 바벨 백스쿼트'), findsOneWidget);
    router(tester).pop();
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/home');
  });

  testWidgets('지난 운동이 없으면 빈 문구', (tester) async {
    await pumpApp(tester, location: '/workout/2026-11-04/import');
    expect(find.text('불러올 지난 운동이 없어요'), findsOneWidget);
  });

  testWidgets('끝까지 스크롤하면 다음 20개를 요청한다', (tester) async {
    final deps = TestDeps();
    for (var i = 1; i <= 25; i++) {
      deps.workouts.seedEntry(
        DateUtil.addDays(testToday, -i),
        TestExercises.bench,
        [(kg: 40, reps: 10, done: true)],
      );
    }
    await pumpApp(tester, deps: deps, location: '/workout/2026-11-04/import');
    expect(deps.workouts.pastWorkoutsCalls, hasLength(1));

    await tester.scrollUntilVisible(
      find.byKey(const Key('import-item-2026-10-15')),
      500,
    );
    await tester.pumpAndSettle();

    // 20번째 항목 = 10/15 → 그 날짜 이전을 요청.
    expect(deps.workouts.pastWorkoutsCalls, [
      testToday,
      DateTime(2026, 10, 15),
    ]);
    await tester.scrollUntilVisible(
      find.byKey(const Key('import-item-2026-10-10')),
      500,
    );
    expect(find.byKey(const Key('import-item-2026-10-10')), findsOneWidget);
  });
}
