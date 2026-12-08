import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// 앱 버전 문구. `0.1.0` / Shorebird 패치가 있으면 `0.1.0 (패치 3)`.
String formatAppVersion(String version, int? patchNumber) =>
    patchNumber == null ? version : '$version (패치 $patchNumber)';

final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  int? patch;
  try {
    final updater = ShorebirdUpdater();
    if (updater.isAvailable) {
      patch = (await updater.readCurrentPatch())?.number;
    }
  } catch (_) {
    // Shorebird로 빌드하지 않았으면(개발 중) 패치 번호 없음.
  }
  return formatAppVersion(info.version, patch);
});
