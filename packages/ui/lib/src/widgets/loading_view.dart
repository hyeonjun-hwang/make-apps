import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// 불러오는 중 표시. 화면 가운데 작은 원형 진행 표시.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: CircularProgressIndicator(),
      ),
    );
  }
}
