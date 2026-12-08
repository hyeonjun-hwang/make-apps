import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../common/date_helpers.dart';

/// 날짜 칸 원 크기·점 크기.
const double dayCircleSize = AppSize.buttonHeight - AppSpacing.md;
const double workoutDotSize = AppSpacing.xs + AppSpacing.xs / 2;

/// 주간 날짜 줄(월~일). 좌우로 밀면 지난주/다음주(이번 주까지).
/// 운동한 날(완료 세트 ≥ 1) 아래에 점. 미래 날짜는 흐리고 눌러도 선택되지 않는다.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.selected,
    required this.today,
    required this.onSelected,
  });

  final DateTime selected;
  final DateTime today;
  final ValueChanged<DateTime> onSelected;

  /// 뒤로 넘길 수 있는 주 수(약 10년).
  static const int weekCount = 520;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  late final PageController _controller = PageController(
    initialPage: _pageOf(widget.selected),
  );

  int get _lastPage => WeekStrip.weekCount - 1;

  int _pageOf(DateTime date) {
    final weeksBack =
        daysBetween(
          DateUtil.startOfWeek(date),
          DateUtil.startOfWeek(widget.today),
        ) ~/
        7;
    return (_lastPage - weeksBack).clamp(0, _lastPage);
  }

  DateTime _mondayOf(int page) => DateUtil.addDays(
    DateUtil.startOfWeek(widget.today),
    -7 * (_lastPage - page),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 요일 글자 높이는 시스템 글자 크기에 따라 커진다.
    final labelHeight = MediaQuery.textScalerOf(context).scale(
      (Theme.of(context).textTheme.labelSmall?.fontSize ?? AppSpacing.md) * 1.6,
    );
    return SizedBox(
      height:
          labelHeight +
          dayCircleSize +
          workoutDotSize +
          AppSpacing.xs * 4 +
          AppSpacing.sm,
      child: PageView.builder(
        key: const Key('week-strip'),
        controller: _controller,
        itemCount: WeekStrip.weekCount,
        itemBuilder: (context, page) => _WeekRow(
          monday: _mondayOf(page),
          selected: widget.selected,
          today: widget.today,
          onSelected: widget.onSelected,
        ),
      ),
    );
  }
}

class _WeekRow extends ConsumerWidget {
  const _WeekRow({
    required this.monday,
    required this.selected,
    required this.today,
    required this.onSelected,
  });

  final DateTime monday;
  final DateTime selected;
  final DateTime today;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = DateUtil.daysOfWeek(monday);
    final workoutDates =
        ref
            .watch(workoutDatesProvider((from: days.first, to: days.last)))
            .value ??
        const <DateTime>{};
    return Row(
      children: [
        for (final day in days)
          Expanded(
            child: DayCell(
              keyPrefix: 'day',
              date: day,
              label: Formatters.weekdayShort(day),
              isSelected: DateUtil.isSameDay(day, selected),
              isToday: DateUtil.isSameDay(day, today),
              isFuture: DateUtil.isAfterDay(day, today),
              hasWorkout: workoutDates.any((d) => DateUtil.isSameDay(d, day)),
              onTap: () => onSelected(day),
            ),
          ),
      ],
    );
  }
}

/// 날짜 한 칸(주간 줄·월간 달력 공용).
/// 선택: 브랜드색 원 / 오늘: 테두리 원 / 운동한 날: 아래 점 / 미래: 흐리게, 탭 무시.
class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.keyPrefix,
    required this.date,
    required this.isSelected,
    required this.isToday,
    required this.isFuture,
    required this.hasWorkout,
    required this.onTap,
    this.label,
  });

  final String keyPrefix;
  final DateTime date;
  final String? label;
  final bool isSelected;
  final bool isToday;
  final bool isFuture;
  final bool hasWorkout;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateKey = DateUtil.toDateKey(date);
    final dim = colors.onSurface.withValues(alpha: 0.32);

    final Color textColor;
    final Color? fill;
    BoxBorder? border;
    if (isSelected) {
      textColor = colors.onPrimary;
      fill = colors.primary;
    } else if (isFuture) {
      textColor = dim;
      fill = null;
    } else {
      textColor = isToday ? colors.primary : colors.onSurface;
      fill = null;
    }
    if (isToday && !isSelected) {
      border = Border.all(color: colors.primary, width: 1.5);
    }

    return Semantics(
      button: !isFuture,
      selected: isSelected,
      label: Formatters.monthDayWeekday(date),
      child: InkWell(
        key: Key('$keyPrefix-$dateKey'),
        onTap: isFuture ? null : onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null) ...[
                Text(
                  label!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isFuture ? dim : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              Container(
                width: dayCircleSize,
                height: dayCircleSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: border,
                ),
                child: Text(
                  '${date.day}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: textColor,
                    fontWeight: isSelected || isToday
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              SizedBox.square(
                dimension: workoutDotSize,
                child: hasWorkout
                    ? DecoratedBox(
                        key: Key('$keyPrefix-dot-$dateKey'),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
