/// 실제 Neon(Auth + Data API)에 붙는 끝-끝 확인. 에뮬레이터 없이 순수 Dart로 돈다.
///
/// 실행(apps/workout에서): `REAL_NEON=1 flutter test test/integration/real_neon_test.dart`
/// 평소 `melos test`에서는 건너뛴다(오프라인 유지). `.env`의 NEON_AUTH_URL·DATA_API_URL을
/// 읽지만 값·토큰·쿠키는 절대 출력하지 않는다. 마지막에 계정 삭제로 테스트 사용자·행을 지운다.
@Tags(['real-neon'])
library;

import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workout/data/repositories/drift_exercise_repository.dart';
import 'package:workout/data/repositories/drift_stats_repository.dart';
import 'package:workout/data/repositories/drift_workout_repository.dart';
import 'package:workout/data/local/workout_database.dart';
import 'package:workout/data/sync/sync_api.dart';
import 'package:workout/data/sync/sync_engine.dart';
import 'package:workout/domain/domain.dart';

import '../data/test_helpers.dart';

final _enabled = Platform.environment['REAL_NEON'] == '1';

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

/// 폰 한 대: 실제 인증·Data API + 메모리 폰 DB + 동기화 엔진.
class RealDevice {
  RealDevice(
    this.name, {
    required String authUrl,
    required String dataApiUrl,
    required http.Client client,
  }) : db = memoryDatabase() {
    auth = NeonAuthRepository(
      authUrl: authUrl,
      httpClient: client,
      sessionStore: store,
    );
    api = DataApiClient(
      baseUrl: dataApiUrl,
      httpClient: client,
      accessToken: () => auth.accessToken(),
      refreshAccessToken: () => auth.accessToken(forceRefresh: true),
    );
    account = DataApiAccountRepository(api);
    engine = SyncEngine(
      db: db,
      api: DataApiWorkoutSyncApi(api),
      clock: clock,
      currentUserId: () => userId,
      onAuthExpired: () async => authExpired++,
      autoRetry: false,
    );
    workouts = DriftWorkoutRepository(
      db: db,
      clock: clock,
      currentUserId: () => userId,
    );
    exercises = DriftExerciseRepository(db: db, clock: clock);
    stats = DriftStatsRepository(db: db, clock: clock);
  }

  final String name;
  final WorkoutDatabase db;
  final clock = const SystemClock();
  final store = MemorySessionStore();
  late final NeonAuthRepository auth;
  late final DataApiClient api;
  late final DataApiAccountRepository account;
  late final SyncEngine engine;
  late final DriftWorkoutRepository workouts;
  late final DriftExerciseRepository exercises;
  late final DriftStatsRepository stats;
  String? userId;
  int authExpired = 0;

  /// 동기화 후 idle이어야 하고 남은 dirty가 없어야 한다.
  Future<void> sync() async {
    await engine.syncNow();
    final status = engine.status;
    expect(status.phase, SyncPhase.idle, reason: '$name 동기화 상태: $status');
    expect(authExpired, 0, reason: '$name 세션 만료가 나면 안 됨');
    final pending = await db.watchPendingCount().first;
    expect(pending, 0, reason: '$name 미전송 행');
  }

  Future<void> close() async {
    await engine.dispose();
    await db.close();
  }
}

