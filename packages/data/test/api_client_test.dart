import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ApiClient _client(MockClientHandler handler, {String? token}) => ApiClient(
  baseUrl: 'http://api.test',
  httpClient: MockClient(handler),
  accessToken: () async => token,
);

void main() {
  test('health는 /health를 호출해 상태를 읽는다', () async {
    final api = _client((request) async {
      expect(request.url.toString(), 'http://api.test/health');
      return http.Response(jsonEncode({'status': 'ok', 'env': 'dev'}), 200);
    });
    final health = await api.health();
    expect(health.isOk, isTrue);
    expect(health.environment, 'dev');
  });

  test('로그인 토큰이 있으면 Bearer 헤더를 붙이고 본문을 JSON으로 보낸다', () async {
    final api = _client((request) async {
      expect(request.headers['Authorization'], 'Bearer jwt-123');
      expect(request.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(request.body), {'a': 1});
      return http.Response('{"ok":true}', 200);
    }, token: 'jwt-123');
    expect(await api.post('/v1/things', body: {'a': 1}), {'ok': true});
  });

  test('HTTP 상태 코드를 AppException으로 바꾼다', () async {
    Future<void> expectThrows(int status, Matcher matcher, {String body = ''}) {
      final api = _client(
        (_) async => http.Response.bytes(utf8.encode(body), status),
      );
      return expectLater(api.get('/x'), throwsA(matcher));
    }

    await expectThrows(401, isA<UnauthorizedException>());
    await expectThrows(
      400,
      isA<ValidationException>().having(
        (e) => e.message,
        'message',
        '이름이 비었어요',
      ),
      body: jsonEncode({
        'error': {'code': 'invalid', 'message': '이름이 비었어요'},
      }),
    );
    await expectThrows(
      503,
      isA<ServerException>().having((e) => e.statusCode, 'statusCode', 503),
    );
  });

  test('연결 실패는 NetworkException이다', () async {
    final api = _client((_) async => throw http.ClientException('offline'));
    await expectLater(api.get('/x'), throwsA(isA<NetworkException>()));
  });

  group('401 → 토큰 갱신 후 1번 재시도', () {
    test('새 토큰으로 다시 보내 성공하면 결과를 돌려준다', () async {
      final seen = <String?>[];
      final api = ApiClient(
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          seen.add(request.headers['Authorization']);
          return request.headers['Authorization'] == 'Bearer fresh'
              ? http.Response('{"ok":true}', 200)
              : http.Response('', 401);
        }),
        accessToken: () async => 'stale',
        refreshAccessToken: () async => 'fresh',
      );
      expect(await api.post('/v1/x', body: {'a': 1}), {'ok': true});
      expect(seen, ['Bearer stale', 'Bearer fresh']);
    });

    test('갱신해도 401이면 UnauthorizedException (재시도는 1번뿐)', () async {
      var calls = 0;
      final api = ApiClient(
        baseUrl: 'http://api.test',
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('', 401);
        }),
        accessToken: () async => 'stale',
        refreshAccessToken: () async => 'fresh',
      );
      await expectLater(
        api.get('/v1/x'),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(calls, 2);
    });

    test('갱신 토큰이 null이면 재시도하지 않는다', () async {
      var calls = 0;
      final api = ApiClient(
        baseUrl: 'http://api.test',
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('', 401);
        }),
        accessToken: () async => 'stale',
        refreshAccessToken: () async => null,
      );
      await expectLater(
        api.get('/v1/x'),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(calls, 1);
    });
  });
}
