import 'package:intl/intl.dart';

/// 화면에 보여 줄 숫자·날짜 문자열. 한국어(ko_KR) 기준.
abstract final class Formatters {
  static final _number = NumberFormat.decimalPattern('ko_KR');
  static final _decimal = NumberFormat('#,##0.##', 'ko_KR');

  /// 천 단위 쉼표. `14545` → `14,545`
  static String number(num value) => _number.format(value);

  /// 소수점 둘째 자리까지, 끝의 0은 생략. `42.50` → `42.5`, `40.0` → `40`
  static String decimal(num value) => _decimal.format(value);

  /// 무게. `1500` → `1,500kg`, `42.5` → `42.5kg`
  static String kg(num value) => '${decimal(value)}kg';

  /// 월·일. `11월 2일`
  static String monthDay(DateTime value) => '${value.month}월 ${value.day}일';

  /// 월·일·요일. `11월 2일 (월)`
  static String monthDayWeekday(DateTime value) =>
      '${monthDay(value)} (${weekdayShort(value)})';

  /// 요일 한 글자. 월=월 … 일=일
  static String weekdayShort(DateTime value) =>
      const ['월', '화', '수', '목', '금', '토', '일'][value.weekday - 1];

  /// 연·월. `2026년 11월`
  static String yearMonth(DateTime value) => '${value.year}년 ${value.month}월';

  /// 짧은 날짜. `10/30`
  static String shortDate(DateTime value) => '${value.month}/${value.day}';

  /// 횟수. `20회`, `1,000회`
  static String reps(int value) => '${number(value)}회';

  /// 부호 붙은 무게. `+1,200kg` / `-300kg` / `0kg`
  static String signedKg(num value) {
    if (value > 0) return '+${kg(value)}';
    if (value < 0) return '-${kg(-value)}';
    return kg(0);
  }

  /// 세트 한 줄 요약. `40kg×20`, 무게가 없으면(횟수만 종목) `20회`
  static String setSummary(double? weightKg, int reps) => weightKg == null
      ? Formatters.reps(reps)
      : '${kg(weightKg)}×${number(reps)}';

  /// 월·일·시각. `11월 2일 14:05`
  static String dateTime(DateTime value) {
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '${monthDay(value)} $h:$m';
  }
}
