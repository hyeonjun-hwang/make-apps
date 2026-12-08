import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local/workout_database.dart';
import 'sync/sync_api.dart';
import 'sync/sync_engine.dart';

/// 폰 DB. lib/bootstrap.dart가 연 DB로 override 한다(테스트는 메모리 DB).
final workoutDatabaseProvider = Provider<WorkoutDatabase>(
  (ref) => throw UnimplementedError('bootstrap에서 override'),
);

/// 서버 동기화 호출(Neon Data API RPC). 테스트는 가짜로 override 한다.
final workoutSyncApiProvider = Provider<WorkoutSyncApi>(
  (ref) => DataApiWorkoutSyncApi(ref.watch(dataApiClientProvider)),
);

/// 로그인 사용자 id(없으면 null).
String? currentUserIdOf(Ref ref) => ref.read(authControllerProvider).value?.id;

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    db: ref.watch(workoutDatabaseProvider),
    api: ref.watch(workoutSyncApiProvider),
    clock: ref.watch(clockProvider),
    currentUserId: () => currentUserIdOf(ref),
    onAuthExpired: () =>
        ref.read(authControllerProvider.notifier).sessionExpired(),
  );
  ref.onDispose(engine.dispose);
  return engine;
});
