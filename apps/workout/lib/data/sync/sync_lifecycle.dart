import 'dart:async';

import 'package:app_data/app_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../data_providers.dart';

/// 앱 전체를 감싸서 동기화 시점을 정하는 위젯.
///
/// - 로그인 사용자가 정해지면(앱 시작·로그인): 폰 DB 주인 확인 후 동기화
/// - 앱이 다시 앞으로 나오면: `todayProvider` 갱신 + 동기화
/// - 오프라인 → 온라인: 동기화
class SyncLifecycle extends ConsumerStatefulWidget {
  const SyncLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SyncLifecycle> createState() => _SyncLifecycleState();
}

class _SyncLifecycleState extends ConsumerState<SyncLifecycle>
    with WidgetsBindingObserver {
  String? _userId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual<AsyncValue<AuthUser?>>(authControllerProvider, (
      previous,
      next,
    ) {
      if (next.isLoading) return;
      final userId = next.value?.id;
      if (userId == _userId) return;
      _userId = userId;
      if (userId != null) {
        unawaited(ref.read(syncEngineProvider).onSignedIn(userId));
      }
    }, fireImmediately: true);
    ref.listenManual<AsyncValue<bool>>(isOnlineProvider, (previous, next) {
      final wasOnline = previous?.value;
      if (next.value == true && wasOnline == false) _syncIfSignedIn();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(todayProvider);
      _syncIfSignedIn();
    }
  }

  void _syncIfSignedIn() {
    if (_userId != null) unawaited(ref.read(syncEngineProvider).syncNow());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
