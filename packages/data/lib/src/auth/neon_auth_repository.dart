import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:http/http.dart' as http;

import '../models/auth_user.dart';
import 'auth_repository.dart';
import 'session_store.dart';

/// Neon Auth(Managed Better Auth)에 REST로 붙는 [AuthRepository].
///
/// Neon Auth에는 공식 Flutter SDK가 없어서 Better Auth의 HTTP 엔드포인트를
/// 직접 호출한다. 근거 문서(2026-11 확인):
/// - 흐름: https://neon.com/docs/auth/authentication-flow
///   `POST /sign-up/email`, `POST /sign-in/email` → 세션 쿠키
///   `__Secure-neon-auth.session_token` 발급
/// - JWT: https://neon.com/docs/auth/guides/plugins/jwt
///   `GET /get-session` 응답 헤더 `set-auth-jwt`에 JWT가 담겨 온다.
///   없으면 `GET /token` → `{"token": "..."}`.
/// - 실제 Neon 확인 결과(2026-11-02):
///   - 쿠키 이름은 `__Secure-neon-auth.session_token`. 값은 `set-cookie`에 온
///     그대로(URL 인코딩된 `token.signature`) 저장하고 그대로 돌려보낸다.
///     응답 본문의 `token`이나 Bearer 헤더로는 세션이 인식되지 않는다.
///   - 모든 POST에 `Origin: <AUTH_URL의 origin>`이 필요하다(없으면
///     `400 MISSING_ORIGIN` / `403 MISSING_OR_NULL_ORIGIN`). 이 origin은 항상 신뢰됨.
///   - sign-out은 `Content-Type: application/json` + 본문 `{}`가 필요(없으면 415).
///   - get-session: 세션 유효 → 200 + `set-auth-jwt` 헤더, 무효 → 200 + `null`.
///
/// [authUrl]은 Neon 콘솔 Auth 화면의 "Auth URL" 전체
/// (예: `https://ep-xxx.neonauth.<region>.aws.neon.tech/neondb/auth`).
///
/// ⚠️ 실제 Neon 프로젝트에서 경로·쿠키·에러 코드가 문서와 다르면 이 파일만
/// 고친다(화면 코드는 [AuthRepository]에만 의존).
class NeonAuthRepository implements AuthRepository {
  NeonAuthRepository({
    required String authUrl,
    required http.Client httpClient,
    required SessionStore sessionStore,
    this.clock = const SystemClock(),
    this.timeout = const Duration(seconds: 15),
  }) : _authUrl = authUrl.endsWith('/')
           ? authUrl.substring(0, authUrl.length - 1)
           : authUrl,
       _origin = Uri.parse(authUrl).origin,
       _http = httpClient,
       _store = sessionStore;

  static const sessionCookieName = '__Secure-neon-auth.session_token';

  // 엔드포인트 경로(실제 Neon과 다르면 여기만 고친다).
  static const signUpPath = '/sign-up/email';
  static const signInPath = '/sign-in/email';
  static const signOutPath = '/sign-out';
  static const getSessionPath = '/get-session';
  static const tokenPath = '/token';

  final String _authUrl;

  /// 모든 POST에 붙이는 Origin(scheme://host, 경로 없음).
  final String _origin;
  final http.Client _http;
  final SessionStore _store;

  /// JWT 만료 판단용 시계.
  final Clock clock;
  final Duration timeout;

  String? _cachedJwt;

  @override
  Future<AuthUser> signUp({required String email, required String password}) =>
      _signInLike(signUpPath, {
        'email': email,
        'password': password,
        'name': email,
      });

  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      _signInLike(signInPath, {'email': email, 'password': password});

  @override
  Future<AuthUser?> currentUser() async {
    final token = await _store.read();
    if (token == null) return null;
    try {
      final session = await _getSession(token);
      return session?.user;
    } on NetworkException {
      return _cachedUser();
    } on ServerException {
      return _cachedUser();
    }
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    final cached = _cachedJwt;
    if (!forceRefresh && cached != null && !_isExpired(cached)) return cached;
    final token = await _store.read();
    if (token == null) return null;
    final session = await _getSession(token);
    if (session == null) return null;
    if (session.jwt != null) return _cachedJwt = session.jwt;
    return _cachedJwt = await _fetchTokenEndpoint(session.sessionToken);
  }

  @override
  Future<void> signOut() async {
    try {
      final token = await _store.read();
      if (token != null) {
        // 최선 노력: 어떤 응답·오류도 무시한다.
        await _http
            .post(
              Uri.parse('$_authUrl$signOutPath'),
              headers: {
                'Cookie': _cookie(token),
                'Content-Type': 'application/json',
                'Origin': _origin,
              },
              body: '{}',
            )
            .timeout(timeout);
      }
    } catch (_) {
      // 오프라인·403이어도 로그아웃은 폰에서 끝낸다.
    }
    _cachedJwt = null;
    await _store.clear();
  }