void main() {
  final env = _readEnv();
  final authUrl = env['NEON_AUTH_URL'] ?? '';
  final dataApiUrl = env['DATA_API_URL'] ?? '';
  final skip = !_enabled
      ? 'REAL_NEON=1 일 때만 실행'
      : (authUrl.isEmpty || dataApiUrl.isEmpty)
      ? 'apps/workout/.env에 NEON_AUTH_URL·DATA_API_URL이 필요'
      : null;

  test(
    '실제 Neon: 가입 → 기록·동기화 → 두 번째 기기 → LWW → 로그아웃/로그인 → 계정 삭제',
    () async {
      final client = http.Client();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final email = 'factory-e2e-$stamp@example.com';
      final password = 'E2e-pass-$stamp!';
      final a = RealDevice(
        'A',
        authUrl: authUrl,
        dataApiUrl: dataApiUrl,
        client: client,
      );
      final b = RealDevice(
        'B',
        authUrl: authUrl,
        dataApiUrl: dataApiUrl,
        client: client,
      );
      var deleted = false;
      addTearDown(() async {
        // 중간에 실패해도 테스트 사용자를 남기지 않는다.
        if (!deleted) {
          for (final d in [a, b]) {
            try {
              if (await d.store.read() == null) {
                await d.auth.signIn(email: email, password: password);
              }
              await d.account.deleteAccount();
              // ignore: avoid_print
              print('[e2e] 정리: 테스트 계정 삭제됨');
              break;
            } catch (e) {
              // ignore: avoid_print
              print('[e2e] 정리 실패(${d.name}): ${e.runtimeType}');
            }
          }
        }
        await a.close();
        await b.close();
        client.close();
      });
      void step(String s) => print('[e2e] $s'); // ignore: avoid_print

      final today = DateUtil.dateOnly(DateTime.now());

      // 1. 가입
      final user = await a.auth.signUp(email: email, password: password);
      a.userId = user.id;
      expect(user.email, email);
      expect(user.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(await a.auth.accessToken(), isNotNull);
      step('1 가입 OK (sub는 UUID)');

      // 2. 기록(2종목 + 내 종목, repsOnly 포함, 완료) → 동기화
      final custom = await a.exercises.createCustom(
        name: 'E2E 케이블 $stamp'.substring(0, 20),
        bodyPart: BodyPart.back,
        recordType: RecordType.weightReps,
      );
      await a.workouts.addExercises(today, [benchId, pullupId, custom.id]);
      var day = (await a.workouts.getDay(today))!;
      Future<String> addDone(String weId, double? kg, int reps) async {
        final s = await a.workouts.addSet(weId);
        await a.workouts.updateSet(s.id, weightKg: kg, reps: reps);
        await a.workouts.setCompleted(s.id, completed: true);
        return s.id;
      }

      final benchSet1 = await addDone(day.entries[0].id, 40, 10);
      final benchSet2 = await addDone(day.entries[0].id, 42.5, 8);
      await addDone(day.entries[1].id, null, 12); // 풀업(횟수만)
      await addDone(day.entries[2].id, 20, 15);
      final unfinished = await a.workouts.addSet(day.entries[1].id); // 미완료 세트
      await a.workouts.updateMemo(today, 'E2E 메모');
      await a.sync();
      final aSummary = await a.workouts.watchSummary(today).first;
      expect(aSummary!.completedSetCount, 4);
      expect(aSummary.totalVolumeKg, 40 * 10 + 42.5 * 8 + 20 * 15);
      step('2 기록·동기화 OK (완료 4세트, ${aSummary.totalVolumeKg}kg)');

      // 3. 두 번째 기기(새 폰 DB)에서 같은 사용자로 로그인 → 동기화 → 같은 기록
      final userB = await b.auth.signIn(email: email, password: password);
      b.userId = userB.id;
      expect(userB.id, user.id);
      await b.sync();
      final dayB = (await b.workouts.getDay(today))!;
      day = (await a.workouts.getDay(today))!;
      expect(dayB.id, workoutIdFor(user.id, today));
      expect(dayB.id, day.id);
      expect(dayB.memo, 'E2E 메모');
      expect(dayB.entries.map((e) => e.exercise.id), [
        benchId,
        pullupId,
        custom.id,
      ]);
      expect(dayB.entries[2].exercise.isCustom, isTrue);
      expect(
        dayB.entries
            .expand((e) => e.sets)
            .map((s) => (s.id, s.weightKg, s.reps, s.isCompleted))
            .toList(),
        day.entries
            .expand((e) => e.sets)
            .map((s) => (s.id, s.weightKg, s.reps, s.isCompleted))
            .toList(),
      );
      expect(dayB.entries[1].sets.map((s) => s.weightKg), everyElement(isNull));
      expect(
        dayB.entries[1].sets.any(
          (s) => s.id == unfinished.id && !s.isCompleted,
        ),
        isTrue,
      );
      final statsA = await a.stats.watchWeekStats(today).first;
      final statsB = await b.stats.watchWeekStats(today).first;
      expect(
        (statsB.workoutDays, statsB.totalVolumeKg),
        (statsA.workoutDays, statsA.totalVolumeKg),
      );
      final listB = await b.stats.watchExerciseStatsList().first;
      expect(listB.map((i) => i.exercise.id).toSet(), {
        benchId,
        pullupId,
        custom.id,
      });
      expect(
        listB.firstWhere((i) => i.exercise.id == benchId).bestWeightKg,
        42.5,
      );
      expect(listB.firstWhere((i) => i.exercise.id == pullupId).bestReps, 12);
      expect(
        (await b.db.select(b.db.exercises).get()).length,
        55,
      ); // 기본 54 + 내 종목 1
      step('3 두 번째 기기 OK (같은 workout id·세트·통계)');

      // 4. LWW: B가 고친 값이 A에 / 둘 다 고치면 나중 값
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await b.workouts.updateSet(benchSet1, weightKg: 45, reps: 10);
      await b.sync();
      await a.sync();
      var aSet = (await a.workouts.getDay(today))!.entries[0].sets
          .firstWhere((s) => s.id == benchSet1);
      expect(aSet.weightKg, 45);

      await a.workouts.updateSet(benchSet2, weightKg: 50, reps: 8); // 먼저
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await b.workouts.updateSet(benchSet2, weightKg: 55, reps: 6); // 나중 → 이김
      await a.sync();
      await b.sync();
      await a.sync();
      for (final d in [a, b]) {
        final s = (await d.workouts.getDay(today))!.entries[0].sets
            .firstWhere((s) => s.id == benchSet2);
        expect((s.weightKg, s.reps), (55.0, 6), reason: d.name);
      }
      step('4 LWW OK (B 수정 전파, 동시 수정은 나중 값 55kg×6)');

      // 5. 로그아웃 → 다시 로그인(기록은 서버에서 다시 받음)
      await a.engine.resetForSignOut();
      await a.auth.signOut();
      a.userId = null;
      expect(await a.store.read(), isNull);
      expect(await a.auth.currentUser(), isNull);
      expect(await a.workouts.getDay(today), isNull);
      final again = await a.auth.signIn(email: email, password: password);
      a.userId = again.id;
      expect((await a.auth.currentUser())?.id, user.id);
      await a.sync();
      final restored = (await a.workouts.getDay(today))!;
      expect(restored.entries, hasLength(3));
      expect(
        restored.entries[0].sets.firstWhere((s) => s.id == benchSet2).weightKg,
        55,
      );
      step('5 로그아웃·재로그인 OK (기록 복원)');

      // 6. 계정 삭제 → 서버 행 없음 → 같은 계정으로 로그인 실패(한국어 문구)
      await a.account.deleteAccount();
      deleted = true;
      // B의 JWT는 아직 유효(최대 15분) → pull로 내 행이 하나도 없는지 확인
      final pull = await DataApiWorkoutSyncApi(b.api).pull(since: 0);
      expect(pull.workouts, isEmpty);
      expect(pull.workoutExercises, isEmpty);
      expect(pull.sets, isEmpty);
      expect(pull.exercises.where((r) => r['user_id'] != null), isEmpty);
      expect(pull.exercises.length, greaterThanOrEqualTo(54)); // 기본 종목은 남음
      await a.engine.resetForSignOut();
      await a.auth.signOut();
      await expectLater(
        a.auth.signIn(email: email, password: password),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            '이메일 또는 비밀번호가 맞지 않아요',
          ),
        ),
      );
      step('6 계정 삭제 OK (서버 행 0, 재로그인 실패: 이메일 또는 비밀번호가 맞지 않아요)');
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
