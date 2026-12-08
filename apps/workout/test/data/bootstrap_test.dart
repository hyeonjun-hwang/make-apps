import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/bootstrap.dart';
import 'package:workout/data/data_providers.dart';
import 'package:workout/domain/domain.dart';

import 'fake_sync_server.dart';
import 'test_helpers.dart';

class _FakeAuth implements AuthRepository {
  @override
  Future<AuthUser?> currentUser() async =>
      const AuthUser(id: 'user-1', email: 'me@example.com');
  @override
  Future<String?> accessToken({bool forceRefresh = false}) async => 'jwt';
  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();
  @override
  Future<AuthUser> signUp({required String email, required String password}) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

void main() {
  test('createAppOverrides가 도메인 provider를 drift 구현과 동기화 엔진에 연결한다', () async {
    final db = memoryDatabase();
    final server = FakeSyncServer();
    final container = ProviderContainer(
      overrides: [
        ...await createAppOverrides(database: db),
        authRepositoryProvider.overrideWithValue(_FakeAuth()),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 11, 2, 9))),
        workoutSyncApiProvider.overrideWithValue(FakeSyncApi(server, 'user-1')),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    expect(await container.read(authControllerProvider.future), isNotNull);
    expect(container.read(todayProvider), DateTime(2026, 11, 2));

    final today = container.read(todayProvider);
    await container.read(workoutRepositoryProvider).addExercises(today, [
      benchId,
    ]);
    final day = await container.read(workoutRepositoryProvider).getDay(today);
    expect(day?.id, workoutIdFor('user-1', today));
    expect(
      (await container
              .read(exerciseRepositoryProvider)
              .watchPickerExercises()
              .first)
          .first
          .id,
      benchId,
    );

    await container.read(syncServiceProvider).syncNow();
    expect(server.rowsOf('workouts', 'user-1'), hasLength(1));
    expect(
      (await container
              .read(statsRepositoryProvider)
              .watchWeekStats(today)
              .first)
          .weekStart,
      today,
    );

    await container.read(authControllerProvider.notifier).signOut();
    expect(
      await container.read(workoutRepositoryProvider).getDay(today),
      isNull,
    );
    expect(container.read(authControllerProvider).value, isNull);
  });
}
