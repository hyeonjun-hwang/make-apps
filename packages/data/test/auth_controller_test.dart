import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = AuthUser(id: 'u1', email: 'me@example.com');

class _FakeAuthRepository implements AuthRepository {
  AuthUser? current;
  Object? signInError;
  int signOutCalls = 0;
  final log = <String>[];

  @override
  Future<AuthUser?> currentUser() async => current;

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    if (signInError != null) throw signInError!;
    return current = AuthUser(id: 'u1', email: email);
  }

  @override
  Future<AuthUser> signUp({required String email, required String password}) =>
      signIn(email: email, password: password);

  @override
  Future<void> signOut() async {
    signOutCalls++;
    log.add('signOut');
    current = null;
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async => 'jwt';
}

class _FakeAccountRepository implements AccountRepository {
  Object? error;
  int calls = 0;

  @override
  Future<void> deleteAccount() async {
    calls++;
    if (error != null) throw error!;
  }
}

void main() {
  late _FakeAuthRepository auth;
  late _FakeAccountRepository account;
  late int cleanupCalls;
  late ProviderContainer container;

  setUp(() {
    auth = _FakeAuthRepository();
    account = _FakeAccountRepository();
    cleanupCalls = 0;
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        accountRepositoryProvider.overrideWithValue(account),
        signOutCleanupProvider.overrideWithValue(() async {
          cleanupCalls++;
          auth.log.add('cleanup');
        }),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<AuthUser?> settled() => container.read(authControllerProvider.future);

  test('시작 때 저장된 세션의 사용자를 읽는다', () async {
    auth.current = _me;
    expect(await settled(), _me);
  });

  test('로그인 성공 → AsyncData(user)', () async {
    expect(await settled(), isNull);
    await container
        .read(authControllerProvider.notifier)
        .signIn(email: 'me@example.com', password: 'pw123456');
    expect(
      container.read(authControllerProvider),
      const AsyncData<AuthUser?>(_me),
    );
  });

  test('로그인 실패 → 예외를 그대로 던지고 state는 AsyncData(null) 유지', () async {
    expect(await settled(), isNull);
    auth.signInError = const ValidationException('이메일 또는 비밀번호가 맞지 않아요');
    await expectLater(
      container
          .read(authControllerProvider.notifier)
          .signIn(email: 'me@example.com', password: 'bad'),
      throwsA(isA<ValidationException>()),
    );
    final state = container.read(authControllerProvider);
    expect(state, isA<AsyncData<AuthUser?>>());
    expect(state.value, isNull);
  });

  test('signOut은 정리 훅을 먼저 부르고 로그아웃한다', () async {
    auth.current = _me;
    await settled();
    await container.read(authControllerProvider.notifier).signOut();
    expect(cleanupCalls, 1);
    expect(auth.log, ['cleanup', 'signOut']);
    expect(container.read(authControllerProvider).value, isNull);
  });

  test('deleteAccount 성공: 서버 삭제 → 정리 훅 → 로그아웃', () async {
    auth.current = _me;
    await settled();
    await container.read(authControllerProvider.notifier).deleteAccount();
    expect(account.calls, 1);
    expect(cleanupCalls, 1);
    expect(auth.signOutCalls, 1);
    expect(container.read(authControllerProvider).value, isNull);
  });

  test('deleteAccount 실패 시 예외를 던지고 정리 훅·로그아웃을 안 한다', () async {
    auth.current = _me;
    await settled();
    account.error = const NetworkException();
    await expectLater(
      container.read(authControllerProvider.notifier).deleteAccount(),
      throwsA(isA<NetworkException>()),
    );
    expect(cleanupCalls, 0);
    expect(auth.signOutCalls, 0);
    expect(container.read(authControllerProvider).value, _me);
  });

  test('sessionExpired는 정리 훅을 부르지 않고 로그아웃 상태로', () async {
    auth.current = _me;
    await settled();
    await container.read(authControllerProvider.notifier).sessionExpired();
    expect(cleanupCalls, 0);
    expect(container.read(authControllerProvider).value, isNull);
  });

  test('clockProvider 기본값은 SystemClock', () {
    expect(container.read(clockProvider), isA<SystemClock>());
  });
}
