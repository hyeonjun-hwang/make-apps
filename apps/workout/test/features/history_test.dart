import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/test_harness.dart';

IconButton _iconButton(WidgetTester tester, String tooltip) => tester.widget(
  find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
);

Future<void> _openHistory(WidgetTester tester) async {
  await tester.tap(find.text('기록'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('이번 달에선 다음 달이 비활성, 이전 달로 넘길 수 있다', (tester) async {
    await pumpApp(tester);
    await _openHistory(tester);

    expect(find.text('2026년 11월'), findsOneWidget);
    expect(_iconButton(tester, '다음 달').onPressed, isNull);

    await tester.tap(find.byTooltip('이전 달'));
    await tester.pumpAndSettle();
    expect(find.text('2026년 10월'), findsOneWidget);
    expect(_iconButton(tester, '다음 달').onPressed, isNotNull);

    await tester.tap(find.byTooltip('다음 달'));
    await tester.pumpAndSettle();
    expect(find.text('2026년 11월'), findsOneWidget);
  });

  testWidgets('이번 달 목록은 최신순, 달력에 운동한 날 표시, 누르면 S5', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(DateTime(2026, 11, 1), TestExercises.bench, [
        (kg: 50, reps: 5, done: true),
      ])
      ..seedEntry(DateTime(2026, 11, 3), TestExercises.squat, [
        (kg: 80, reps: 5, done: true),
      ]);
    await pumpApp(tester, deps: deps);
    await _openHistory(tester);

    expect(find.byKey(const Key('cal-dot-2026-11-01')), findsOneWidget);
    expect(find.byKey(const Key('cal-dot-2026-11-03')), findsOneWidget);
    expect(find.byKey(const Key('cal-dot-2026-11-02')), findsNothing);

    final newer = find.byKey(const Key('month-item-2026-11-03'));
    final older = find.byKey(const Key('month-item-2026-11-01'));
    await tester.scrollUntilVisible(older, 200);
    await tester.ensureVisible(older);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(newer).dy, lessThan(tester.getTopLeft(older).dy));

    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-01');
  });

  testWidgets('달력에서 날짜를 누르면 그날 요약 카드', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(DateTime(2026, 11, 3), TestExercises.squat, [
      (kg: 80, reps: 5, done: true),
    ]);
    await pumpApp(tester, deps: deps);
    await _openHistory(tester);

    await tester.tap(find.byKey(const Key('cal-2026-11-03')));
    await tester.pumpAndSettle();
    expect(find.text('11월 3일 (화)'), findsWidgets);
    expect(find.text('400kg'), findsOneWidget);
  });

  testWidgets('이번 달 기록이 없으면 빈 문구', (tester) async {
    await pumpApp(tester);
    await _openHistory(tester);
    await tester.scrollUntilVisible(find.text('이번 달 기록이 없어요'), 200);
    expect(find.text('이번 달 기록이 없어요'), findsOneWidget);
  });
}
