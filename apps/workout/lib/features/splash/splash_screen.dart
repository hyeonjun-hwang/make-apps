import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';

/// S0 시작 화면. 저장된 로그인 확인이 끝나면 라우터가 알아서 다음 화면으로 보낸다.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(),
            const SizedBox(height: AppSpacing.lg),
            Text('헬스크크', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xxl),
            const SizedBox.square(
              dimension: AppSpacing.xl,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// 앱 로고: 런처 아이콘(시안 A, `assets/app_logo.png`)을 둥근 사각형으로 자른 것.
/// 원본은 store-assets/icon/final/app-store-1024.png (320px로 줄여 넣음).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key});

  static const double size = AppSize.buttonHeight + AppSpacing.xl;
  static const String asset = 'assets/app_logo.png';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '헬스크크 로고',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
