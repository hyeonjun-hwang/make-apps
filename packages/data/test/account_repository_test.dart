import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

DataApiClient _client(MockClientHandler handler) => DataApiClient(
  baseUrl: 'https://ep.apirest.test/neondb/rest/v1',
  httpClient: MockClient(handler),
  accessToken: () async => 'jwt',
  refreshAccessToken: () async => 'jwt2',
);

void main() {
  test(
    'DataApiAccountRepository는 /rpc/delete_my_account를 본문 {}로 호출한다',
    () async {
      late http.Request seen;
      final repo = DataApiAccountRepository(
        _client((request) async {
          seen = request;
          return http.Response('{"deleted":true}', 200);
        }),
      );
      await repo.deleteAccount();
      expect(seen.method, 'POST');
      expect(
        seen.url.toString(),
        'https://ep.apirest.test/neondb/rest/v1/rpc/delete_my_account',
      );
      expect(seen.headers['Authorization'], 'Bearer jwt');
      expect(jsonDecode(seen.body), <String, Object?>{});
    },
  );

  test('오프라인이면 NetworkException', () async {
    final repo = DataApiAccountRepository(
      _client((_) async => throw http.ClientException('x')),
    );
    await expectLater(repo.deleteAccount(), throwsA(isA<NetworkException>()));
  });
}
