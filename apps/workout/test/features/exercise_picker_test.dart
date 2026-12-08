import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/test_harness.dart';

const pickPath = '/workout/2026-11-04/pick';

Finder item(String id) => find.byKey(Key('picker-item-$id'));

void main() {
  testWidgets("검색 '벤치'는 띄어쓰기를 무시하고 벤치 종목만", (tester) async {
    await pumpApp(tester, location: pickPath);

    await tester.enterText(find.byKey(const Key('picker-search')), '벤치');
    await tester.pumpAndSettle();
    expect(item(TestExercises.bench.id), findsOneWidget);
    expect(item(TestExercises.inclineBench.id), findsOneWidget);
    expect(item(TestExercises.dumbbellBench.id), findsOneWidget);
    expect(item(TestExercises.deadlift.id), findsNothing);
    expect(find.text("'벤치' 새로 만들기"), findsOneWidget);

    await tester.enterText(find.byKey(const Key('picker-search')), '인클라인벤치');
    await tester.pumpAndSettle();
    expect(item(TestExercises.inclineBench.id), findsOneWidget);
    expect(item(TestExercises.bench.id), findsNothing);
  });

  testWidgets("부위 '등' 필터는 등 종목만", (tester) async {
    await pumpApp(tester, location: pickPath);

    await tester.tap(find.byKey(const Key('filter-등')));
    await tester.pumpAndSettle();
    expect(item(TestExercises.deadlift.id), findsOneWidget);
    expect(item(TestExercises.latPulldown.id), findsOneWidget);
    expect(item(TestExercises.pullUp.id), findsOneWidget);
    expect(item(TestExercises.bench.id), findsNothing);
    expect(item(TestExercises.squat.id), findsNothing);
  });

  testWidgets('여러 개를 고르면 고른 순서대로 addExercises 후 닫힌다', (tester) async {
    final deps = await pumpApp(tester, location: pickPath);
    expect(find.text('운동을 선택해 주세요'), findsOneWidget);

    await tester.tap(item(TestExercises.latPulldown.id));
    await tester.tap(item(TestExercises.bench.id));
    await tester.pumpAndSettle();
    expect(find.text('2개의 운동 추가하기'), findsOneWidget);

    // 아래 칩에서 빼고 다시 넣으면 순서가 뒤로 간다.
    await tester.tap(find.byTooltip('빼기').first);
    await tester.pumpAndSettle();
    expect(find.text('1개의 운동 추가하기'), findsOneWidget);
    await tester.tap(item(TestExercises.latPulldown.id));
    await tester.pumpAndSettle();

    await tester.tap(find.text('2개의 운동 추가하기'));
    await tester.pumpAndSettle();
    expect(
      deps.workouts.calls,
      contains('addExercises 2026-11-04 e-bench,e-lat'),
    );
    expect(currentPath(tester), '/home');
  });

  testWidgets("'검색어' 새로 만들기 → 저장하면 선택된 상태, '내 종목' 표시", (tester) async {
    final deps = await pumpApp(tester, location: pickPath);

    await tester.enterText(find.byKey(const Key('picker-search')), '케이블 풀오버');
    await tester.pumpAndSettle();
    expect(find.text('찾는 운동이 없나요?'), findsOneWidget);
    await tester.tap(find.text("'케이블 풀오버' 새로 만들기"));
    await tester.pumpAndSettle();

    expect(find.text('새 운동 만들기'), findsOneWidget);
    final nameField = find.byKey(const Key('exercise-form-name'));
    expect(tester.widget<TextField>(nameField).controller!.text, '케이블 풀오버');
    await tester.tap(find.byKey(const Key('form-part-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(deps.exercises.calls, ['createCustom 케이블 풀오버 back weight_reps']);
    expect(find.text('1개의 운동 추가하기'), findsOneWidget);
    final created = deps.exercises.exercises.last;
    expect(find.byKey(Key('picker-item-${created.id}')), findsOneWidget);
    expect(find.text('내 종목'), findsOneWidget);
  });

  testWidgets("띄어쓰기만 다른 이름은 '이미 있는 운동이에요'", (tester) async {
    await pumpApp(tester, location: pickPath);

    await tester.enterText(find.byKey(const Key('picker-search')), '벤치 프레스');
    await tester.pumpAndSettle();
    await tester.tap(find.text("'벤치 프레스' 새로 만들기"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-part-chest')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(find.text('이미 있는 운동이에요'), findsOneWidget);
    expect(find.text('새 운동 만들기'), findsOneWidget);
  });

  testWidgets('부위를 고르기 전에는 저장 버튼이 꺼져 있다', (tester) async {
    await pumpApp(tester, location: pickPath);
    await tester.tap(find.text('새 종목 만들기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('exercise-form-name')), '새 운동');
    await tester.pump();

    FilledButton save() => tester.widget(
      find.ancestor(of: find.text('저장'), matching: find.byType(FilledButton)),
    );
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const Key('form-part-other')));
    await tester.pump();
    expect(save().onPressed, isNotNull);
  });
}
