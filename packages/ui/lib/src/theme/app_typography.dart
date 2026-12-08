import 'package:flutter/material.dart';

/// 글꼴 규칙.
///
/// 기본은 시스템 글꼴(iOS: Apple SD Gothic Neo, Android: Noto Sans KR)이다.
/// 전용 글꼴을 쓰려면 이 패키지의 `assets/fonts/`에 파일을 넣고
/// pubspec.yaml `flutter.fonts`에 등록한 뒤 [AppTheme.light]에
/// `fontFamily: 'packages/app_ui/<글꼴 이름>'`을 넘긴다.
abstract final class AppTypography {
  static TextTheme textTheme(TextTheme base) => base.copyWith(
    headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      fontSize: 16,
    ),
  );
}
