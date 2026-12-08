/// 현재 시각을 알려 주는 시계. 테스트에서 시각을 고정할 수 있게 직접
/// `DateTime.now()`를 부르지 않고 이 타입을 주입받아 쓴다.
abstract interface class Clock {
  DateTime now();
}

/// 실제 기기 시계. 앱에서 사용.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// 원하는 시각에 멈춰 있는 시계. 테스트용 — [value]를 바꿔 시간을 흘려보낸다.
class FixedClock implements Clock {
  FixedClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;
}
