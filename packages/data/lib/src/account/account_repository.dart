import '../api/data_api_client.dart';

/// 계정(앱 공통) 관련 서버 기능.
abstract interface class AccountRepository {
  /// 서버의 내 모든 데이터와 로그인 계정을 지운다(원자적).
  /// 오프라인이면 NetworkException.
  Future<void> deleteAccount();
}

/// Neon Data API의 `delete_my_account` RPC로 계정을 지운다.
class DataApiAccountRepository implements AccountRepository {
  DataApiAccountRepository(this._client);

  final DataApiClient _client;

  @override
  Future<void> deleteAccount() async {
    await _client.rpc('delete_my_account');
  }
}
