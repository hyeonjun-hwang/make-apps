import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

void main() {
  final nov2 = DateTime(2026, 11, 2);
  final nov3 = DateTime(2026, 11, 3);

  testWidgets("'이번 주 N회'를 보여 주고 누르면 통계 탭", (tester) async {
    final deps = TestDeps();
    deps.stats.weekStats = WeekStats(
      weekStart: nov2,
      workoutDays: 3,
      totalVolumeKg: 0,
      previousWeekVolumeKg: 0,
    );
    await pumpApp(tester, deps: deps);

    expect(find.text('이번 주 3회'), findsOneWidget);
    await tester.tap(find.text('이번 주 3회'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/stats');
  });

  testWidgets('처음엔 오늘이 선택되고, 점은 운동한 날에만, 미래 날짜는 눌러도 무시', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(nov2, TestExercises.bench, [(kg: 40, reps: 10, done: true)])
      // 미완료 세트만 있는 날은 운동한 날이 아니다.
      ..seedEntry(nov3, TestExercises.bench, [(kg: 40, reps: 10, done: false)]);
    await pumpApp(tester, deps: deps);

    expect(find.text('오늘 · 11월 4일 (수)'), findsOneWidget);
    expect(find.byKey(const Key('day-dot-2026-11-02')), findsOneWidget);
    expect(find.byKey(const Key('day-dot-2026-11-03')), findsNothing);
    expect(find.byKey(const Key('day-dot-2026-11-04')), findsNothing);

    await tester.tap(find.byKey(const Key('day-2026-11-06')));
    await tester.pumpAndSettle();
    expect(find.text('오늘 · 11월 4일 (수)'), findsOneWidget);
  });

  testWidgets('운동 카드: 종목 수·완료 세트·볼륨·부위·이름 4개 + 외 N개, 누르면 S5', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(nov2, TestExercises.bench, [
        (kg: 40, reps: 10, done: true),
        (kg: 40, reps: 10, done: true),
        (kg: 40, reps: 10, done: false),
      ])
      ..seedEntry(nov2, TestExercises.inclineBench)
      ..seedEntry(nov2, TestExercises.dumbbellBench)
      ..seedEntry(nov2, TestExercises.deadlift)
      ..seedEntry(nov2, TestExercises.latPulldown)
      ..seedEntry(nov2, TestExercises.squat);
    await pumpApp(tester, deps: deps);

    await tester.tap(find.byKey(const Key('day-2026-11-02')));
    await tester.pumpAndSettle();

    expect(find.text('11월 2일 (월)'), findsWidgets);
    expect(find.text('6개'), findsOneWidget);
    expect(find.text('2세트'), findsOneWidget);
    expect(find.text('800kg'), findsOneWidget);
    expect(find.text('가슴 · 등 · 하체'), findsOneWidget);
    expect(
      find.text('벤치프레스, 인클라인 벤치프레스, 덤벨 벤치프레스, 데드리프트 외 2개'),
      findsOneWidget,
    );

    await tester.tap(find.text('800kg'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-02');
  });

  testWidgets('빈 상태의 [운동 추가]는 S5를 거쳐 S6을 연다', (tester) async {
    await pumpApp(tester);
    expect(find.text('아직 기록이 없어요'), findsOneWidget);

    await tester.tap(find.text('운동 추가'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-04/pick');

    // S6을 닫으면 S5가 남아 있다.
    router(tester).pop();
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-04');
  });

  testWidgets('빈 상태의 [지난 운동 불러오기]는 S7을 연다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('지난 운동 불러오기'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-04/import');
  });

  testWidgets('날짜 줄을 밀면 지난주로 가고, 그 주 날짜를 고를 수 있다', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(DateTime(2026, 10, 28), TestExercises.squat, [
      (kg: 100, reps: 5, done: true),
    ]);
    await pumpApp(tester, deps: deps);

    expect(find.byKey(const Key('day-2026-10-28')), findsNothing);
    await tester.drag(
      find.byKey(const Key('week-strip')),
      const Offset(250, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('day-dot-2026-10-28')), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-2026-10-28')));
    await tester.pumpAndSettle();
    expect(find.text('10월 28일 (수)'), findsWidgets);
    expect(find.text('500kg'), findsOneWidget);
  });
}
