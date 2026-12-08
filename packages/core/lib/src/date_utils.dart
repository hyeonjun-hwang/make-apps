/// 날짜 계산 함수. 모든 함수는 시각(시·분·초)을 버리고 "날짜"만 다룬다.
abstract final class DateUtil {
  /// 시각을 버린 같은 날 자정.
  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// `YYYY-MM-DD` 문자열. 서버·DB에 날짜를 저장할 때 쓴다.
  static String toDateKey(DateTime value) {
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// `YYYY-MM-DD` 문자열을 현지 날짜로 바꾼다. 형식이 틀리면 [FormatException].
  static DateTime parseDateKey(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
    if (match == null) throw FormatException('YYYY-MM-DD 형식이 아니에요', key);
    final date = DateTime(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
    if (toDateKey(date) != key) throw FormatException('존재하지 않는 날짜예요', key);
    return date;
  }

  /// 그 주의 월요일 (주 = 월~일).
  static DateTime startOfWeek(DateTime value) {
    final day = dateOnly(value);
    return DateTime(
      day.year,
      day.month,
      day.day - (day.weekday - DateTime.monday),
    );
  }

  /// 그 주의 월~일 7일.
  static List<DateTime> daysOfWeek(DateTime value) {
    final monday = startOfWeek(value);
    return [
      for (var i = 0; i < 7; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// [days]일 뒤(음수면 앞)의 날짜. 시각은 버리고, 서머타임에도 안전하다.
  static DateTime addDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  /// 그 달 1일.
  static DateTime startOfMonth(DateTime value) =>
      DateTime(value.year, value.month);

  /// 그 달의 날짜 수(28~31).
  static int daysInMonth(DateTime value) =>
      DateTime(value.year, value.month + 1, 0).day;

  /// [a]의 날짜가 [b]의 날짜보다 뒤인지(시각은 무시).
  static bool isAfterDay(DateTime a, DateTime b) =>
      dateOnly(a).isAfter(dateOnly(b));
}
