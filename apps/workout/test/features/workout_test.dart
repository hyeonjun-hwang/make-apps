import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

final today = testToday;
const todayPath = '/workout/2026-11-04';

/// [entry]번째 종목의 [set]번째 세트 id.
String setId(TestDeps deps, int entry, int set) =>
    deps.workouts.dayOf(today)!.entries[entry].sets[set].id;

Finder kgField(String id) => find.descendant(
  of: find.byKey(Key('set-kg-$id')),
  matching: find.byType(EditableText),
);

Finder repsField(String id) => find.descendant(
  of: find.byKey(Key('set-reps-$id')),
  matching: find.byType(EditableText),
);

String fieldText(WidgetTester tester, Finder f) =>
    tester.widget<EditableText>(f).controller.text;

IconButton doneButton(WidgetTester tester, String id) =>
    tester.widget(find.byKey(Key('set-done-$id')));

void main() {
  testWidgets('종목 카드: 번호·부위·이름, 지난 기록 줄 / 첫 기록이에요', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(DateTime(2026, 10, 30), TestExercises.bench, [
        (kg: 40, reps: 20, done: true),
        (kg: 40, reps: 20, done: true),
        (kg: 45, reps: 5, done: false),
      ])
      ..seedEntry(today, TestExercises.bench, [(kg: 40, reps: 10, done: true)])
      ..seedEntry(today, TestExercises.pullUp, [
        (kg: null, reps: 8, done: false),
      ]);
    await pumpApp(tester, deps: deps, location: todayPath);

    expect(find.text('11월 4일 (수)'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.text('가슴 · 벤치프레스'), findsOneWidget);
    expect(find.text('등 · 풀업'), findsOneWidget);
    expect(find.text('지난번 10/30 · 40kg×20, 40kg×20'), findsOneWidget);
    expect(find.text('지난 세트 불러오기'), findsOneWidget);
    expect(find.text('첫 기록이에요'), findsOneWidget);
    expect(find.text('완료 1세트 · 볼륨 400kg'), findsOneWidget);
  });

  testWidgets('지난 세트 불러오기: 세트가 있으면 확인 후 덧붙인다', (tester) async {
    final deps = TestDeps();
    deps.workouts
      ..seedEntry(DateTime(2026, 10, 30), TestExercises.bench, [
        (kg: 40, reps: 20, done: true),
      ])
      ..seedEntry(today, TestExercises.bench, [
        (kg: 40, reps: 10, done: false),
      ]);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.text('지난 세트 불러오기'));
    await tester.pumpAndSettle();
    expect(find.text('기존 세트 뒤에 추가할까요?'), findsOneWidget);
    await tester.tap(find.text('추가'));
    await tester.pumpAndSettle();

    expect(deps.workouts.calls.last, startsWith('appendPreviousSets'));
    expect(deps.workouts.dayOf(today)!.entries.first.sets, hasLength(2));
  });

  testWidgets('세트 추가는 직전 세트를 복사, 세트 삭제는 실행 취소로 되돌린다', (tester) async {
    final deps = TestDeps();
    final we = deps.workouts.seedEntry(today, TestExercises.bench, [
      (kg: 42.5, reps: 10, done: true),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.byKey(Key('add-set-$we')));
    await tester.pumpAndSettle();
    final second = setId(deps, 0, 1);
    expect(fieldText(tester, kgField(second)), '42.5');
    expect(fieldText(tester, repsField(second)), '10');
    expect(doneButton(tester, second).tooltip, '세트 완료');

    await tester.tap(find.byKey(Key('remove-set-$we')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('set-done-$second')), findsNothing);
    expect(find.text('2세트를 삭제했어요'), findsOneWidget);

    await tester.tap(find.text('실행 취소'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('set-done-$second')), findsOneWidget);
    expect(deps.workouts.calls, contains('restoreSet $second'));
  });

  testWidgets('방금 친 값은 0.5초를 기다리지 않고 세트 추가 전에 저장된다', (tester) async {
    final deps = TestDeps();
    final we = deps.workouts.seedEntry(today, TestExercises.bench, [
      (kg: 40, reps: 10, done: false),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);
    final first = setId(deps, 0, 0);

    await tester.enterText(kgField(first), '45');
    await tester.pump();
    await tester.tap(find.byKey(Key('add-set-$we')));
    await tester.pumpAndSettle();

    expect(
      deps.workouts.calls,
      containsAllInOrder(['updateSet $first 45.0 10', 'addSet $we']),
    );
    expect(fieldText(tester, kgField(setId(deps, 0, 1))), '45');
  });

  testWidgets('kg 칸: 42.5는 들어가고 1000·음수는 안 들어간다. 0.5초 뒤 저장', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench, [
      (kg: null, reps: 10, done: false),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);
    final id = setId(deps, 0, 0);

    await tester.enterText(kgField(id), '42.5');
    await pumpSaveDelay(tester);
    expect(fieldText(tester, kgField(id)), '42.5');
    expect(deps.workouts.calls, contains('updateSet $id 42.5 10'));

    await tester.enterText(kgField(id), '1000');
    await tester.pump();
    expect(fieldText(tester, kgField(id)), '42.5');

    await tester.enterText(kgField(id), '-5');
    await tester.pump();
    expect(fieldText(tester, kgField(id)), '42.5');

    await tester.enterText(kgField(id), '42.555');
    await tester.pump();
    expect(fieldText(tester, kgField(id)), '42.5');
  });

  testWidgets('0.25 단위가 아니면 저장하지 않고 안내한다', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench, [
      (kg: 40, reps: 10, done: false),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);
    final id = setId(deps, 0, 0);

    await tester.enterText(kgField(id), '42.3');
    await pumpSaveDelay(tester);
    expect(find.text(SetRules.weightErrorMessage), findsOneWidget);
    expect(
      deps.workouts.calls.where((c) => c.startsWith('updateSet')),
      isEmpty,
    );
    expect(doneButton(tester, id).onPressed, isNull);
  });

  testWidgets('횟수만 종목에는 kg 칸이 없다', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.pullUp, [
      (kg: null, reps: 8, done: false),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);
    final id = setId(deps, 0, 0);

    expect(find.text('kg'), findsNothing);
    expect(find.byKey(Key('set-kg-$id')), findsNothing);
    expect(repsField(id), findsOneWidget);
    expect(doneButton(tester, id).onPressed, isNotNull);
  });

  testWidgets('빈 세트는 완료 버튼이 꺼져 있고, 채우면 완료할 수 있다', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench, [
      (kg: null, reps: null, done: false),
    ]);
    await pumpApp(tester, deps: deps, location: todayPath);
    final id = setId(deps, 0, 0);

    expect(doneButton(tester, id).onPressed, isNull);

    await tester.enterText(kgField(id), '60');
    await tester.pump();
    expect(doneButton(tester, id).onPressed, isNull);
    await tester.enterText(repsField(id), '5');
    await tester.pump();
    expect(doneButton(tester, id).onPressed, isNotNull);

    // 완료를 누르면 입력값을 먼저 저장하고 완료로 바꾼다.
    await tester.tap(find.byKey(Key('set-done-$id')));
    await tester.pumpAndSettle();
    expect(
      deps.workouts.calls,
      containsAllInOrder(['updateSet $id 60.0 5', 'setCompleted $id true']),
    );
    expect(doneButton(tester, id).tooltip, '완료 취소');
    expect(find.text('완료 1세트 · 볼륨 300kg'), findsOneWidget);
  });

  testWidgets('⋮ 메뉴로 아래로 이동', (tester) async {
    final deps = TestDeps();
    final first = deps.workouts.seedEntry(today, TestExercises.bench);
    deps.workouts.seedEntry(today, TestExercises.squat);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.byKey(Key('entry-menu-$first')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('아래로 이동'));
    await tester.pumpAndSettle();

    expect(deps.workouts.calls, contains('moveExercise $first 1'));
    expect(
      tester.getTopLeft(find.text('하체 · 바벨 백스쿼트')).dy,
      lessThan(tester.getTopLeft(find.text('가슴 · 벤치프레스')).dy),
    );
  });

  testWidgets('⋮ 종목 삭제는 확인 창을 띄운다', (tester) async {
    final deps = TestDeps();
    final we = deps.workouts.seedEntry(today, TestExercises.bench);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.byKey(Key('entry-menu-$we')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('종목 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('이 종목을 삭제할까요?'), findsOneWidget);
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(deps.workouts.calls, contains('removeExercise $we'));
  });

  testWidgets('이 날 운동 전체 삭제: 확인 후 삭제하고 화면을 닫는다', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.byKey(const Key('workout-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 날 운동 전체 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('이 날 운동을 모두 삭제할까요?'), findsOneWidget);

    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(deps.workouts.calls, contains('deleteDay 2026-11-04'));
    expect(currentPath(tester), '/home');
  });

  testWidgets('종목 없이 나가면 discardIfEmpty를 부른다', (tester) async {
    final deps = await pumpApp(tester, location: '/workout/2026-11-03');
    expect(find.text('아직 추가한 운동이 없어요'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/home');
    expect(deps.workouts.calls, contains('discardIfEmpty 2026-11-03'));
  });

  testWidgets('메모는 1,000자까지만 들어가고 0.5초 뒤 저장', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench);
    await pumpApp(tester, deps: deps, location: todayPath);

    final memo = find.byKey(const Key('workout-memo'));
    await tester.ensureVisible(memo);
    await tester.enterText(memo, 'a' * 1001);
    await pumpSaveDelay(tester);

    expect(tester.widget<TextField>(memo).controller!.text, hasLength(1000));
    expect(deps.workouts.calls, contains('updateMemo 2026-11-04 1000'));
  });

  testWidgets('하단 [운동 추가]·[불러오기]', (tester) async {
    final deps = TestDeps();
    deps.workouts.seedEntry(today, TestExercises.bench);
    await pumpApp(tester, deps: deps, location: todayPath);

    await tester.tap(find.text('운동 추가'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-04/pick');
    router(tester).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('불러오기'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/workout/2026-11-04/import');
  });
}
