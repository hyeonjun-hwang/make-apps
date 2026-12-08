import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://ep.apirest.test/neondb/rest/v1';

http.Response _err(
  int status, {
  String? code,
  String message = '',
  String? details,
}) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'code': code,
      'message': message,
      'details': details,
      'hint': null,
    }),
  ),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<http.Request> requests;
  late int refreshCalls;

  setUp(() {
    requests = [];
    refreshCalls = 0;
  });

  DataApiClient client(
    FutureOr<http.Response> Function(http.Request) handler, {
    String? token = 'jwt-1',
    String? refreshed = 'jwt-2',
    Duration timeout = const Duration(seconds: 15),
  }) => DataApiClient(
    baseUrl: '$_base/',
    httpClient: MockClient((r) async {
      requests.add(r);
      return handler(r);
    }),
    accessToken: () async => token,
    refreshAccessToken: () async {
      refreshCalls++;
      return refreshed;
    },
    timeout: timeout,
  );

  test('POST <DATA_API_URL>/rpc/<fn>, Bearer, JSON 본문 → 디코드한 JSON', () async {
    final api = client((_) => http.Response('{"applied":[]}', 200));
    final result = await api.rpc(
      'workout_sync_pull',
      params: {'since': 3, 'lim': 500},
    );
    expect(result, {'applied': []});
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.url.toString(), '$_base/rpc/workout_sync_pull');
    expect(r.headers['Authorization'], 'Bearer jwt-1');
    expect(r.headers['Content-Type'], startsWith('application/json'));
    expect(r.headers['Accept'], 'application/json');
    expect(jsonDecode(r.body), {'since': 3, 'lim': 500});
  });

  test('토큰이 null이면 호출 없이 UnauthorizedException', () async {
    final api = client((_) => fail('호출하면 안 됨'), token: null);
    await expectLater(api.rpc('f'), throwsA(isA<UnauthorizedException>()));
    expect(requests, isEmpty);
  });

  test('401 → 같은 토큰 재시도 실패 → 토큰 갱신 후 성공', () async {
    final api = client(
      (r) => r.headers['Authorization'] == 'Bearer jwt-2'
          ? http.Response('{"ok":true}', 200)
          : _err(401, code: 'PGRST301', message: 'JWT expired'),
    );
    expect(await api.rpc('f'), {'ok': true});
    expect(refreshCalls, 1);
    expect(requests.map((r) => r.headers['Authorization']), [
      'Bearer jwt-1',
      'Bearer jwt-1',
      'Bearer jwt-2',
    ]);
  });

  test("403 42501 '로그인이 필요해요'가 한 번 나면 같은 토큰 재시도로 성공(갱신 안 함)", () async {
    var calls = 0;
    final api = client((_) {
      calls++;
      return calls == 1
          ? _err(403, code: '42501', message: '로그인이 필요해요')
          : http.Response('{"ok":true}', 200);
    });
    expect(await api.rpc('f'), {'ok': true});
    expect(refreshCalls, 0);
    expect(requests.map((r) => r.headers['Authorization']), [
      'Bearer jwt-1',
      'Bearer jwt-1',
    ]);
  });

  test('게이트웨이 인증 실패(400, code null, detail 키)는 전부 인증 문제로 본다', () async {
    for (final message in [
      'missing authentication credentials: required authorization bearer token in JWT format',
      'JWT token has expired (exp=1762000000)',
      'signature error',
      'Provided authentication token is not a valid JWT encoding',
      'something new from the gateway',
    ]) {
      requests.clear();
      refreshCalls = 0;
      final api = client(
        (_) => http.Response.bytes(
          utf8.encode(
            jsonEncode({'code': null, 'message': message, 'detail': null}),
          ),
          400,
        ),
      );
      await expectLater(
        api.rpc('f'),
        throwsA(isA<UnauthorizedException>()),
        reason: message,
      );
      expect(requests, hasLength(3), reason: message);
      expect(refreshCalls, 1, reason: message);
    }
  });

  test('400 "missing authentication credentials…" → 같은 토큰 1회 + 갱신 1회, 또 실패하면 UnauthorizedException', () async {
    final api = client(
      (_) => _err(
        400,
        message: 'missing authentication credentials: required authorization bearer token in JWT format',
      ),
    );
    await expectLater(api.rpc('f'), throwsA(isA<UnauthorizedException>()));
    expect(refreshCalls, 1);
    expect(requests.map((r) => r.headers['Authorization']), [
      'Bearer jwt-1',
      'Bearer jwt-1',
      'Bearer jwt-2',
    ]);
  });

  test('갱신 토큰이 null이면 갱신 재시도 없이 UnauthorizedException', () async {
    final api = client((_) => _err(401), refreshed: null);
    await expectLater(api.rpc('f'), throwsA(isA<UnauthorizedException>()));
    expect(requests, hasLength(2));
    expect(refreshCalls, 1);
  });

  test('400 22023(우리 함수 RAISE) → ValidationException(한국어 message)', () async {
    final api = client(
      (_) => _err(
        400,
        code: '22023',
        message: '한 번에 보낼 수 있는 양(500행)을 넘었어요',
        details: 'too_many_rows',
      ),
    );
    await expectLater(
      api.rpc('workout_sync_push'),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '한 번에 보낼 수 있는 양(500행)을 넘었어요',
        ),
      ),
    );
    expect(refreshCalls, 0);
    expect(requests, hasLength(1));
  });

  test(
    '400 22P05(NUL)·22P02 등 → ValidationException(요청을 처리할 수 없어요), 재시도·영어 노출 없음',
    () async {
      for (final (code, message) in [
        ('22P05', 'unsupported Unicode escape sequence'),
        ('22P02', 'invalid input syntax for type json: Token "x" is invalid.'),
      ]) {
        requests.clear();
        final api = client((_) => _err(400, code: code, message: message));
        await expectLater(
          api.rpc('f'),
          throwsA(
            isA<ValidationException>().having(
              (e) => e.message,
              'message',
              '요청을 처리할 수 없어요',
            ),
          ),
          reason: code,
        );
        expect(requests, hasLength(1), reason: code);
      }
      expect(refreshCalls, 0);
    },
  );

  test('404 PGRST202(함수 없음 = 스키마 캐시 미갱신) → ServerException', () async {
    final api = client(
      (_) =>
          _err(404, code: 'PGRST202', message: 'Could not find the function'),
    );
    await expectLater(
      api.rpc('f'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'statusCode', 404),
      ),
    );
  });

  test("403 42501 '로그인이 필요해요'가 계속되면 같은 토큰 → 갱신 → Unauthorized", () async {
    final login = client((_) => _err(403, code: '42501', message: '로그인이 필요해요'));
    await expectLater(login.rpc('f'), throwsA(isA<UnauthorizedException>()));
    expect(refreshCalls, 1);
    expect(requests, hasLength(3));
  });

  test("403 42501 'permission denied for table'은 인증 문제가 아니라 ServerException(재시도 없음)", () async {
    final other = client(
      (_) => _err(
        403,
        code: '42501',
        message: 'permission denied for table workout_sets',
      ),
    );
    await expectLater(
      other.rpc('f'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'statusCode', 403),
      ),
    );
    expect(requests, hasLength(1));
    expect(refreshCalls, 0);
  });

  test('5xx → ServerException', () async {
    final api = client((_) => http.Response('upstream error', 503));
    await expectLater(
      api.rpc('f'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'statusCode', 503),
      ),
    );
  });

  test('연결 실패·타임아웃 → NetworkException', () async {
    final offline = client((_) => throw http.ClientException('offline'));
    await expectLater(offline.rpc('f'), throwsA(isA<NetworkException>()));

    final slow = client(
      (_) => Future.delayed(
        const Duration(seconds: 1),
        () => http.Response('{}', 200),
      ),
      timeout: const Duration(milliseconds: 20),
    );
    await expectLater(slow.rpc('f'), throwsA(isA<NetworkException>()));
  });

  test('2xx 빈 본문은 null', () async {
    final api = client((_) => http.Response('', 204));
    expect(await api.rpc('f'), isNull);
  });
}
