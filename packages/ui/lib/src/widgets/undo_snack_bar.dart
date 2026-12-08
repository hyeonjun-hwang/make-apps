import 'package:flutter/material.dart';

/// "실행 취소" 버튼이 달린 스낵바. 이전 스낵바는 바로 닫는다.
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
  Duration duration = const Duration(seconds: 5),
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        behavior: SnackBarBehavior.floating,
        // 액션이 있으면 기본으로 자동 닫힘이 꺼지므로 시간이 지나면 닫히게 한다.
        persist: false,
        action: SnackBarAction(label: '실행 취소', onPressed: onUndo),
      ),
    );
}
