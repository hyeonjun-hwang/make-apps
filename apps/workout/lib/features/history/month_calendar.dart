import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';

import '../home/week_strip.dart';

/// 월간 달력(월요일 시작). 운동한 날 점, 오늘 테두리, 선택한 날 브랜드색.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.workoutDates,
    required this.onSelected,
  });

  /// 그 달의 아무 날.
  final DateTime month;
  final DateTime today;
  final DateTime? selected;
  final Set<DateTime> workoutDates;
  final ValueChanged<DateTime> onSelected;

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = DateUtil.startOfMonth(month);
    final dayCount = DateUtil.daysInMonth(month);
    final leading = first.weekday - DateTime.monday;
    final cellCount = ((leading + dayCount) / 7).ceil() * 7;

    bool isWorkout(DateTime day) =>
        workoutDates.any((d) => DateUtil.isSameDay(d, day));

    final rows = <Widget>[];
    for (var start = 0; start < cellCount; start += 7) {
      rows.add(
        Row(
          children: [
            for (var i = start; i < start + 7; i++)
              Expanded(
                child: () {
                  final dayNumber = i - leading + 1;
                  if (dayNumber < 1 || dayNumber > dayCount) {
                    return const SizedBox.shrink();
                  }
                  final day = DateTime(first.year, first.month, dayNumber);
                  return DayCell(
                    keyPrefix: 'cal',
                    date: day,
                    isSelected:
                        selected != null && DateUtil.isSameDay(day, selected!),
                    isToday: DateUtil.isSameDay(day, today),
                    isFuture: DateUtil.isAfterDay(day, today),
                    hasWorkout: isWorkout(day),
                    onTap: () => onSelected(day),
                  );
                }(),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (final w in _weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ...rows,
      ],
    );
  }
}
