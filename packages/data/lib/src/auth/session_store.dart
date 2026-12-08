import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 로그인 세션 토큰과 마지막 로그인 사용자를 폰에 보관하는 곳.
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String sessionToken);

  /// 마지막으로 로그인한 사용자(AuthUser JSON). 오프라인 시작 때 쓴다.
  Future<String?> readUser();
  Future<void> writeUser(String userJson);

  /// 토큰 + 사용자 모두 삭제.
  Future<void> clear();
}

/// iOS 키체인 / Android 보안 저장소에 보관한다. 실제 앱에서 사용.
class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'auth.session_token';
  static const _userKey = 'auth.user';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String sessionToken) =>
      _storage.write(key: _key, value: sessionToken);

  @override
  Future<String?> readUser() => _storage.read(key: _userKey);

  @override
  Future<void> writeUser(String userJson) =>
      _storage.write(key: _userKey, value: userJson);

  @override
  Future<void> clear() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _userKey);
  }
}

/// 메모리에만 보관한다. 테스트용.
class MemorySessionStore implements SessionStore {
  String? _token;
  String? _user;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String sessionToken) async => _token = sessionToken;

  @override
  Future<String?> readUser() async => _user;

  @override
  Future<void> writeUser(String userJson) async => _user = userJson;

  @override
  Future<void> clear() async {
    _token = null;
    _user = null;
  }
}
