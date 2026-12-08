/// 스토어 스크린샷용 데모 계정 만들기 + 8주치 샘플 기록을 실제 Neon에 올린다.
///
/// 직접 실행하지 말고 `store-assets/screenshots/tools/seed_demo.sh`로 실행한다
/// (이 파일을 apps/workout/test/ 아래로 잠시 복사해 `flutter test`로 돌리고 지운다).
///
/// - 계정: demo-shots-<ms>@example.com, 비밀번호는 무작위.
/// - 이메일·비밀번호는 SEED_CREDS 경로의 파일에만 쓴다(git 밖, 화면에 출력 안 함).
/// - "오늘"은 이 컴퓨터의 날짜(에뮬레이터와 같은 날짜여야 함).
@Tags(['real-neon'])
library;

import 'dart:io';
import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workout/data/local/workout_database.dart';
import 'package:workout/data/repositories/drift_workout_repository.dart';
import 'package:workout/data/sync/sync_api.dart';
import 'package:workout/data/sync/sync_engine.dart';
import 'package:workout/domain/domain.dart';

Map<String, String> _readEnv() {
  final file = File('.env');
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

String _ex(int n) => 'e0000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

// 기본 종목 id (lib/data/local/default_exercises.dart)
final bench = _ex(1);
final inclineDb = _ex(4);
final cableCross = _ex(8);
final pushup = _ex(10); // 횟수만
final deadlift = _ex(11);
final latPull = _ex(12);
final barbellRow = _ex(15);
final pullup = _ex(18); // 횟수만
final squat = _ex(21);
final legPress = _ex(23);
final rdl = _ex(27);
final calfRaise = _ex(32);
final ohp = _ex(33);
final lateral = _ex(36);
final facePull = _ex(39);
final hangingLegRaise = _ex(52); // 횟수만

/// (무게 또는 null, 횟수, 완료)
typedef SetSpec = (double?, int, bool);

/// 0..1 진행도에 따라 a→b 사이 값을 step 단위로 반올림.
double prog(double a, double b, double t, double step) =>
    ((a + (b - a) * t) / step).round() * step;

int progInt(int a, int b, double t) => (a + (b - a) * t).round();

List<SetSpec> sets(double? w, List<int> reps, {bool done = true}) => [
  for (final r in reps) (w, r, done),
];

/// 부위별 k번째 세션(0..6)의 종목·세트. t = k/6.
Map<String, List<SetSpec>> session(String part, int k) {
  final t = k / 6;
  switch (part) {
    case 'chest':
      const benchTop = [50.0, 52.5, 52.5, 55.0, 57.5, 57.5, 60.0];
      final b = benchTop[k];
      return {
        bench: [...sets(b, [8, 8, 7]), (b - 5, 10, true)],
        inclineDb: sets(prog(16, 20, t, 2), [10, 10, 9]),
        cableCross: sets(prog(15, 20, t, 2.5), [12, 12, 12]),
        pushup: sets(null, [progInt(20, 28, t), progInt(18, 25, t)]),
      };
    case 'back':
      return {
        deadlift: sets(prog(80, 100, t, 5), [5, 5, 5]),
        pullup: sets(null, [
          progInt(6, 10, t),
          progInt(6, 9, t),
          progInt(5, 8, t),
        ]),
        barbellRow: sets(prog(40, 50, t, 2.5), [8, 8, 8]),
        latPull: sets(prog(45, 55, t, 2.5), [10, 10, 10]),
      };
    case 'legs':
      const squatTop = [70.0, 72.5, 75.0, 80.0, 82.5, 85.0, 90.0];
      final s = squatTop[k];
      return {
        squat: [...sets(s, [6, 6, 6]), (s - 10, 8, true)],
        legPress: sets(prog(120, 160, t, 10), [10, 10, 10]),
        rdl: sets(prog(50, 65, t, 5), [10, 10, 10]),
        calfRaise: sets(prog(40, 50, t, 5), [15, 15, 15]),
      };
    case 'shoulders':
      return {
        ohp: sets(prog(30, 40, t, 2.5), [8, 7, 6]),
        lateral: sets(prog(6, 9, t, 1), [15, 15, 12]),
        facePull: sets(prog(15, 20, t, 2.5), [15, 15, 15]),
        hangingLegRaise: sets(null, [progInt(10, 15, t), progInt(10, 14, t)]),
      };
  }
  throw ArgumentError(part);
}

const memos = {
  ('back', 3): '허리가 살짝 뻐근해서 데드리프트는 가볍게',
  ('chest', 6): '벤치 60kg 성공! 다음엔 62.5 도전',
  ('legs', 6): '스쿼트 90kg 3세트 완료. 무릎 컨디션 좋음',
};

String _password(Random r) {
  const chars =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  return 'Shot-${List.generate(20, (_) => chars[r.nextInt(chars.length)]).join()}!9';
}

void main() {
  final env = _readEnv();
  final authUrl = env['NEON_AUTH_URL'] ?? '';
  final dataApiUrl = env['DATA_API_URL'] ?? '';
  final credsPath = Platform.environment['SEED_CREDS'] ?? '';
  final skip = Platform.environment['SEED_DEMO'] != '1'
      ? 'SEED_DEMO=1 일 때만 실행'
      : (authUrl.isEmpty || dataApiUrl.isEmpty || credsPath.isEmpty)
      ? '.env의 NEON_AUTH_URL·DATA_API_URL과 SEED_CREDS가 필요'
      : null;

  test('데모 계정 + 8주 샘플 기록 시드', () async {
    void log(String s) => print('[seed] $s'); // ignore: avoid_print
    final client = http.Client();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = WorkoutDatabase(NativeDatabase.memory());
    const clock = SystemClock();
    final store = MemorySessionStore();
    final auth = NeonAuthRepository(
      authUrl: authUrl,
      httpClient: client,
      sessionStore: store,
    );
    final api = DataApiClient(
      baseUrl: dataApiUrl,
      httpClient: client,
      accessToken: () => auth.accessToken(),
      refreshAccessToken: () => auth.accessToken(forceRefresh: true),
    );
    String? userId;
    final engine = SyncEngine(
      db: db,
      api: DataApiWorkoutSyncApi(api),
      clock: clock,
      currentUserId: () => userId,
      autoRetry: false,
    );
    final repo = DriftWorkoutRepository(
      db: db,
      clock: clock,
      currentUserId: () => userId,
    );
    addTearDown(() async {
      await engine.dispose();
      await db.close();
      client.close();
    });

    // 1. 계정 만들기 → 비밀번호는 파일에만
    final rnd = Random.secure();
    final email = 'demo-shots-${DateTime.now().millisecondsSinceEpoch}@example.com';
    final password = _password(rnd);
    final user = await auth.signUp(email: email, password: password);
    userId = user.id;
    final credsFile = File(credsPath)..createSync(recursive: true);
    credsFile.writeAsStringSync(
      'DEMO_EMAIL=$email\nDEMO_PASSWORD=$password\n',
    );
    log('가입 OK: $email (비밀번호는 SEED_CREDS 파일에 저장)');

    // 2. 일정: 오늘(월요일 가정) 기준 8주 전 월요일부터, 주 3~4회
    final today = DateUtil.dateOnly(DateTime.now());
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = thisMonday.subtract(const Duration(days: 7 * 8));
    // 주별 운동 요일(1=월). 그래프에 보이는 최근 7주는 4,3,4,4,3,4,3회.
    const weekPlans = [
      [1, 3, 5], // 8주 전
      [1, 2, 4, 6],
      [1, 3, 5],
      [1, 2, 4, 6],
      [1, 2, 4, 6],
      [1, 3, 5],
      [1, 2, 4, 6],
      [1, 3, 5], // 지난주
    ];
    const parts = ['chest', 'back', 'legs', 'shoulders'];
    final partCount = {for (final p in parts) p: 0};
    var n = 0;
    Future<void> writeDay(
      DateTime date,
      Map<String, List<SetSpec>> plan, {
      String? memo,
    }) async {
      await repo.addExercises(date, plan.keys.toList());
      final day = (await repo.getDay(date))!;
      for (final entry in day.entries) {
        for (final (w, r, done) in plan[entry.exercise.id]!) {
          final s = await repo.addSet(entry.id);
          await repo.updateSet(s.id, weightKg: w, reps: r);
          if (done) await repo.setCompleted(s.id, completed: true);
        }
      }
      if (memo != null) await repo.updateMemo(date, memo);
    }

    for (var w = 0; w < weekPlans.length; w++) {
      for (final wd in weekPlans[w]) {
        final date = start.add(Duration(days: 7 * w + wd - 1));
        final part = parts[n % 4];
        final k = partCount[part]!;
        partCount[part] = k + 1;
        n++;
        await writeDay(date, session(part, k), memo: memos[(part, k)]);
      }
    }
    log('지난 기록 $n회 작성 (부위별 $partCount)');

    // 3. 오늘: 진행 중인 가슴 운동(일부 세트만 완료)
    await writeDay(today, {
      bench: [
        (62.5, 8, true),
        (62.5, 7, true),
        (62.5, 6, false),
        (57.5, 10, false),
      ],
      inclineDb: [(22, 10, true), (22, 10, false), (22, 9, false)],
      pushup: [(null, 30, false), (null, 25, false)],
    });
    log('오늘 진행 중 운동 작성');

    // 4. 동기화(500행씩 여러 번)
    await engine.syncNow();
    expect(engine.status.phase, SyncPhase.idle, reason: '${engine.status}');
    final pending = await db.watchPendingCount().first;
    expect(pending, 0, reason: '미전송 행');
    log('동기화 OK');

    // 5. 확인: 서버에서 다시 받아 개수 세기
    final pull = await DataApiWorkoutSyncApi(api).pull(since: 0);
    log(
      '서버 행: workouts ${pull.workouts.length}, '
      'workout_exercises ${pull.workoutExercises.length}, '
      'sets ${pull.sets.length} (첫 페이지 기준, has_more=${pull.hasMore})',
    );
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));
}
