import 'package:app_core/app_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/features/auth/auth_validators.dart';

import '../fakes/test_harness.dart';

Finder _field(String key) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byType(EditableText),
);

FilledButton _button(WidgetTester tester, String label) => tester.widget(
  find.ancestor(of: find.text(label), matching: find.byType(FilledButton)),
);

void main() {
  group('S1 로그인', () {
    testWidgets('두 칸이 다 채워져야 로그인 버튼이 켜진다', (tester) async {
      await pumpApp(tester, deps: TestDeps(user: null));
      expect(_button(tester, '로그인').onPressed, isNull);

      await tester.enterText(_field('login-email'), 'me@example.com');
      await tester.pump();
      expect(_button(tester, '로그인').onPressed, isNull);

      await tester.enterText(_field('login-password'), 'x');
      await tester.pump();
      expect(_button(tester, '로그인').onPressed, isNotNull);
    });

    testWidgets('틀린 비밀번호·오프라인 오류 문구를 보여 주고 홈으로 가지 않는다', (tester) async {
      final deps = TestDeps(user: null);
      await pumpApp(tester, deps: deps);

      deps.auth.signInError = const ValidationException('이메일 또는 비밀번호가 맞지 않아요');
      await tester.enterText(_field('login-email'), 'me@example.com');
      await tester.enterText(_field('login-password'), 'wrong-pass');
      await tester.pump();
      await tester.tap(find.text('로그인'));
      await tester.pumpAndSettle();
      expect(find.text('이메일 또는 비밀번호가 맞지 않아요'), findsOneWidget);
      expect(currentPath(tester), '/login');

      deps.auth.signInError = const NetworkException();
      await tester.tap(find.text('로그인'));
      await tester.pumpAndSettle();
      expect(find.text('인터넷 연결을 확인해 주세요'), findsOneWidget);
      expect(currentPath(tester), '/login');
    });

    testWidgets('비밀번호 보기 토글', (tester) async {
      await pumpApp(tester, deps: TestDeps(user: null));
      EditableText editable() => tester.widget(_field('login-password'));
      expect(editable().obscureText, isTrue);

      await tester.tap(find.byTooltip('비밀번호 보기'));
      await tester.pump();
      expect(editable().obscureText, isFalse);

      await tester.tap(find.byTooltip('비밀번호 숨기기'));
      await tester.pump();
      expect(editable().obscureText, isTrue);
    });

    testWidgets('회원가입 버튼으로 S2, 이미 계정이 있어요로 돌아온다', (tester) async {
      await pumpApp(tester, deps: TestDeps(user: null));
      await tester.tap(find.text('회원가입'));
      await tester.pumpAndSettle();
      expect(currentPath(tester), '/signup');

      await tester.tap(find.text('이미 계정이 있어요'));
      await tester.pumpAndSettle();
      expect(currentPath(tester), '/login');
    });
  });

  group('S2 회원가입', () {
    Future<TestDeps> openSignup(WidgetTester tester) async {
      final deps = await pumpApp(tester, deps: TestDeps(user: null));
      await tester.tap(find.text('회원가입'));
      await tester.pumpAndSettle();
      return deps;
    }

    testWidgets('이메일 형식·8자·확인 일치를 검사하고, 통과해야 버튼이 켜진다', (tester) async {
      await openSignup(tester);
      expect(_button(tester, '가입하기').onPressed, isNull);

      await tester.enterText(_field('signup-email'), 'not-an-email');
      await tester.pump();
      expect(find.text('이메일 형식을 확인해 주세요'), findsOneWidget);

      await tester.enterText(_field('signup-email'), 'new@example.com');
      await tester.enterText(_field('signup-password'), 'short');
      await tester.pump();
      expect(find.text('이메일 형식을 확인해 주세요'), findsNothing);
      expect(find.text('비밀번호는 8자 이상이어야 해요'), findsOneWidget);

      await tester.enterText(_field('signup-password'), 'longenough');
      await tester.enterText(_field('signup-confirm'), 'different1');
      await tester.pump();
      expect(find.text('비밀번호가 일치하지 않아요'), findsOneWidget);
      expect(_button(tester, '가입하기').onPressed, isNull);

      await tester.enterText(_field('signup-confirm'), 'longenough');
      await tester.pump();
      expect(find.text('비밀번호가 일치하지 않아요'), findsNothing);
      expect(_button(tester, '가입하기').onPressed, isNotNull);
    });

    testWidgets('이미 가입된 이메일이면 오류 문구, 성공하면 바로 홈', (tester) async {
      final deps = await openSignup(tester);
      deps.auth.signUpError = const ValidationException('이미 가입된 이메일이에요');
      await tester.enterText(_field('signup-email'), 'dup@example.com');
      await tester.enterText(_field('signup-password'), 'longenough');
      await tester.enterText(_field('signup-confirm'), 'longenough');
      await tester.pump();
      await tester.tap(find.text('가입하기'));
      await tester.pumpAndSettle();
      expect(find.text('이미 가입된 이메일이에요'), findsOneWidget);
      expect(currentPath(tester), '/signup');

      deps.auth.signUpError = null;
      await tester.tap(find.text('가입하기'));
      await tester.pumpAndSettle();
      expect(currentPath(tester), '/home');
    });
  });

  test('AuthValidators', () {
    expect(AuthValidators.isValidEmail('a@b.co'), isTrue);
    expect(AuthValidators.isValidEmail('a@b'), isFalse);
    expect(AuthValidators.isValidPassword('1234567'), isFalse);
    expect(AuthValidators.isValidPassword('12345678'), isTrue);
    expect(AuthValidators.confirmError('abcdefgh', 'abcdefgh'), isNull);
    expect(AuthValidators.emailError(''), isNull);
  });
}
