import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('DateUtil', () {
    test('toDateKey는 YYYY-MM-DD로 만든다', () {
      expect(DateUtil.toDateKey(DateTime(2026, 11, 2, 23, 59)), '2026-11-02');
    });

    test('parseDateKey는 잘못된 형식과 없는 날짜를 거부한다', () {
      expect(DateUtil.parseDateKey('2026-11-02'), DateTime(2026, 11, 2));
      expect(() => DateUtil.parseDateKey('2026-2-1'), throwsFormatException);
      expect(() => DateUtil.parseDateKey('2026-02-30'), throwsFormatException);
    });

    test('startOfWeek는 월요일을 돌려준다 (일요일은 그 전 월요일)', () {
      expect(
        DateUtil.startOfWeek(DateTime(2026, 11, 2)),
        DateTime(2026, 11, 2),
      );
      expect(
        DateUtil.startOfWeek(DateTime(2026, 11, 8, 23, 59)),
        DateTime(2026, 11, 2),
      );
      expect(
        DateUtil.startOfWeek(DateTime(2026, 11, 9)),
        DateTime(2026, 11, 9),
      );
    });

    test('daysOfWeek는 월~일 7일이고 월을 넘어가도 맞다', () {
      final days = DateUtil.daysOfWeek(DateTime(2026, 12, 31));
      expect(days.first, DateTime(2026, 12, 28));
      expect(days.last, DateTime(2027, 1, 3));
    });
  });

  group('Formatters', () {
    test('숫자와 무게', () {
      expect(Formatters.number(14545), '14,545');
      expect(Formatters.kg(1500), '1,500kg');
      expect(Formatters.kg(42.5), '42.5kg');
      expect(Formatters.kg(40.0), '40kg');
    });

    test('날짜', () {
      expect(Formatters.monthDayWeekday(DateTime(2026, 11, 2)), '11월 2일 (월)');
    });
  });

  group('Env', () {
    test('값이 없으면 missingKeys에 나온다', () {
      const env = Env(environment: AppEnvironment.dev, neonAuthUrl: 'x');
      expect(env.missingKeys, ['DATA_API_URL']);
      expect(env.isProd, isFalse);
    });
  });

  test('AppException 메시지는 한국어 사용자 문구다', () {
    expect(const NetworkException().message, '인터넷 연결을 확인해 주세요');
    expect(const ServerException(statusCode: 500).statusCode, 500);
  });
}
