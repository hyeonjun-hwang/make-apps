import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart' show AccessTokenProvider;

/// Neon Data API(PostgREST 호환)의 RPC 호출 클라이언트. 앱 공용.
///
/// - `POST <baseUrl>/rpc/<함수>`, 본문 = 인자(JSON), `Authorization: Bearer <JWT>`.
/// - 토큰 문제로 보이는 응답이면 ① 같은 토큰으로 한 번 더 ② 실패하면
///   [refreshAccessToken]으로 새 토큰을 받아 한 번 더 ③ 그래도 실패하면
///   [UnauthorizedException]. RPC는 모두 멱등이라 다시 보내도 안전하다.
/// - 실패는 전부 [AppException]으로 바꾼다. 서버의 영어 `message`는 화면에
///   보여 줄 수 있는 한국어 문구(우리 함수의 RAISE, SQLSTATE 22023)일 때만 쓴다.
///
/// 에러 본문(PostgREST 형식): `{"code", "message", "details", "hint"}`.
class DataApiClient {
  DataApiClient({
    required String baseUrl,
    required http.Client httpClient,
    required this.accessToken,
    required this.refreshAccessToken,
    this.timeout = const Duration(seconds: 15),
  }) : _baseUrl = baseUrl.endsWith('/')
           ? baseUrl.substring(0, baseUrl.length - 1)
           : baseUrl,
       _http = httpClient;

  final String _baseUrl;
  final http.Client _http;

  /// 요청마다 불러서 JWT를 받는다. null이면 호출하지 않고 [UnauthorizedException].
  final AccessTokenProvider accessToken;

  /// 토큰 문제로 실패했을 때 캐시를 무시하고 새 JWT를 받는다.
  final AccessTokenProvider refreshAccessToken;

  final Duration timeout;

  /// `POST <baseUrl>/rpc/<function>`. 2xx면 디코드한 JSON(본문이 비면 null).
  Future<Object?> rpc(
    String function, {
    Map<String, Object?> params = const {},
  }) async {
    final uri = Uri.parse('$_baseUrl/rpc/$function');
    final token = await accessToken();
    if (token == null) throw const UnauthorizedException();

    var response = await _post(uri, params, token);
    var error = _ErrorBody.parse(response);
    if (_isAuthProblem(response.statusCode, error)) {
      // 1) 같은 토큰으로 한 번 더(실제 Neon: 막 발급된 JWT가 가끔 첫 호출에서 거부됨)
      response = await _post(uri, params, token);
      error = _ErrorBody.parse(response);
    }
    if (_isAuthProblem(response.statusCode, error)) {
      // 2) 새 토큰을 받아 한 번 더
      final fresh = await refreshAccessToken();
      if (fresh == null) throw UnauthorizedException(cause: error);
      response = await _post(uri, params, fresh);
      error = _ErrorBody.parse(response);
      // 3) 그래도 안 되면 로그인 만료
      if (_isAuthProblem(response.statusCode, error)) {
        throw UnauthorizedException(cause: error);
      }
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      final text = utf8.decode(response.bodyBytes);
      if (text.isEmpty) return null;
      try {
        return jsonDecode(text);
      } on FormatException catch (e) {
        throw ServerException(statusCode: status, cause: e);
      }
    }
    if (status == 400) {
      // 우리 함수의 RAISE(details = invalid_body / too_many_rows / invalid_query)는 한국어 문구
      if (error.code == '22023' && error.message.isNotEmpty) {
        throw ValidationException(error.message, cause: error);
      }
      // 22P05(NUL), 22P02(형식 오류) 등: 영어 문구는 보여 주지 않는다
      throw ValidationException('요청을 처리할 수 없어요', cause: error);
    }
    throw ServerException(statusCode: status, cause: error);
  }

  Future<http.Response> _post(
    Uri uri,
    Map<String, Object?> params,
    String token,
  ) async {
    try {
      return await _http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(params),
          )
          .timeout(timeout);
    } on TimeoutException catch (e) {
      throw NetworkException(cause: e);
    } on http.ClientException catch (e) {
      throw NetworkException(cause: e);
    }
  }

  static final _authWords = RegExp(
    'jwt|authorization|bearer|token',
    caseSensitive: false,
  );

  /// 토큰이 없거나 틀리거나 만료됐다는 응답인지.
  ///
  /// 실제 Neon Data API(2026-11-02 확인): 게이트웨이의 인증 실패는 전부
  /// **HTTP 400 + `code: null`**(키는 `detail`). 예: `missing authentication
  /// credentials…`, `JWT token has expired…`, `signature error`,
  /// `Provided authentication token is not a valid JWT encoding`.
  /// DB 함수의 "로그인 필요"는 `42501` + '로그인이 필요해요'(403).
  /// 테이블 권한 문제(`permission denied for table`, 42501)는 인증 문제가 아니다.
  static bool _isAuthProblem(int status, _ErrorBody e) {
    if (status >= 200 && status < 300) return false;
    if (status == 401) return true;
    if (e.code == '42501' && e.message == '로그인이 필요해요') return true;
    if (status == 400) {
      if (e.code == null) return true;
      if (e.code!.startsWith('PGRST3')) return true;
      // 키워드 검사는 게이트웨이(PGRST…) 에러에만. DB 에러(SQLSTATE, 예: 22P02의
      // "Token … is invalid")는 인증 문제가 아니다.
      if (e.code!.startsWith('PGRST') && _authWords.hasMatch(e.message)) {
        return true;
      }
    }
    return false;
  }
}

/// PostgREST 에러 본문.
class _ErrorBody {
  const _ErrorBody({this.code, this.message = '', this.details});

  factory _ErrorBody.parse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return const _ErrorBody();
    }
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is Map<String, dynamic>) {
        return _ErrorBody(
          code: json['code']?.toString(),
          message: json['message']?.toString() ?? '',
          // DB 에러는 `details`, 게이트웨이 에러는 `detail`
          details: (json['details'] ?? json['detail'])?.toString(),
        );
      }
    } catch (_) {
      // JSON이 아니면 빈 에러로 본다.
    }
    return const _ErrorBody();
  }

  final String? code;
  final String message;
  final String? details;

  @override
  String toString() =>
      'DataApiError(code: $code, message: $message, details: $details)';
}
