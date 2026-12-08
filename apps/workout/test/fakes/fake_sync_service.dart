import 'dart:async';

import 'package:workout/domain/domain.dart';

class FakeSyncService implements SyncService {
  FakeSyncService([this._status = SyncStatus.initial]);

  SyncStatus _status;
  final _controller = StreamController<SyncStatus>.broadcast();
  int syncNowCalls = 0;

  SyncStatus get status => _status;
  set status(SyncStatus value) {
    _status = value;
    _controller.add(value);
  }

  @override
  Stream<SyncStatus> watchStatus() async* {
    yield _status;
    yield* _controller.stream;
  }

  @override
  Future<void> syncNow() async => syncNowCalls++;
}
