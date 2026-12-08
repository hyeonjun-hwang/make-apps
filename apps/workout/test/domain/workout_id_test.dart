import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

void main() {
  test('workoutIdFor는 같은 사용자·날짜면 항상 같은 UUID v5', () {
    final a = workoutIdFor('user-1', DateTime(2026, 11, 2));
    final b = workoutIdFor('user-1', DateTime(2026, 11, 2, 23, 59));
    expect(a, b);
    expect(
      a,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  test('사용자나 날짜가 다르면 다른 id', () {
    final base = workoutIdFor('user-1', DateTime(2026, 11, 2));
    expect(workoutIdFor('user-2', DateTime(2026, 11, 2)), isNot(base));
    expect(workoutIdFor('user-1', DateTime(2026, 11, 3)), isNot(base));
  });

  test('네임스페이스는 고정값', () {
    expect(workoutIdNamespace, 'a3c1e6f0-7d2b-4e59-8b1a-0c9d4e2f6a71');
  });
}
