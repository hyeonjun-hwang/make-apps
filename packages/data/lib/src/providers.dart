import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'account/account_repository.dart';
import 'api/api_client.dart';
import 'api/data_api_client.dart';
import 'auth/auth_controller.dart';
import 'auth/auth_repository.dart';
import 'auth/neon_auth_repository.dart';
import 'auth/session_store.dart';
import 'models/auth_user.dart';
import 'models/health_status.dart';
import 'network/connectivity.dart';

/// 환경변수. 기본은 `--dart-define-from-file=.env` 값이고, 테스트에서는 override 한다.
final envProvider = Provider<Env>((ref) => Env.fromEnvironment());

/// 현재 시각. 테스트에서는 `FixedClock`으로 override 한다.
final clockProvider = Provider<Clock>((ref) => const SystemClock());

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => NeonAuthRepository(
    authUrl: ref.watch(envProvider).neonAuthUrl,
    httpClient: ref.watch(httpClientProvider),
    sessionStore: ref.watch(sessionStoreProvider),
  ),
);

/// Neon Data API(PostgREST 호환) RPC 클라이언트. 앱의 서버 호출은 모두 이것을 쓴다.
final dataApiClientProvider = Provider<DataApiClient>(
  (ref) => DataApiClient(
    baseUrl: ref.watch(envProvider).dataApiUrl,
    httpClient: ref.watch(httpClientProvider),
    accessToken: () => ref.read(authRepositoryProvider).accessToken(),
    refreshAccessToken: () =>
        ref.read(authRepositoryProvider).accessToken(forceRefresh: true),
  ),
);

/// 공용 백엔드(apps/backend) 클라이언트. **보류 중이라 사용하지 않는다(새 사용처 금지).**
final apiClientProvider = Provider<ApiClient>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  return ApiClient(
    baseUrl: ref.watch(envProvider).apiBaseUrl,
    httpClient: ref.watch(httpClientProvider),
    accessToken: auth.accessToken,
    refreshAccessToken: () => auth.accessToken(forceRefresh: true),
  );
});

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => DataApiAccountRepository(ref.watch(dataApiClientProvider)),
);

/// 로그아웃·계정 삭제 때 앱이 폰 데이터를 지우는 훅. 앱이 override한다.
/// 기본은 아무것도 안 함.
final signOutCleanupProvider = Provider<Future<void> Function()>(
  (ref) => () async {},
);

/// 로그인 상태. 사용자 동작(로그인 등)용이라 실패해도 자동 재시도하지 않는다.
final authControllerProvider = AsyncNotifierProvider<AuthController, AuthUser?>(
  AuthController.new,
  retry: (_, _) => null,
);

/// 네트워크 연결 여부(connectivity_plus: none이 아니면 true).
/// 첫 값은 checkConnectivity() 결과. 플러그인을 못 쓰는 환경이면 온라인으로 본다.
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = ref.watch(connectivityProvider);
  try {
    yield hasConnection(await connectivity.checkConnectivity());
  } catch (_) {
    yield true;
    return;
  }
  yield* connectivity.onConnectivityChanged.map(hasConnection).distinct();
});

/// 공용 백엔드 연결 상태. **보류 중이라 사용하지 않는다.**
final healthProvider = FutureProvider<HealthStatus>(
  (ref) => ref.watch(apiClientProvider).health(),
);
