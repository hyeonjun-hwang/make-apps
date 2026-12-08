import 'package:app_core/app_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.text('설정'));
  await tester.pumpAndSettle();
}

String _syncLabel(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('settings-sync-label'))).data!;

Future<void> _tapListItem(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.scrollUntilVisible(f, 200);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

FilledButton _deleteButton(WidgetTester tester) =>
    tester.widget(find.byKey(const Key('delete-confirm')));

void main() {
  testWidgets('이메일·버전 표시, 동기화 문구: 모두 저장됨 → 대기 N건', (tester) async {
    final deps = await pumpApp(tester);
    await _openSettings(tester);

    expect(find.text('me@example.com'), findsOneWidget);
    expect(_syncLabel(tester), '모두 저장됨');
    expect(find.text('아직 동기화하지 않았어요'), findsOneWidget);

    deps.sync.status = SyncStatus(
      phase: SyncPhase.idle,
      pendingCount: 3,
      lastSyncedAt: DateTime(2026, 11, 4, 9, 5),
    );
    await tester.pumpAndSettle();
    expect(_syncLabel(tester), '동기화 대기 3건');
    expect(find.text('마지막 동기화 11월 4일 09:05'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-version')),
      200,
    );
    expect(find.text('0.1.0 (패치 3)'), findsOneWidget);
  });

  testWidgets('오프라인이면 오프라인', (tester) async {
    await pumpApp(tester, deps: TestDeps(online: false));
    await _openSettings(tester);
    expect(_syncLabel(tester), '오프라인');
  });

  testWidgets('[지금 동기화] → syncNow', (tester) async {
    final deps = await pumpApp(tester);
    await _openSettings(tester);
    await tester.tap(find.text('지금 동기화'));
    await tester.pump();
    expect(deps.sync.syncNowCalls, 1);
  });

  testWidgets('대기 중인 변경이 있으면 로그아웃 경고 문구', (tester) async {
    final deps = TestDeps();
    deps.sync.status = const SyncStatus(phase: SyncPhase.idle, pendingCount: 2);
    await pumpApp(tester, deps: deps);
    await _openSettings(tester);

    await _tapListItem(tester, '로그아웃');
    expect(find.text('아직 서버에 저장 안 된 기록이 2건 있어요. 로그아웃하면 사라져요'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(deps.auth.calls, isNot(contains('signOut')));
  });

  testWidgets('계정 삭제 2단계: 이메일이 다르면 버튼이 꺼지고, 맞으면 삭제 후 S1', (tester) async {
    final deps = await pumpApp(tester);
    await _openSettings(tester);

    await _tapListItem(tester, '계정 삭제');
    expect(find.text('모든 운동 기록이 영구 삭제돼요. 되돌릴 수 없어요.'), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();

    expect(_deleteButton(tester).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('delete-email')),
      'other@example.com',
    );
    await tester.pump();
    expect(_deleteButton(tester).onPressed, isNull);

    await tester.enterText(
      find.byKey(const Key('delete-email')),
      'me@example.com',
    );
    await tester.pump();
    expect(_deleteButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();

    expect(deps.account.deleteCalls, 1);
    expect(deps.cleanupCalls, 1);
    expect(currentPath(tester), '/login');
  });

  testWidgets('계정 삭제 중 오프라인 오류 문구를 보여 주고 아무것도 지우지 않는다', (tester) async {
    final deps = await pumpApp(tester);
    deps.account.error = const NetworkException();
    await _openSettings(tester);

    await _tapListItem(tester, '계정 삭제');
    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('delete-email')),
      'me@example.com',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('인터넷 연결을 확인해 주세요'), findsOneWidget);
    expect(deps.cleanupCalls, 0);
    expect(currentPath(tester), '/settings');
  });

  testWidgets('개인정보처리방침을 누르면 PRIVACY_POLICY_URL을 연다', (tester) async {
    final deps = await pumpApp(tester);
    await _openSettings(tester);
    await _tapListItem(tester, '개인정보처리방침');
    expect(deps.launchedUrls, [Uri.parse(testPrivacyUrl)]);
  });

  testWidgets('PRIVACY_POLICY_URL이 비어 있으면 링크를 숨긴다', (tester) async {
    final deps = TestDeps()..privacyUrl = '';
    await pumpApp(tester, deps: deps);
    await _openSettings(tester);
    expect(find.text('개인정보처리방침'), findsNothing);
  });

  group('S11 내 종목 관리', () {
    const cablePullover = Exercise(
      id: 'custom-a',
      name: '케이블 풀오버',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
      isCustom: true,
    );

    testWidgets('내 종목만 보이고, 숨기기를 누르면 setHidden', (tester) async {
      final deps = TestDeps();
      deps.exercises.exercises.add(cablePullover);
      await pumpApp(tester, deps: deps);
      await _openSettings(tester);
      await _tapListItem(tester, '내 종목 관리');

      expect(currentPath(tester), '/settings/exercises');
      expect(find.text('케이블 풀오버'), findsOneWidget);
      expect(find.text('벤치프레스'), findsNothing);
      expect(find.text('등 · 무게 × 횟수'), findsOneWidget);

      await tester.tap(find.byTooltip('숨기기'));
      await tester.pumpAndSettle();
      expect(deps.exercises.calls, ['setHidden custom-a true']);
      expect(find.text('등 · 무게 × 횟수 · 숨김'), findsOneWidget);
      expect(find.byTooltip('다시 보이기'), findsOneWidget);
    });

    testWidgets('누르면 수정 시트, 기록이 있으면 기록 방식 잠금', (tester) async {
      final deps = TestDeps();
      deps.exercises.exercises.add(cablePullover);
      deps.exercises.withRecords.add('custom-a');
      await pumpApp(tester, deps: deps, location: '/settings/exercises');

      await tester.tap(find.text('케이블 풀오버'));
      await tester.pumpAndSettle();
      expect(find.text('운동 수정'), findsOneWidget);
      expect(find.text('이미 기록이 있어서 기록 방식을 바꿀 수 없어요'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('exercise-form-name')),
        '케이블 풀 오버',
      );
      await tester.pump();
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(deps.exercises.calls, [
        'updateCustom custom-a 케이블 풀 오버 back weight_reps',
      ]);
      expect(find.text('운동 수정'), findsNothing);
      expect(find.text('케이블 풀 오버'), findsOneWidget);
    });

    testWidgets('내 종목이 없으면 빈 문구', (tester) async {
      await pumpApp(tester, location: '/settings/exercises');
      expect(find.text('직접 만든 운동이 없어요'), findsOneWidget);
    });
  });
}