  Future<AuthUser> _signInLike(String path, Map<String, String> body) async {
    final http.Response response;
    try {
      response = await _call(
        () => _http.post(
          Uri.parse('$_authUrl$path'),
          headers: {'Content-Type': 'application/json', 'Origin': _origin},
          body: jsonEncode(body),
        ),
      );
    } on UnauthorizedException catch (e) {
      throw ValidationException('이메일 또는 비밀번호가 맞지 않아요', cause: e.cause);
    }
    final json = _decode(_text(response));
    final token = _sessionCookie(response);
    if (token == null ||
        json is! Map<String, dynamic> ||
        json['user'] == null) {
      throw const ValidationException('이메일 인증이 필요하거나 로그인에 실패했어요');
    }
    final user = AuthUser.fromJson(json['user'] as Map<String, dynamic>);
    await _store.write(token);
    await _store.writeUser(jsonEncode(user.toJson()));
    _cachedJwt = response.headers['set-auth-jwt'];
    return user;
  }

  /// 세션 확인. 서버가 "세션 없음"(null 본문·401·403)이라고 하면 저장소를 비우고 null.
  Future<({AuthUser user, String? jwt, String sessionToken})?> _getSession(
    String token,
  ) async {
    final http.Response response;
    try {
      response = await _call(
        () => _http.get(
          Uri.parse('$_authUrl$getSessionPath'),
          headers: {'Cookie': _cookie(token)},
        ),
      );
    } on UnauthorizedException {
      await _forget();
      return null;
    } on ValidationException catch (e) {
      if (e.cause case (403, _)) {
        await _forget();
        return null;
      }
      rethrow;
    }
    final json = _decode(_text(response));
    if (json is! Map<String, dynamic> || json['user'] == null) {
      await _forget();
      return null;
    }
    var sessionToken = token;
    final renewed = _sessionCookie(response);
    if (renewed != null && renewed != token) {
      await _store.write(renewed);
      sessionToken = renewed;
    }
    final user = AuthUser.fromJson(json['user'] as Map<String, dynamic>);
    await _store.writeUser(jsonEncode(user.toJson()));
    final jwt = response.headers['set-auth-jwt'];
    return (
      user: user,
      jwt: (jwt == null || jwt.isEmpty) ? null : jwt,
      sessionToken: sessionToken,
    );
  }

  /// `/token`이 401이면(세션이 막 끝남) null.
  Future<String?> _fetchTokenEndpoint(String token) async {
    final http.Response response;
    try {
      response = await _call(
        () => _http.get(
          Uri.parse('$_authUrl$tokenPath'),
          headers: {'Cookie': _cookie(token)},
        ),
      );
    } on UnauthorizedException {
      return null;
    }
    final json = _decode(_text(response));
    if (json case {'token': final String jwt} when jwt.isNotEmpty) return jwt;
    return null;
  }

  Future<void> _forget() async {
    _cachedJwt = null;
    await _store.clear();
  }

  Future<AuthUser?> _cachedUser() async {
    final raw = await _store.readUser();
    if (raw == null) return null;
    try {
      return AuthUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// HTTP 호출 + 상태 코드 → [AppException] 변환.
  /// 4xx의 `ValidationException.cause`는 `(statusCode, body)` 레코드.
  Future<http.Response> _call(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException catch (e) {
      throw NetworkException(cause: e);
    } on http.ClientException catch (e) {
      throw NetworkException(cause: e);
    }
    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;
    final body = _text(response);
    if (status == 401) throw UnauthorizedException(cause: body);
    if (status >= 400 && status < 500) {
      throw ValidationException(_message(body), cause: (status, body));
    }
    throw ServerException(statusCode: status, cause: body);
  }

  static String _cookie(String token) => '$sessionCookieName=$token';

  /// charset이 없어도 한글이 깨지지 않도록 항상 UTF-8로 읽는다.
  static String _text(http.Response response) =>
      utf8.decode(response.bodyBytes);

  static Object? _decode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// `set-cookie` 헤더에서 세션 쿠키 값을 꺼낸다.
  static String? _sessionCookie(http.Response response) {
    final header = response.headers['set-cookie'];
    if (header == null) return null;
    final match = RegExp('${RegExp.escape(sessionCookieName)}=([^;,]*)')
        .firstMatch(header);
    final value = match?.group(1);
    return (value == null || value.isEmpty) ? null : value;
  }

  /// Better Auth 에러 본문 `{"message": "...", "code": "..."}` → 한국어 문구.
  /// 서버의 영어 message는 절대 화면에 보여 주지 않는다.
  static String _message(String body) {
    final json = _decode(body);
    final code = json is Map<String, dynamic> ? json['code'] : null;
    if (code is String) {
      if (code.startsWith('USER_ALREADY_EXISTS')) return '이미 가입된 이메일이에요';
      if (code.startsWith('PASSWORD_TOO_SHORT')) return '비밀번호는 8자 이상이어야 해요';
      if (code.startsWith('PASSWORD_TOO_LONG')) return '비밀번호가 너무 길어요';
      if (code.startsWith('INVALID_EMAIL_OR_PASSWORD')) {
        return '이메일 또는 비밀번호가 맞지 않아요';
      }
      if (code == 'VALIDATION_ERROR' || code.startsWith('INVALID_EMAIL')) {
        return '이메일 형식을 확인해 주세요';
      }
    }
    return '요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요';
  }

  /// JWT의 `exp`가 30초 안에 끝나면 만료로 본다(서명 검증은 백엔드가 한다).
  bool _isExpired(String jwt) {
    try {
      final payload = jwt.split('.')[1];
      final json = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(payload))),
      );
      final exp = (json as Map<String, dynamic>)['exp'] as int;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
      return clock.now().isAfter(
        expiresAt.subtract(const Duration(seconds: 30)),
      );
    } catch (_) {
      return true;
    }
  }
}
