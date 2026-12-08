import 'package:flutter/material.dart';

enum AppButtonVariant { primary, secondary, text }

/// 공통 버튼. 화면 너비를 꽉 채우고, [isLoading]이면 눌리지 않고 로딩 표시를 한다.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
  });

  final String label;

  /// `null`이면 비활성화.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final onTap = isLoading ? null : onPressed;
    final child = isLoading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);

    return switch (variant) {
      AppButtonVariant.primary =>
        icon == null
            ? FilledButton(onPressed: onTap, child: child)
            : FilledButton.icon(
                onPressed: onTap,
                icon: Icon(icon),
                label: child,
              ),
      AppButtonVariant.secondary =>
        icon == null
            ? OutlinedButton(onPressed: onTap, child: child)
            : OutlinedButton.icon(
                onPressed: onTap,
                icon: Icon(icon),
                label: child,
              ),
      AppButtonVariant.text =>
        icon == null
            ? TextButton(onPressed: onTap, child: child)
            : TextButton.icon(onPressed: onTap, icon: Icon(icon), label: child),
    };
  }
}
