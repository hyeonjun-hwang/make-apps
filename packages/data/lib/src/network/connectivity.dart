import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 기기의 네트워크 연결 상태를 알려 주는 플러그인(connectivity_plus).
/// 테스트에서는 이 provider 대신 `isOnlineProvider`를 override 한다.
final connectivityProvider = Provider<Connectivity>((ref) => Connectivity());

/// 연결 종류 목록에 `none`이 아닌 것이 하나라도 있으면 온라인으로 본다.
bool hasConnection(List<ConnectivityResult> results) =>
    results.any((r) => r != ConnectivityResult.none);
