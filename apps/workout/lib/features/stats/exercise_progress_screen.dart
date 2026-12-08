import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/routes.dart';
import '../workout/exercise_entry_card.dart';
import 'progress_line_chart.dart';
import 'estimated_max_card.dart';

/// S9 종목별 기록 변화.
class ExerciseProgressScreen extends ConsumerStatefulWidget {
  const ExerciseProgressScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  ConsumerState<ExerciseProgressScreen> createState() =>
      _ExerciseProgressScreenState();
}

class _ExerciseProgressScreenState
    extends ConsumerState<ExerciseProgressScreen> {
  StatsPeriod _period = StatsPeriod.threeMonths;
  ExerciseMetric? _metric;

  /// 기록 방식은 통계 목록에서 먼저 알아내고, 진행 데이터가 오면 그것으로 확정.
  RecordType? _recordType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statsList = ref.watch(exerciseStatsListProvider);
    final listItem = statsList.value
        ?.where((i) => i.exercise.id == widget.exerciseId)
        .firstOrNull;
    // 기록 방식을 모르는 채로 엉뚱한 지표를 먼저 요청하지 않도록 목록을 기다린다.
    if (_recordType == null && listItem == null && statsList.isLoading) {
      return Scaffold(appBar: AppBar(), body: const LoadingView());
    }
    final recordType =
        _recordType ?? listItem?.exercise.recordType ?? RecordType.weightReps;
    final metrics = ExerciseMetric.forType(recordType);
    final metric = (_metric != null && metrics.contains(_metric))
        ? _metric!
        : ExerciseMetric.defaultFor(recordType);

    final progress = ref.watch(
      exerciseProgressProvider((
        exerciseId: widget.exerciseId,
        period: _period,
        metric: metric,
      )),
    );
    final loadedType = progress.value?.exercise.recordType;
    if (loadedType != null && loadedType != _recordType) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _recordType = loadedType);
      });
    }
    final name = progress.value?.exercise.name ?? listItem?.exercise.name ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          AppSpacing.sm,
          AppSpacing.screenPadding,
          AppSpacing.xxl,
        ),
        children: [
          SegmentedButton<StatsPeriod>(
            key: const Key('period-selector'),
            showSelectedIcon: false,
            segments: [
              for (final p in StatsPeriod.values)
                ButtonSegment(value: p, label: Text(p.label)),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<ExerciseMetric>(
            key: const Key('metric-selector'),
            showSelectedIcon: false,
            segments: [
              for (final m in metrics)
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {metric},
            onSelectionChanged: (s) => setState(() => _metric = s.first),
          ),
          const SizedBox(height: AppSpacing.lg),
          AsyncValueView<ExerciseProgress>(
            value: progress,
            data: (p) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(metric.label, style: theme.textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.lg),
                      if (p.points.length >= 2)
                        ProgressLineChart(points: p.points, metric: metric)
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xxl,
                          ),
                          child: Center(
                            child: Text(
                              '기록이 2번 이상 쌓이면 그래프가 보여요',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (p.best != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  PersonalRecordCard(
                    record: p.best!,
                    recordType: p.exercise.recordType,
                  ),
                ],
                if (p.exercise.recordType == RecordType.weightReps &&
                    p.estimatedOneRepMax != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  EstimatedMaxCard(record: p.estimatedOneRepMax!),
                ],
                const SectionHeader(title: '날짜별 기록'),
                if (p.history.isEmpty)
                  Text(
                    '이 기간에는 기록이 없어요',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, h) in p.history.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            key: Key('history-${DateUtil.toDateKey(h.date)}'),
                            minTileHeight: AppSize.buttonHeight + AppSpacing.sm,
                            title: Text(Formatters.monthDayWeekday(h.date)),
                            subtitle: Text(setsSummary(h.sets)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                context.push(AppRoutes.workout(h.date)),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 개인 최고 기록 카드. 무게×횟수: 최고 무게(그때 횟수, 날짜) / 횟수만: 최고 횟수(날짜).
class PersonalRecordCard extends StatelessWidget {
  const PersonalRecordCard({
    super.key,
    required this.record,
    required this.recordType,
  });

  final PersonalRecord record;
  final RecordType recordType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isWeight =
        recordType == RecordType.weightReps && record.weightKg != null;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Icon(
            Icons.emoji_events_outlined,
            color: colors.onPrimaryContainer,
            size: AppSpacing.xxl,
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isWeight ? '개인 최고 무게' : '개인 최고 횟수',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  isWeight
                      ? Formatters.kg(record.weightKg!)
                      : Formatters.reps(record.reps),
                  key: const Key('pr-value'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  isWeight
                      ? '${Formatters.reps(record.reps)} · ${Formatters.monthDay(record.date)}'
                      : Formatters.monthDay(record.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
