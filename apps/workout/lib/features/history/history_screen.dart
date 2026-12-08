import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/routes.dart';
import '../common/workout_summary_card.dart';
import '../shell/sync_status_badge.dart';
import 'month_calendar.dart';

/// S4 기록: 월 이동 + 달력 + 선택한 날 요약 + 이번 달 목록.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  DateTime? _month;
  DateTime? _selected;
  bool _touched = false;

  void _changeMonth(DateTime today, int delta) {
    final current = _month ?? DateUtil.startOfMonth(today);
    final next = DateTime(current.year, current.month + delta);
    setState(() {
      _month = next;
      _touched = true;
      _selected = DateUtil.isSameDay(next, DateUtil.startOfMonth(today))
          ? today
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final thisMonth = DateUtil.startOfMonth(today);
    final month = _month ?? thisMonth;
    final selected = _touched ? _selected : (_selected ?? today);
    final isThisMonth = DateUtil.isSameDay(month, thisMonth);
    final lastDay = DateTime(
      month.year,
      month.month,
      DateUtil.daysInMonth(month),
    );
    final workoutDates =
        ref.watch(workoutDatesProvider((from: month, to: lastDay))).value ??
        const <DateTime>{};

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('기록'),
        actions: const [SyncStatusBadge()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          0,
          AppSpacing.screenPadding,
          AppSpacing.xxl,
        ),
        children: [
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: '이전 달',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => _changeMonth(today, -1),
                    ),
                    Expanded(
                      child: Text(
                        Formatters.yearMonth(month),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: '다음 달',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: isThisMonth
                          ? null
                          : () => _changeMonth(today, 1),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                MonthCalendar(
                  month: month,
                  today: today,
                  selected: selected,
                  workoutDates: workoutDates,
                  onSelected: (day) => setState(() {
                    _selected = day;
                    _touched = true;
                  }),
                ),
              ],
            ),
          ),
          if (selected != null) ...[
            SectionHeader(title: Formatters.monthDayWeekday(selected)),
            _SelectedDaySummary(date: selected),
          ],
          SectionHeader(title: isThisMonth ? '이번 달 기록' : '${month.month}월 기록'),
          _MonthList(month: month, isThisMonth: isThisMonth),
        ],
      ),
    );
  }
}

class _SelectedDaySummary extends ConsumerWidget {
  const _SelectedDaySummary({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return AsyncValueView<WorkoutSummary?>(
      value: ref.watch(workoutSummaryProvider(DateUtil.dateOnly(date))),
      data: (summary) {
        if (summary == null) {
          return AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '이 날은 기록이 없어요',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      context.push(AppRoutes.workout(date, pick: true)),
                  icon: const Icon(Icons.add),
                  label: const Text('기록하기'),
                ),
              ],
            ),
          );
        }
        return WorkoutSummaryCard(
          summary: summary,
          onTap: () => context.push(AppRoutes.workout(date)),
        );
      },
    );
  }
}

class _MonthList extends ConsumerWidget {
  const _MonthList({required this.month, required this.isThisMonth});

  final DateTime month;
  final bool isThisMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<WorkoutSummary>>(
      value: ref.watch(monthSummariesProvider(month)),
      data: (items) {
        if (items.isEmpty) {
          return AppCard(
            child: EmptyState(
              icon: Icons.event_busy_outlined,
              title: isThisMonth ? '이번 달 기록이 없어요' : '이 달 기록이 없어요',
            ),
          );
        }
        return AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            children: [
              for (final (i, s) in items.indexed) ...[
                if (i > 0) const Divider(height: 1),
                WorkoutSummaryTile(
                  key: Key('month-item-${DateUtil.toDateKey(s.date)}'),
                  summary: s,
                  onTap: () => context.push(AppRoutes.workout(s.date)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
