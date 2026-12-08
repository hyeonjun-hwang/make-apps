import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('DateUtil 추가 함수', () {
    test('addDays는 날짜만 더하고 달·해를 넘긴다', () {
      expect(
        DateUtil.addDays(DateTime(2026, 11, 30, 15), 1),
        DateTime(2026, 12),
      );
      expect(
        DateUtil.addDays(DateTime(2026, 1, 1), -1),
        DateTime(2025, 12, 31),
      );
      expect(DateUtil.addDays(DateTime(2026, 3, 1), 0), DateTime(2026, 3));
    });

    test('startOfMonth / daysInMonth', () {
      expect(
        DateUtil.startOfMonth(DateTime(2026, 11, 17, 9)),
        DateTime(2026, 11),
      );
      expect(DateUtil.daysInMonth(DateTime(2026, 2, 10)), 28);
      expect(DateUtil.daysInMonth(DateTime(2028, 2, 10)), 29);
      expect(DateUtil.daysInMonth(DateTime(2026, 12, 31)), 31);
      expect(DateUtil.daysInMonth(DateTime(2026, 11)), 30);
    });

    test('isAfterDay는 시각을 무시하고 날짜만 비교한다', () {
      expect(
        DateUtil.isAfterDay(
          DateTime(2026, 11, 3),
          DateTime(2026, 11, 2, 23, 59),
        ),
        isTrue,
      );
      expect(
        DateUtil.isAfterDay(
          DateTime(2026, 11, 2, 23, 59),
          DateTime(2026, 11, 2),
        ),
        isFalse,
      );
      expect(
        DateUtil.isAfterDay(DateTime(2026, 11, 1), DateTime(2026, 11, 2)),
        isFalse,
      );
    });
  });

  group('Formatters 추가 함수', () {
    test('yearMonth / shortDate / dateTime', () {
      expect(Formatters.yearMonth(DateTime(2026, 11, 2)), '2026년 11월');
      expect(Formatters.shortDate(DateTime(2026, 10, 30)), '10/30');
      expect(Formatters.dateTime(DateTime(2026, 11, 2, 14, 5)), '11월 2일 14:05');
      expect(Formatters.dateTime(DateTime(2026, 1, 9, 7, 0)), '1월 9일 07:00');
    });

    test('reps', () {
      expect(Formatters.reps(20), '20회');
      expect(Formatters.reps(1000), '1,000회');
    });

    test('signedKg는 부호를 붙인다', () {
      expect(Formatters.signedKg(1200), '+1,200kg');
      expect(Formatters.signedKg(-300), '-300kg');
      expect(Formatters.signedKg(0), '0kg');
      expect(Formatters.signedKg(2.5), '+2.5kg');
    });

    test('setSummary', () {
      expect(Formatters.setSummary(40, 20), '40kg×20');
      expect(Formatters.setSummary(42.5, 8), '42.5kg×8');
      expect(Formatters.setSummary(null, 20), '20회');
    });
  });

  group('Clock', () {
    test('FixedClock은 정한 시각을 돌려주고 바꿀 수 있다', () {
      final clock = FixedClock(DateTime(2026, 11, 2, 9));
      expect(clock.now(), DateTime(2026, 11, 2, 9));
      clock.value = DateTime(2026, 11, 3);
      expect(clock.now(), DateTime(2026, 11, 3));
    });

    test('SystemClock은 현재 시각을 돌려준다', () {
      final before = DateTime.now();
      final now = const SystemClock().now();
      expect(now.isBefore(before), isFalse);
    });
  });

  group('Env PRIVACY_POLICY_URL', () {
    test('기본값은 빈 문자열이고 필수 값이 아니다', () {
      const env = Env(
        environment: AppEnvironment.dev,
        neonAuthUrl: 'http://y',
        dataApiUrl: 'http://z/neondb/rest/v1',
      );
      expect(env.privacyPolicyUrl, '');
      expect(env.missingKeys, isEmpty);
    });

    test('생성자로 넘긴 값을 그대로 가진다', () {
      const env = Env(
        environment: AppEnvironment.prod,
        apiBaseUrl: 'http://x',
        neonAuthUrl: 'http://y',
        privacyPolicyUrl: 'https://example.com/privacy/workout',
      );
      expect(env.privacyPolicyUrl, 'https://example.com/privacy/workout');
    });

    test('fromEnvironment는 dart-define이 없으면 빈 값', () {
      expect(Env.fromEnvironment().privacyPolicyUrl, '');
    });
  });

  group('Env DATA_API_URL', () {
    test(
      'DATA_API_URL·NEON_AUTH_URL이 비면 missingKeys에 나오고 API_BASE_URL은 필수 아님',
      () {
        const env = Env(environment: AppEnvironment.dev, neonAuthUrl: '');
        expect(env.missingKeys, ['DATA_API_URL', 'NEON_AUTH_URL']);
        expect(env.apiBaseUrl, '');
        expect(env.dataApiUrl, '');
      },
    );

    test('생성자로 넘긴 값을 그대로 가진다', () {
      const env = Env(
        environment: AppEnvironment.dev,
        neonAuthUrl: 'https://auth.test/neondb/auth',
        dataApiUrl: 'https://ep.apirest.test/neondb/rest/v1',
        apiBaseUrl: 'http://old',
      );
      expect(env.dataApiUrl, 'https://ep.apirest.test/neondb/rest/v1');
      expect(env.apiBaseUrl, 'http://old');
      expect(env.missingKeys, isEmpty);
    });

    test('fromEnvironment는 dart-define이 없으면 빈 값', () {
      expect(Env.fromEnvironment().dataApiUrl, '');
    });
  });
}
