import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_user.dart';
import '../providers.dart';

/// 로그인 상태(현재 사용자)를 들고 있는 컨트롤러.
///
/// - `AsyncLoading` : 앱 시작 직후 저장된 세션 확인 중
/// - `AsyncData(null)` : 로그인 안 함
/// - `AsyncData(user)` : 로그인됨
class AuthController extends AsyncNotifier<AuthUser?> {
  @override
  Future<AuthUser?> build() => ref.read(authRepositoryProvider).currentUser();

  /// 성공 시 state = AsyncData(user). 실패 시 AppException을 그대로 throw하고
  /// state는 그대로 둔다(화면이 catch해서 e.message 표시).
  Future<void> signIn({required String email, required String password}) async {
    final user = await ref
        .read(authRepositoryProvider)
        .signIn(email: email, password: password);
    state = AsyncData(user);
  }

  Future<void> signUp({required String email, required String password}) async {
    final user = await ref
        .read(authRepositoryProvider)
        .signUp(email: email, password: password);
    state = AsyncData(user);
  }

  /// 폰 데이터 정리 훅 → 서버 로그아웃(최선 노력) + 세션 삭제 → 로그아웃 상태.
  Future<void> signOut() async {
    await ref.read(signOutCleanupProvider)();
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(null);
  }

  /// 서버 계정 삭제(실패 시 throw, 아무것도 지우지 않음) → 정리 훅 → 로그아웃.
  Future<void> deleteAccount() async {
    await ref.read(accountRepositoryProvider).deleteAccount();
    await ref.read(signOutCleanupProvider)();
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(null);
  }

  /// 백엔드 401이 토큰 갱신 후에도 계속될 때(세션 만료).
  /// 폰 기록은 지우지 않고(같은 사용자가 다시 로그인하면 이어서 동기화)
  /// 세션만 지운 뒤 로그아웃 상태로 바꾼다.
  Future<void> sessionExpired() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // 세션 삭제가 실패해도 화면은 로그인으로 보낸다.
    }
    state = const AsyncData(null);
  }
}
