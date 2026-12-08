import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';

import 'sync_models.dart';

/// 서버 동기화 호출(§3.2 push, §3.3 pull 형식). 동기화 엔진은 이 인터페이스에만
/// 의존하고, 테스트는 메모리 LWW 서버로 바꿔 끼운다.
///
/// 실패는 [AppException]으로 던진다: 오프라인 → NetworkException,
/// 로그인 만료(갱신 후에도 실패) → UnauthorizedException, 그 외 → ServerException 등.
abstract interface class WorkoutSyncApi {
  Future<PushResult> push(PushPayload payload);
  Future<PullResult> pull({required int since, int limit = 500});
}

/// Neon Data API RPC(`workout_sync_push`, `workout_sync_pull`)로 동기화한다.
/// (ARCHITECTURE §9.4: 본문 키 `rows` / `since`·`lim`, 응답은 §3.2·§3.3 그대로)
class DataApiWorkoutSyncApi implements WorkoutSyncApi {
  DataApiWorkoutSyncApi(this._client);

  final DataApiClient _client;

  @override
  Future<PushResult> push(PushPayload payload) async {
    final json = await _client.rpc(
      'workout_sync_push',
      params: {'rows': payload.toJson()},
    );
    return PushResult.fromJson(_object(json));
  }

  @override
  Future<PullResult> pull({required int since, int limit = 500}) async {
    final json = await _client.rpc(
      'workout_sync_pull',
      params: {'since': since, 'lim': limit},
    );
    return PullResult.fromJson(_object(json));
  }

  static Map<String, Object?> _object(Object? json) {
    if (json is Map) return json.cast<String, Object?>();
    throw ServerException(cause: '동기화 응답 형식이 올바르지 않아요: $json');
  }
}
