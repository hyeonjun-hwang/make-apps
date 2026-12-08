import 'dart:async';

/// 구독하면 지금 값을 한 번 보내고, [changes]가 올 때마다 다시 계산해 보낸다.
Stream<T> watchComputed<T>(Stream<void> changes, T Function() compute) {
  late StreamController<T> controller;
  StreamSubscription<void>? sub;
  controller = StreamController<T>(
    onListen: () {
      controller.add(compute());
      sub = changes.listen((_) => controller.add(compute()));
    },
    onCancel: () => sub?.cancel(),
  );
  return controller.stream;
}
