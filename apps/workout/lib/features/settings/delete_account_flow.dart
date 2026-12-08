import 'package:app_data/app_data.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_form.dart';
import '../common/feedback.dart';

/// 계정 삭제 2단계 확인: ① 경고 → ② 이메일을 똑같이 입력해야 삭제 버튼이 켜짐.
/// 삭제에 성공하면 라우터가 로그인 화면으로 보낸다.
Future<void> runDeleteAccountFlow(BuildContext context, String email) async {
  final proceed = await showConfirmDialog(
    context,
    title: '계정을 삭제할까요?',
    message: '모든 운동 기록이 영구 삭제돼요. 되돌릴 수 없어요.',
    confirmLabel: '계속',
    destructive: true,
  );
  if (!proceed || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DeleteAccountDialog(email: email),
  );
}

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key, required this.email});

  final String email;

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _input = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool get _matches =>
      _input.text.trim().toLowerCase() == widget.email.trim().toLowerCase();

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = errorMessage(e);
          _deleting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('이메일을 입력해 주세요'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('확인을 위해 ${widget.email} 을(를) 그대로 입력해 주세요.'),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const Key('delete-email'),
            controller: _input,
            enabled: !_deleting,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: '이메일'),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            FormErrorText(_error!),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          key: const Key('delete-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          onPressed: _matches && !_deleting ? _delete : null,
          child: _deleting
              ? SizedBox.square(
                  dimension: AppSpacing.lg + AppSpacing.xs,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onError,
                  ),
                )
              : const Text('계정 삭제'),
        ),
      ],
    );
  }
}
