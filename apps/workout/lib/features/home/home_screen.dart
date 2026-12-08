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
import 'week_strip.dart';

/// S3 홈(오늘).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    var selected = _selected ?? today;
    // 날짜가 바뀌어(자정 지남) 선택한 날이 미래가 되면 오늘로.
    if (DateUtil.isAfterDay(selected, today)) selected = today;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(Formatters.yearMonth(selected)),
        actions: const [SyncStatusBadge()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          AppSpacing.sm,
          AppSpacing.screenPadding,
          AppSpacing.xxl,
        ),
        children: [
          const _WeekCountCard(),
          const SizedBox(height: AppSpacing.lg),
          WeekStrip(
            selected: selected,
            today: today,
            onSelected: (date) => setState(() => _selected = date),
          ),
          SectionHeader(
            title: DateUtil.isSameDay(selected, today)
                ? '오늘 · ${Formatters.monthDayWeekday(selected)}'
                : Formatters.monthDayWeekday(selected),
          ),
          _DaySummary(date: selected),
        ],
      ),
    );
  }
}

/// "이번 주 N회". 누르면 통계 탭.
class _WeekCountCard extends ConsumerWidget {
  const _WeekCountCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final days = ref.watch(weekStatsProvider).value?.workoutDays ?? 0;
    return AppCard(
      onTap: () => context.go(AppRoutes.stats),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(Icons.bolt, color: colors.onPrimaryContainer),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text('이번 주 $days회', style: theme.textTheme.titleLarge),
          ),
          Text(
            '통계 보기',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _DaySummary extends ConsumerWidget {
  const _DaySummary({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(workoutSummaryProvider(DateUtil.dateOnly(date)));
    return AsyncValueView<WorkoutSummary?>(
      value: summary,
      data: (summary) {
        if (summary == null) {
          return AppCard(
            child: EmptyState(
              icon: Icons.fitness_center,
              title: '아직 기록이 없어요',
              action: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppButton(
                    label: '운동 추가',
                    icon: Icons.add,
                    onPressed: () =>
                        context.push(AppRoutes.workout(date, pick: true)),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label: '지난 운동 불러오기',
                    icon: Icons.history,
                    variant: AppButtonVariant.secondary,
                    onPressed: () =>
                        context.push(AppRoutes.importWorkout(date)),
                  ),
                ],
              ),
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
