/// 데모 계정 지우기: SEED_CREDS 파일의 계정으로 로그인 → delete_my_account RPC.
/// 직접 실행하지 말고 `store-assets/screenshots/tools/delete_demo.sh`로 실행한다.
/// 이메일·비밀번호·토큰은 출력하지 않는다.
@Tags(['real-neon'])
library;

import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workout/data/sync/sync_api.dart';

Map<String, String> _read(String path) {
  final file = File(path);
  if (!file.existsSync()) return {};
  final values = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#') || !t.contains('=')) continue;
    final i = t.indexOf('=');
    values[t.substring(0, i).trim()] = t.substring(i + 1).trim();
  }
  return values;
}

void main() {
  final env = _read('.env');
  final creds = _read(Platform.environment['SEED_CREDS'] ?? '');
  final skip = Platform.environment['DELETE_DEMO'] != '1'
      ? 'DELETE_DEMO=1 일 때만 실행'
      : (creds['DEMO_EMAIL'] == null || creds['DEMO_PASSWORD'] == null)
      ? 'SEED_CREDS 파일에 DEMO_EMAIL·DEMO_PASSWORD가 필요'
      : null;

  test('데모 계정 삭제', () async {
    void log(String s) => print('[delete] $s'); // ignore: avoid_print
    final client = http.Client();
    addTearDown(client.close);
    final auth = NeonAuthRepository(
      authUrl: env['NEON_AUTH_URL']!,
      httpClient: client,
      sessionStore: MemorySessionStore(),
    );
    final api = DataApiClient(
      baseUrl: env['DATA_API_URL']!,
      httpClient: client,
      accessToken: () => auth.accessToken(),
      refreshAccessToken: () => auth.accessToken(forceRefresh: true),
    );
    final email = creds['DEMO_EMAIL']!;
    final password = creds['DEMO_PASSWORD']!;
    await auth.signIn(email: email, password: password);
    final before = await DataApiWorkoutSyncApi(api).pull(since: 0);
    log('삭제 전 첫 페이지: workouts ${before.workouts.length}, sets ${before.sets.length}');

    await DataApiAccountRepository(api).deleteAccount();
    log('delete_my_account OK');

    // JWT는 아직 유효(최대 15분) → 내 행이 하나도 없는지
    final after = await DataApiWorkoutSyncApi(api).pull(since: 0);
    expect(after.workouts, isEmpty);
    expect(after.workoutExercises, isEmpty);
    expect(after.sets, isEmpty);
    expect(after.exercises.where((r) => r['user_id'] != null), isEmpty);
    log('삭제 후: workouts 0, workout_exercises 0, sets 0, 내 종목 0');

    await expectLater(
      NeonAuthRepository(
        authUrl: env['NEON_AUTH_URL']!,
        httpClient: client,
        sessionStore: MemorySessionStore(),
      ).signIn(email: email, password: password),
      throwsA(isA<ValidationException>()),
    );
    log('같은 계정으로 다시 로그인 → 실패(계정 없음)');
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));
}
