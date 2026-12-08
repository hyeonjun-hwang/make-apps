import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'feedback.dart';

/// [AsyncValue]를 로딩 / 오류 / 내용으로 나눠 그린다.
/// 이미 값이 있으면 다시 불러오는 중에도 이전 값을 그대로 보여 준다.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T value) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: data,
      loading: () => const LoadingView(),
      error: (error, _) =>
          ErrorView(message: errorMessage(error), onRetry: onRetry),
    );
  }
}
