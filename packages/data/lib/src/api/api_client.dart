import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:http/http.dart' as http;

import '../models/health_status.dart';

/// 로그인 토큰(JWT)을 돌려주는 함수. 로그인 안 했으면 `null`.
typedef AccessTokenProvider = Future<String?> Function();

/// 공통 백엔드(apps/backend) 호출 클라이언트.
///
/// - 로그인 상태면 모든 요청에 `Authorization: Bearer <JWT>`를 붙인다.
/// - 401이 오면 [refreshAccessToken]으로 새 토큰을 받아 **한 번만** 다시 보낸다.
///   그래도 401이면 [UnauthorizedException].
/// - 실패는 전부 [AppException]으로 바꿔서 던진다.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required http.Client httpClient,
    this.accessToken,
    this.refreshAccessToken,
    this.timeout = const Duration(seconds: 15),
  }) : _baseUri = Uri.parse(baseUrl),
       _http = httpClient;

  final Uri _baseUri;
  final http.Client _http;

  /// 요청마다 불러서 JWT를 받는다.
  final AccessTokenProvider? accessToken;

  /// 401을 받았을 때 캐시를 무시하고 새 JWT를 받아 오는 함수.
  final AccessTokenProvider? refreshAccessToken;
  final Duration timeout;

  Future<HealthStatus> health() async =>
      HealthStatus.fromJson(await get('/health') as Map<String, dynamic>);

  Future<Object?> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<Object?> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<Object?> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);

  Future<Object?> delete(String path) => _send('DELETE', path);

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = _baseUri.replace(
      path: '${_baseUri.path}$path'.replaceAll('//', '/'),
      queryParameters: query,
    );
    var response = await _request(method, uri, body, await accessToken?.call());
    if (response.statusCode == 401 && refreshAccessToken != null) {
      final fresh = await refreshAccessToken!.call();
      if (fresh != null) response = await _request(method, uri, body, fresh);
    }

    // 서버가 charset을 안 보내도 한글이 깨지지 않도록 항상 UTF-8로 읽는다.
    final text = utf8.decode(response.bodyBytes);
    final decoded = text.isEmpty ? null : _tryDecode(text);
    final status = response.statusCode;
    if (status >= 200 && status < 300) return decoded;
    if (status == 401) throw UnauthorizedException(cause: decoded);
    if (status >= 400 && status < 500) {
      throw ValidationException(
        _errorMessage(decoded) ?? '요청을 처리할 수 없어요',
        cause: decoded,
      );
    }
    throw ServerException(statusCode: status, cause: decoded);
  }

  Future<http.Response> _request(
    String method,
    Uri uri,
    Object? body,
    String? token,
  ) async {
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      return await http.Response.fromStream(
        await _http.send(request).timeout(timeout),
      );
    } on TimeoutException catch (e) {
      throw NetworkException(cause: e);
    } on http.ClientException catch (e) {
      throw NetworkException(cause: e);
    }
  }

  static Object? _tryDecode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
    }
  }

  /// 백엔드 에러 형식: `{ "error": { "code": "...", "message": "..." } }`
  static String? _errorMessage(Object? decoded) {
    return switch (decoded) {
      {'error': {'message': final String message}} => message,
      _ => null,
    };
  }
}
