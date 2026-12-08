/// 간격·모서리·크기 규칙. 화면에서 숫자를 직접 쓰지 말고 이 값을 쓴다.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// 화면 좌우 여백.
  static const double screenPadding = lg;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 20;
}

abstract final class AppSize {
  /// 버튼 최소 높이. 운동 중에도 누르기 쉽게 넉넉히 잡는다(최소 터치 영역 44pt 이상).
  static const double buttonHeight = 52;
}
