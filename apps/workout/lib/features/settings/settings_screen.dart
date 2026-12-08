import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/feedback.dart';
import '../common/routes.dart';
import '../shell/sync_status_badge.dart';
import 'app_version_provider.dart';
import 'delete_account_flow.dart';
import 'url_launcher_provider.dart';

/// S10 설정.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref,
    int pending,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: '로그아웃할까요?',
      message: pending > 0
          ? '아직 서버에 저장 안 된 기록이 $pending건 있어요. 로그아웃하면 사라져요'
          : null,
      confirmLabel: '로그아웃',
      destructive: pending > 0,
    );
    if (!ok || !context.mounted) return;
    await runGuarded(
      context,
      () => ref.read(authControllerProvider.notifier).signOut(),
    );
  }

  Future<void> _openPrivacy(
    BuildContext context,
    WidgetRef ref,
    String url,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await ref.read(urlLauncherProvider)(Uri.parse(url));
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('링크를 열 수 없어요'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final email = ref.watch(authControllerProvider).value?.email ?? '';
    final (:status, :online) = watchSyncState(ref);
    final display = syncDisplayOf(status, online: online);
    final syncing = status.phase == SyncPhase.syncing && online;
    final privacyUrl = ref.watch(envProvider).privacyPolicyUrl;
    final version = ref.watch(appVersionProvider).value ?? '';

    return Scaffold(
      appBar: AppBar(centerTitle: false, title: const Text('설정')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          0,
          AppSpacing.screenPadding,
          AppSpacing.xxl,
        ),
        children: [
          const SectionHeader(title: '계정'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('로그인한 이메일'),
                subtitle: Text(email),
              ),
            ],
          ),
          const SectionHeader(title: '동기화'),
          _Group(
            children: [
              ListTile(
                leading: Icon(
                  syncStatusIcon(display),
                  color: display == SyncDisplay.saved
                      ? colors.primary
                      : display == SyncDisplay.pending
                      ? colors.onSurfaceVariant
                      : colors.error,
                ),
                title: Text(
                  syncStatusLabel(status, online: online, long: true),
                  key: const Key('settings-sync-label'),
                ),
                subtitle: Text(
                  status.lastSyncedAt == null
                      ? '아직 동기화하지 않았어요'
                      : '마지막 동기화 ${Formatters.dateTime(status.lastSyncedAt!)}',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: AppButton(
                  label: '지금 동기화',
                  icon: Icons.sync,
                  variant: AppButtonVariant.secondary,
                  isLoading: syncing,
                  onPressed: () => ref.read(syncServiceProvider).syncNow(),
                ),
              ),
            ],
          ),
          const SectionHeader(title: '운동'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.list_alt_outlined),
                title: const Text('내 종목 관리'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.myExercises),
              ),
            ],
          ),
          const SectionHeader(title: '정보'),
          _Group(
            children: [
              if (privacyUrl.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('개인정보처리방침'),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => _openPrivacy(context, ref, privacyUrl),
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('앱 버전'),
                subtitle: Text(version, key: const Key('settings-version')),
              ),
            ],
          ),
          const SectionHeader(title: '계정 관리'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('로그아웃'),
                onTap: () => _signOut(context, ref, status.pendingCount),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.person_remove_outlined,
                  color: colors.error,
                ),
                title: Text('계정 삭제', style: TextStyle(color: colors.error)),
                onTap: () {
                  if (!online) {
                    showMessage(context, const NetworkException().message);
                    return;
                  }
                  runDeleteAccountFlow(context, email);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 흰 카드로 묶은 설정 항목 무리.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}
