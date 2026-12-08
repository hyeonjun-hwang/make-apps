import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';

/// 이 앱의 브랜드색. 앱마다 다른 건 이 값 하나뿐이다.
const workoutBrandColor = Color(0xFFE8590C);

class WorkoutApp extends ConsumerWidget {
  const WorkoutApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: '헬스크크',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedColor: workoutBrandColor),
      // 날짜 선택·복사/붙여넣기 등 Material 기본 문구를 한국어로.
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
