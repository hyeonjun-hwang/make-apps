import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workout/app.dart';
import 'package:workout/domain/domain.dart';
import 'package:workout/features/settings/app_version_provider.dart';
import 'package:workout/features/settings/url_launcher_provider.dart';
import 'package:workout/router.dart';

import 'fake_auth_repository.dart';
import 'fake_exercise_repository.dart';
import 'fake_stats_repository.dart';
import 'fake_sync_service.dart';
import 'fake_workout_repository.dart';

export 'fake_auth_repository.dart';
export 'fake_exercise_repository.dart';
export 'fake_stats_repository.dart';
export 'fake_sync_service.dart';
export 'fake_workout_repository.dart';

/// 테스트의 "오늘": 2026-11-04(수). 이번 주 = 11/2(월) ~ 11/8(일).
final testNow = DateTime(2026, 11, 4, 9, 30);
final testToday = DateTime(2026, 11, 4);
const testUser = AuthUser(id: 'user-1', email: 'me@example.com');
const testPrivacyUrl = 'https://api.example.test/privacy/workout';

/// 화면 테스트에 필요한 가짜 의존성 묶음.
class TestDeps {
  TestDeps({AuthUser? user = testUser, this.online = true, DateTime? now})
    : clock = FixedClock(now ?? testNow),
      auth = FakeAuthRepository(user: user) {
    workouts = FakeWorkoutRepository(
      lookupExercise: exercises.byId,
      today: () => DateUtil.dateOnly(clock.now()),
    );
    stats = FakeStatsRepository(today: () => DateUtil.dateOnly(clock.now()));
  }

  final FixedClock clock;
  final FakeAuthRepository auth;
  final account = FakeAccountRepository();
  final exercises = FakeExerciseRepository();
  late final FakeWorkoutRepository workouts;
  late final FakeStatsRepository stats;
  final sync = FakeSyncService();
  final launchedUrls = <Uri>[];
  bool launchResult = true;
  int cleanupCalls = 0;
  bool online;
  String privacyUrl = testPrivacyUrl;

  List<Override> get overrides => [
    envProvider.overrideWithValue(
      Env(
        environment: AppEnvironment.dev,
        apiBaseUrl: 'https://api.example.test',
        neonAuthUrl: 'https://auth.example.test',
        privacyPolicyUrl: privacyUrl,
      ),
    ),
    clockProvider.overrideWithValue(clock),
    authRepositoryProvider.overrideWithValue(auth),
    accountRepositoryProvider.overrideWithValue(account),
    signOutCleanupProvider.overrideWithValue(() async => cleanupCalls++),
    isOnlineProvider.overrideWith((ref) => Stream.value(online)),
    exerciseRepositoryProvider.overrideWithValue(exercises),
    workoutRepositoryProvider.overrideWithValue(workouts),
    statsRepositoryProvider.overrideWithValue(stats),
    syncServiceProvider.overrideWithValue(sync),
    appVersionProvider.overrideWith((ref) async => '0.1.0 (패치 3)'),
    urlLauncherProvider.overrideWithValue((uri) async {
      launchedUrls.add(uri);
      return launchResult;
    }),
  ];
}

/// 실제 라우터와 함께 앱 전체를 띄우고, 로그인 확인이 끝날 때까지 기다린다.
/// [location]을 주면 그 화면을 (탭 위로) 연다.
Future<TestDeps> pumpApp(
  WidgetTester tester, {
  TestDeps? deps,
  String? location,
}) async {
  final d = deps ?? TestDeps();
  // 넉넉한 세로 화면(아이폰 크기).
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(overrides: d.overrides, child: const WorkoutApp()),
  );
  await tester.pumpAndSettle();
  if (location != null) {
    router(tester).push(location);
    await tester.pumpAndSettle();
  }
  return d;
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkoutApp)));

GoRouter router(WidgetTester tester) =>
    containerOf(tester).read(routerProvider);

/// 지금 맨 위 화면의 주소(경로만). push로 쌓인 화면도 반영된다.
String currentPath(WidgetTester tester) => router(tester).state.uri.path;

/// 입력이 멈춘 뒤 저장(0.5초)까지 기다린다.
Future<void> pumpSaveDelay(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}
