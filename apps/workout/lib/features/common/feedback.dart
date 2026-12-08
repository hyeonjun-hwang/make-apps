import 'package:app_core/app_core.dart';
import 'package:flutter/material.dart';

/// 예외를 사용자에게 보여 줄 한국어 문구로 바꾼다.
String errorMessage(Object error) =>
    error is AppException ? error.message : const UnknownException().message;

/// 화면 아래에 짧은 안내를 띄운다.
void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

/// [action]을 실행하고, 실패하면 스낵바로 [errorMessage]를 보여 준다.
/// 성공하면 `true`.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    return true;
  } catch (e) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(errorMessage(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    return false;
  }
}
