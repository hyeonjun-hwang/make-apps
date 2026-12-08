import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

void main() {
  testWidgets('현지 자정에 today 갱신, dispose 시 타이머 해제', (tester) async {
    final clock = FixedClock(DateTime(2026, 12, 8, 23, 59, 59));
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(clock)],
    );
    final sub = container.listen(todayProvider, (_, _) {});
    expect(container.read(todayProvider), DateTime(2026, 12, 8));
    clock.value = DateTime(2026, 12, 9);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(todayProvider), DateTime(2026, 12, 9));
    clock.value = DateTime(2027, 1, 1);
    container.invalidate(todayProvider);
    expect(container.read(todayProvider), DateTime(2027, 1, 1));
    sub.close();
    container.dispose();
  });
}
