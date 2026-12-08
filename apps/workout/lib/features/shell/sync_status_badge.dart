import 'package:app_data/app_data.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';

/// 동기화 상태를 화면 문구로 바꾼 결과.
enum SyncDisplay { saved, pending, offline, authRequired }

/// [status]와 인터넷 연결 여부로 보여 줄 상태를 고른다.
SyncDisplay syncDisplayOf(SyncStatus status, {required bool online}) {
  if (!online || status.phase == SyncPhase.offline) return SyncDisplay.offline;
  if (status.phase == SyncPhase.authRequired) return SyncDisplay.authRequired;
  if (status.pendingCount > 0) return SyncDisplay.pending;
  return SyncDisplay.saved;
}

/// 동기화 상태 문구. [long]은 설정 화면용 문구.
String syncStatusLabel(
  SyncStatus status, {
  required bool online,
  bool long = false,
}) {
  return switch (syncDisplayOf(status, online: online)) {
    SyncDisplay.offline => '오프라인',
    SyncDisplay.authRequired => '다시 로그인해 주세요',
    SyncDisplay.pending =>
      long
          ? '동기화 대기 ${status.pendingCount}건'
          : '동기화 대기 중 (${status.pendingCount})',
    SyncDisplay.saved => long ? '모두 저장됨' : '저장됨',
  };
}

IconData syncStatusIcon(SyncDisplay display) => switch (display) {
  SyncDisplay.offline => Icons.cloud_off_outlined,
  SyncDisplay.authRequired => Icons.lock_outline,
  SyncDisplay.pending => Icons.cloud_upload_outlined,
  SyncDisplay.saved => Icons.cloud_done_outlined,
};

/// 지금 동기화 상태와 연결 여부. 아직 모르면 저장됨·온라인으로 본다.
({SyncStatus status, bool online}) watchSyncState(WidgetRef ref) {
  final status = ref.watch(syncStatusProvider).value ?? SyncStatus.initial;
  final online = ref.watch(isOnlineProvider).value ?? true;
  return (status: status, online: online);
}

/// 앱 바에 붙이는 작은 동기화 상태 표시: `저장됨` / `동기화 대기 중 (N)` / `오프라인`.
class SyncStatusBadge extends ConsumerWidget {
  const SyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:status, :online) = watchSyncState(ref);
    final display = syncDisplayOf(status, online: online);
    final syncing = status.phase == SyncPhase.syncing && online;
    final foreground = switch (display) {
      SyncDisplay.saved => colors.onSurfaceVariant,
      SyncDisplay.pending => colors.primary,
      SyncDisplay.offline || SyncDisplay.authRequired => colors.error,
    };

    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (syncing)
              SizedBox.square(
                dimension: AppSpacing.md,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: foreground,
                ),
              )
            else
              Icon(
                syncStatusIcon(display),
                size: AppSpacing.lg,
                color: foreground,
              ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              syncStatusLabel(status, online: online),
              style: theme.textTheme.labelSmall?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
