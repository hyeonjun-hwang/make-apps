import 'package:flutter/material.dart';

/// 공통 색. 앱마다 다른 건 브랜드색(seed) 하나뿐이고,
/// 나머지 색은 Material 3가 seed에서 자동으로 만든다.
abstract final class AppColors {
  /// 앱이 브랜드색을 정하지 않았을 때 쓰는 기본 seed.
  static const defaultSeed = Color(0xFF2F6F5E);

  /// 화면 바탕(카드 뒤) 색. 카드가 떠 보이도록 아주 옅은 회색.
  static const background = Color(0xFFF5F6F4);

  /// 성공·완료 표시.
  static const success = Color(0xFF2E7D4F);

  /// 경고·감소 표시.
  static const warning = Color(0xFFC77700);
}
