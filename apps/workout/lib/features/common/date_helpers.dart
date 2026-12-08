/// 두 날짜 사이의 일 수(`to - from`). 서머타임과 상관없이 날짜만 본다.
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
