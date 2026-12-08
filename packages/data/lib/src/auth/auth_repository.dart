import '../models/auth_user.dart';

/// 로그인 기능의 약속(인터페이스). 화면·상태관리 코드는 이 타입에만 의존한다.
/// 실제 구현은 [NeonAuthRepository], 테스트에서는 가짜 구현으로 바꿔 끼운다.
abstract interface class AuthRepository {
  /// 저장된 세션의 사용자. 네트워크 실패(NetworkException/ServerException) 시
  /// 캐시된 사용자를 반환. 세션이 없거나 서버가 "세션 없음"이라고 하면 null.
  Future<AuthUser?> currentUser();

  /// 실패: ValidationException('이미 가입된 이메일이에요') — Better Auth code가
  ///       'USER_ALREADY_EXISTS'로 시작할 때
  ///       ValidationException('비밀번호는 8자 이상이어야 해요') — 'PASSWORD_TOO_SHORT'
  ///       NetworkException, ServerException
  Future<AuthUser> signUp({required String email, required String password});

  /// 실패: ValidationException('이메일 또는 비밀번호가 맞지 않아요') —
  ///       401 또는 'INVALID_EMAIL_OR_PASSWORD'
  Future<AuthUser> signIn({required String email, required String password});

  /// 서버 sign-out은 최선 노력(어떤 실패도 무시), 폰의 세션·사용자 캐시는 항상 삭제.
  Future<void> signOut();

  /// 백엔드용 JWT. 로그인 안 했으면 `null`.
  /// [forceRefresh]면 캐시 무시하고 get-session 재호출.
  /// get-session에 `set-auth-jwt`가 없으면 `GET <AUTH_URL>/token`의 `token`을 사용.
  /// get-session 응답에 새 세션 쿠키(set-cookie)가 있으면 저장소 갱신.
  Future<String?> accessToken({bool forceRefresh = false});
}
