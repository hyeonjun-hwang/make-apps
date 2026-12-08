import 'package:app_data/app_data.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../common/feedback.dart';
import '../common/routes.dart';
import 'auth_form.dart';
import 'auth_validators.dart';

/// S2 회원가입. 성공하면 바로 로그인 상태가 되어 라우터가 홈으로 보낸다.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_email, _password, _confirm]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_loading &&
      AuthValidators.canSignUp(
        email: _email.text,
        password: _password.text,
        confirm: _confirm.text,
      );

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signUp(email: _email.text.trim(), password: _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFormScaffold(
      title: '회원가입',
      subtitle: '이메일과 비밀번호만 있으면 돼요',
      children: [
        TextField(
          key: const Key('signup-email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: '이메일',
            prefixIcon: const Icon(Icons.mail_outline),
            errorText: AuthValidators.emailError(_email.text),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        PasswordField(
          key: const Key('signup-password'),
          controller: _password,
          label: '비밀번호 (8자 이상)',
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          errorText: AuthValidators.passwordError(_password.text),
        ),
        const SizedBox(height: AppSpacing.md),
        PasswordField(
          key: const Key('signup-confirm'),
          controller: _confirm,
          label: '비밀번호 확인',
          autofillHints: const [AutofillHints.newPassword],
          errorText: AuthValidators.confirmError(_password.text, _confirm.text),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.lg),
          FormErrorText(_error!),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: '가입하기',
          isLoading: _loading,
          onPressed: _canSubmit ? _submit : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: '이미 계정이 있어요',
          variant: AppButtonVariant.text,
          onPressed: _loading ? null : _toLogin,
        ),
      ],
    );
  }
}
