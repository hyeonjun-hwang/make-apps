import 'dart:convert';

import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workout/data/sync/sync_api.dart';
import 'package:workout/data/sync/sync_models.dart';

const _base = 'https://ep.apirest.test/neondb/rest/v1';

void main() {
  late http.Request seen;

  DataApiWorkoutSyncApi api(Object response) => DataApiWorkoutSyncApi(
    DataApiClient(
      baseUrl: _base,
      httpClient: MockClient((request) async {
        seen = request;
        return http.Response.bytes(utf8.encode(jsonEncode(response)), 200);
      }),
      accessToken: () async => 'jwt',
      refreshAccessToken: () async => 'jwt',
    ),
  );

  test('push: /rpc/workout_sync_push 본문 {"rows": {...}}, §3.2 응답 파싱', () async {
    final payload = PushPayload(
      sets: [
        {
          'id': 's1',
          'workout_exercise_id': 'we1',
          'position': 0,
          'weight_kg': 42.5,
          'reps': 10,
          'is_completed': true,
          'created_at': '2026-11-02T00:00:00.000Z',
          'updated_at': '2026-11-02T00:00:01.000Z',
          'deleted_at': null,
        },
      ],
    );
    final result = await api({
      'applied': ['s1'],
      'ignored': ['w1'],
      'rejected': [
        {
          'table': 'sets',
          'id': 's2',
          'code': 'invalid_value',
          'message': '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요',
        },
      ],
    }).push(payload);

    expect(seen.url.toString(), '$_base/rpc/workout_sync_push');
    expect(seen.method, 'POST');
    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body.keys, ['rows']);
    final rows = body['rows'] as Map<String, dynamic>;
    expect(rows.keys.toSet(), {
      'exercises',
      'workouts',
      'workout_exercises',
      'sets',
    });
    expect((rows['sets'] as List).single['weight_kg'], 42.5);

    expect(result.applied, ['s1']);
    expect(result.ignored, ['w1']);
    expect(result.rejected.single.table, 'sets');
    expect(result.rejected.single.id, 's2');
    expect(result.rejected.single.code, 'invalid_value');
  });

  test(
    'pull: /rpc/workout_sync_pull 본문 {"since":N,"lim":500}, §3.3 응답 파싱',
    () async {
      final result = await api({
        'changes': {
          'exercises': [
            {
              'id': 'e0000000-0000-4000-8000-000000000001',
              'user_id': null,
              'name': '벤치프레스',
              'body_part': 'chest',
              'record_type': 'weight_reps',
              'is_hidden': false,
              'created_at': '2026-11-02T00:00:00.000Z',
              'updated_at': '2026-11-02T00:00:00.000Z',
              'deleted_at': null,
              'server_seq': 1,
            },
          ],
          'workouts': [],
          'workout_exercises': [],
          'sets': [
            {'id': 's1', 'weight_kg': 40, 'server_seq': 7},
          ],
        },
        'next_cursor': 7,
        'has_more': true,
      }).pull(since: 3);

      expect(seen.url.toString(), '$_base/rpc/workout_sync_pull');
      expect(jsonDecode(seen.body), {'since': 3, 'lim': 500});
      expect(result.exercises.single['name'], '벤치프레스');
      expect(result.sets.single['weight_kg'], 40);
      expect(result.nextCursor, 7);
      expect(result.hasMore, isTrue);
    },
  );

  test('객체가 아닌 응답은 ServerException', () async {
    await expectLater(api([1, 2]).pull(since: 0), throwsA(isA<Exception>()));
  });
}
