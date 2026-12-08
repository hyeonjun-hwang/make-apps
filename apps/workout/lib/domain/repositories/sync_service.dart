import '../models/sync_status.dart';

abstract interface class SyncService {
  Stream<SyncStatus> watchStatus();

  /// push → pull(has_more가 false가 될 때까지). 절대 throw하지 않는다(결과는
  /// 상태로). 이미 실행 중이면 끝난 뒤 한 번 더.
  Future<void> syncNow();
}
