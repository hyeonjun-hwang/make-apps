import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/routes.dart';
import 'weekly_bar_chart.dart';
import 'streak_card.dart';

/// 최고 기록 문구. `최고 60kg` / `최고 20회`
String bestLabel(ExerciseStatsItem item) {
  if (item.exercise.recordType == RecordType.weightReps) {
    final w = item.bestWeightKg;
    return w == null ? '' : '최고 ${Formatters.kg(w)}';
  }
  final r = item.bestReps;
  return r == null ? '' : '최고 ${Formatters.reps(r)}';
}

/// S8 통계.
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: const Text('통계')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          0,
          AppSpacing.screenPadding,
          AppSpacing.xxl,
        ),
        children: [
          AsyncValueView<WeekStats>(
            value: ref.watch(weekStatsProvider),
            data: (stats) => WeekStatsCard(stats: stats),
          ),
          const SizedBox(height: AppSpacing.md),
          AsyncValueView<StreakStats>(
            value: ref.watch(currentStreakProvider),
            data: (stats) => StreakCard(stats: stats),
          ),
          const SectionHeader(title: '주별 운동 횟수'),
          AppCard(
            child: AsyncValueView<List<WeeklyCount>>(
              value: ref.watch(weeklyCountsProvider),
              data: (weeks) => WeeklyBarChart(weeks: weeks),
            ),
          ),
          const SectionHeader(title: '종목별 기록'),
          AsyncValueView<List<ExerciseStatsItem>>(
            value: ref.watch(exerciseStatsListProvider),
            data: (items) {
              if (items.isEmpty) {
                return const AppCard(
                  child: EmptyState(
                    icon: Icons.insights_outlined,
                    title: '운동을 기록하면 통계가 보여요',
                  ),
                );
              }
              return AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, item) in items.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      _ExerciseStatsTile(item: item),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 이번 주 카드: "이번 주 N회 운동", 총 볼륨, 지난주 대비.
class WeekStatsCard extends StatelessWidget {
  const WeekStatsCard({super.key, required this.stats});

  final WeekStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final delta = stats.volumeDeltaKg;
    final deltaColor = delta > 0
        ? AppColors.success
        : delta < 0
        ? AppColors.warning
        : colors.onSurfaceVariant;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '이번 주',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '이번 주 ${stats.workoutDays}회 운동',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _Figure(
                  label: '총 볼륨',
                  value: Formatters.kg(stats.totalVolumeKg),
                ),
              ),
              Expanded(
                child: _Figure(
                  label: '지난주 대비',
                  value: Formatters.signedKg(delta),
                  valueColor: deltaColor,
                  icon: delta > 0
                      ? Icons.trending_up
                      : delta < 0
                      ? Icons.trending_down
                      : Icons.trending_flat,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: AppSpacing.lg + AppSpacing.xs,
                color: valueColor,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(color: valueColor),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ExerciseStatsTile extends StatelessWidget {
  const _ExerciseStatsTile({required this.item});

  final ExerciseStatsItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      key: Key('stats-item-${item.exercise.id}'),
      onTap: () => context.push(AppRoutes.exerciseProgress(item.exercise.id)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSize.buttonHeight + AppSpacing.md,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(item.exercise.name, style: theme.textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.xs / 2),
                    Text(
                      '${item.exercise.bodyPart.label} · '
                      '마지막 ${Formatters.shortDate(item.lastDate)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  bestLabel(item),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
