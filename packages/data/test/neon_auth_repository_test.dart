import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _authUrl = 'https://auth.test/neondb/auth';
const _origin = 'https://auth.test';
const _user = {
  'id': 'dc42fa70-0000-4000-8000-000000000001',
  'email': 'me@example.com',
};
const _cookie = NeonAuthRepository.sessionCookieName;

/// 실제 Neon 응답처럼 URL 인코딩된 `token.signature` 쿠키 값.
const _sessionValue = 'abc123.sig%2Bpart%3D';

String _jwt({required int expSeconds}) {
  String b64(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${b64({'alg': 'EdDSA'})}.${b64({'exp': expSeconds})}.sig';
}

http.Response _json(Object? body, int status, {Map<String, String>? headers}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json', ...?headers},
    );

void main() {
  late MemorySessionStore store;
  late FixedClock clock;

  setUp(() {
    store = MemorySessionStore();
    clock = FixedClock(DateTime(2026, 11, 2, 12));
  });

  NeonAuthRepository repo(MockClientHandler handler) => NeonAuthRepository(
    authUrl: '$_authUrl/',
    httpClient: MockClient(handler),
    sessionStore: store,
    clock: clock,
  );

  test('쿠키 이름은 실제 Neon 값(__Secure-neon-auth.session_token)이다', () {
    expect(_cookie, '__Secure-neon-auth.session_token');
  });

  test('로그인: Origin을 보내고, 쿠키 값을 인코딩 그대로 저장하고, 이후 JWT를 받는다', () async {
    final auth = repo((request) async {
      switch (request.url.path) {
        case '/neondb/auth/sign-in/email':
          expect(request.method, 'POST');
          expect(request.headers['Origin'], _origin);
          expect(jsonDecode(request.body)['email'], 'me@example.com');
          return _json(
            {'user': _user, 'token': 'body-token-not-used'},
            200,
            headers: {
              'set-cookie':
                  '$_cookie=$_sessionValue; Max-Age=604800; Path=/; HttpOnly; Secure; SameSite=None',
            },
          );
        case '/neondb/auth/get-session':
          expect(request.headers['Cookie'], '$_cookie=$_sessionValue');
          return _json(
            {
              'user': _user,
              'session': {'expiresAt': '2026-11-09T00:00:00Z'},
            },
            200,
            headers: {'set-auth-jwt': 'header.payload.sig'},
          );
      }
      return http.Response('', 404);
    });

    final user = await auth.signIn(
      email: 'me@example.com',
      password: 'pw123456',
    );
    expect(user.id, _user['id']);
    expect(await store.read(), _sessionValue);
    expect(await store.readUser(), isNotNull);
    expect(await auth.currentUser(), user);
    expect(await auth.accessToken(forceRefresh: true), 'header.payload.sig');
  });

  test('세션이 없으면 currentUser와 accessToken은 null이고 네트워크를 안 부른다', () async {
    final auth = repo((_) async => fail('네트워크를 부르면 안 됨'));
    expect(await auth.currentUser(), isNull);
    expect(await auth.accessToken(), isNull);
  });

  test('오프라인이면 currentUser가 캐시된 사용자를 돌려준다', () async {
    await store.write(_sessionValue);
    await store.writeUser(jsonEncode(_user));
    final auth = repo((_) async => throw http.ClientException('offline'));
    expect(
      await auth.currentUser(),
      AuthUser(id: _user['id']!, email: _user['email']!),
    );
  });

  test('서버 5xx여도 currentUser는 캐시된 사용자를 돌려준다', () async {
    await store.write(_sessionValue);
    await store.writeUser(jsonEncode(_user));
    final auth = repo((_) async => http.Response('oops', 503));
    expect((await auth.currentUser())?.id, _user['id']);
  });

  test('get-session이 null이면(세션 무효) 저장소를 비우고 null', () async {
    await store.write(_sessionValue);
    await store.writeUser(jsonEncode(_user));
    final auth = repo((_) async => http.Response('null', 200));
    expect(await auth.currentUser(), isNull);
    expect(await store.read(), isNull);
    expect(await store.readUser(), isNull);
  });

  test('get-session에 set-auth-jwt가 없으면 /token을 쓴다', () async {
    await store.write(_sessionValue);
    final paths = <String>[];
    final auth = repo((request) async {
      paths.add(request.url.path);
      if (request.url.path.endsWith('/get-session')) {
        return _json({'user': _user, 'session': {}}, 200);
      }
      if (request.url.path.endsWith('/token')) {
        expect(request.headers['Cookie'], '$_cookie=$_sessionValue');
        return _json({'token': 'from.token.endpoint'}, 200);
      }
      return http.Response('', 404);
    });
    expect(await auth.accessToken(), 'from.token.endpoint');
    expect(paths, ['/neondb/auth/get-session', '/neondb/auth/token']);
  });

  test('/token이 401이면 accessToken은 null', () async {
    await store.write(_sessionValue);
    final auth = repo((request) async {
      if (request.url.path.endsWith('/get-session')) {
        return _json({'user': _user, 'session': {}}, 200);
      }
      return _json({'code': 'UNAUTHORIZED', 'message': 'Unauthorized'}, 401);
    });
    expect(await auth.accessToken(), isNull);
  });

  test('유효한 JWT는 캐시하고, forceRefresh면 다시 받는다', () async {
    await store.write(_sessionValue);
    final exp =
        clock.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch ~/
        1000;
    var calls = 0;
    final auth = repo((request) async {
      calls++;
      return _json(
        {'user': _user, 'session': {}},
        200,
        headers: {'set-auth-jwt': _jwt(expSeconds: exp + calls)},
      );
    });
    final first = await auth.accessToken();
    expect(await auth.accessToken(), first);
    expect(calls, 1);
    final refreshed = await auth.accessToken(forceRefresh: true);
    expect(calls, 2);
    expect(refreshed, isNot(first));
  });

  test('만료가 가까운 JWT는 다시 받는다', () async {
    await store.write(_sessionValue);
    final soon =
        clock.now().add(const Duration(seconds: 10)).millisecondsSinceEpoch ~/
        1000;
    var calls = 0;
    final auth = repo((_) async {
      calls++;
      return _json(
        {'user': _user},
        200,
        headers: {'set-auth-jwt': _jwt(expSeconds: soon)},
      );
    });
    await auth.accessToken();
    await auth.accessToken();
    expect(calls, 2);
  });

  test('get-session의 새 세션 쿠키를 저장한다', () async {
    await store.write(_sessionValue);
    final auth = repo(
      (_) async => _json(
        {'user': _user, 'session': {}},
        200,
        headers: {
          'set-auth-jwt': 'a.b.c',
          'set-cookie': '$_cookie=renewed.sig%3D; Path=/; HttpOnly; Secure',
        },
      ),
    );
    await auth.accessToken();
    expect(await store.read(), 'renewed.sig%3D');
  });

  group('에러 코드 → 한국어 문구', () {
    Future<void> expectMessage(
      Future<Object?> Function(NeonAuthRepository) call,
      http.Response response,
      String message,
    ) async {
      final auth = repo((_) async => response);
      await expectLater(
        call(auth),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            message,
          ),
        ),
      );
      expect(await store.read(), isNull);
    }

    test('422 USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL → 이미 가입된 이메일이에요', () async {
      await expectMessage(
        (a) => a.signUp(email: 'me@example.com', password: 'pw123456'),
        _json({
          'code': 'USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL',
          'message': 'User already exists. Use another email.',
        }, 422),
        '이미 가입된 이메일이에요',
      );
    });

    test('400 PASSWORD_TOO_SHORT → 비밀번호는 8자 이상이어야 해요', () async {
      await expectMessage(
        (a) => a.signUp(email: 'me@example.com', password: 'short'),
        _json({
          'code': 'PASSWORD_TOO_SHORT',
          'message': 'Password too short',
        }, 400),
        '비밀번호는 8자 이상이어야 해요',
      );
    });

    test('400 VALIDATION_ERROR → 이메일 형식을 확인해 주세요', () async {
      await expectMessage(
        (a) => a.signUp(email: 'nope', password: 'pw123456'),
        _json({'code': 'VALIDATION_ERROR', 'message': 'Invalid body'}, 400),
        '이메일 형식을 확인해 주세요',
      );
    });

    test('401 INVALID_EMAIL_OR_PASSWORD → 이메일 또는 비밀번호가 맞지 않아요', () async {
      await expectMessage(
        (a) => a.signIn(email: 'me@example.com', password: 'wrong'),
        _json({
          'code': 'INVALID_EMAIL_OR_PASSWORD',
          'message': 'Invalid email or password',
        }, 401),
        '이메일 또는 비밀번호가 맞지 않아요',
      );
    });

    test('모르는 코드는 서버의 영어 문구 대신 한국어 기본 문구', () async {
      final auth = repo(
        (_) async =>
            _json({'code': 'SOMETHING_NEW', 'message': 'English text'}, 400),
      );
      await expectLater(
        auth.signIn(email: 'me@example.com', password: 'pw123456'),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            isNot(contains('English')),
          ),
        ),
      );
    });
  });

  test('가입은 Origin + name 필드를 보낸다', () async {
    final auth = repo((request) async {
      expect(request.url.path, '/neondb/auth/sign-up/email');
      expect(request.headers['Origin'], _origin);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.keys, containsAll(['email', 'password', 'name']));
      return _json(
        {'user': _user},
        200,
        headers: {'set-cookie': '$_cookie=$_sessionValue; Path=/'},
      );
    });
    await auth.signUp(email: 'me@example.com', password: 'pw123456');
    expect(await store.read(), _sessionValue);
  });

  test('로그인 연결 실패는 NetworkException', () async {
    final auth = repo((_) async => throw http.ClientException('offline'));
    await expectLater(
      auth.signIn(email: 'me@example.com', password: 'pw123456'),
      throwsA(isA<NetworkException>()),
    );
  });

  test('로그아웃: Origin·JSON 본문 {}을 보내고 폰의 세션·사용자를 지운다', () async {
    await store.write(_sessionValue);
    await store.writeUser(jsonEncode(_user));
    final auth = repo((request) async {
      expect(request.url.path, '/neondb/auth/sign-out');
      expect(request.headers['Origin'], _origin);
      expect(request.headers['Content-Type'], startsWith('application/json'));
      expect(request.headers['Cookie'], '$_cookie=$_sessionValue');
      expect(request.body, '{}');
      return _json({'success': true}, 200);
    });
    await auth.signOut();
    expect(await store.read(), isNull);
    expect(await store.readUser(), isNull);
  });

  test('로그아웃은 서버가 403이어도 폰의 세션을 지운다', () async {
    await store.write(_sessionValue);
    await store.writeUser(jsonEncode(_user));
    final auth = repo(
      (_) async => _json({'code': 'MISSING_OR_NULL_ORIGIN'}, 403),
    );
    await auth.signOut();
    expect(await store.read(), isNull);
    expect(await store.readUser(), isNull);
  });

  test('로그아웃은 오프라인이어도 폰의 세션을 지운다', () async {
    await store.write(_sessionValue);
    final auth = repo((_) async => throw http.ClientException('offline'));
    await auth.signOut();
    expect(await store.read(), isNull);
  });
}
