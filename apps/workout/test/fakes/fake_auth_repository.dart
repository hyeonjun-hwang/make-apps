import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';

/// 메모리 가짜 로그인. [signInError]/[signUpError]를 주면 그 예외를 던진다.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.user});

  AuthUser? user;
  AppException? signInError;
  AppException? signUpError;
  final calls = <String>[];

  @override
  Future<AuthUser?> currentUser() async => user;

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn $email');
    if (signInError != null) throw signInError!;
    return user = AuthUser(id: 'user-1', email: email);
  }

  @override
  Future<AuthUser> signUp({
    required String email,
    required String password,
  }) async {
    calls.add('signUp $email');
    if (signUpError != null) throw signUpError!;
    return user = AuthUser(id: 'user-1', email: email);
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    user = null;
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async =>
      user == null ? null : 'token';
}

class FakeAccountRepository implements AccountRepository {
  AppException? error;
  int deleteCalls = 0;

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    if (error != null) throw error!;
  }
}
