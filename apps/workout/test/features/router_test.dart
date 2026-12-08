import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/features/auth/login_screen.dart';
import 'package:workout/features/home/home_screen.dart';

import '../fakes/test_harness.dart';

void main() {
  testWidgets('저장된 세션이 없으면 로그인 화면(S1)', (tester) async {
    await pumpApp(tester, deps: TestDeps(user: null));
    expect(currentPath(tester), '/login');
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('저장된 세션이 있으면 홈(S3)', (tester) async {
    await pumpApp(tester);
    expect(currentPath(tester), '/home');
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('로그인 성공 → 홈, 로그아웃 → 로그인', (tester) async {
    final deps = await pumpApp(tester, deps: TestDeps(user: null));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'me@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(EditableText),
      ),
      'password123',
    );
    await tester.pump();
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/home');
    expect(deps.auth.calls, ['signIn me@example.com']);

    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('로그아웃'), 200);
    await tester.ensureVisible(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    // 확인 창의 [로그아웃]
    await tester.tap(find.text('로그아웃').last);
    await tester.pumpAndSettle();

    expect(currentPath(tester), '/login');
    expect(deps.cleanupCalls, 1);
    expect(deps.auth.calls.last, 'signOut');
  });

  testWidgets('미래 날짜의 운동 화면 주소는 홈으로 돌려보낸다', (tester) async {
    await pumpApp(tester, location: '/workout/2026-11-05');
    expect(currentPath(tester), '/home');
  });
}
