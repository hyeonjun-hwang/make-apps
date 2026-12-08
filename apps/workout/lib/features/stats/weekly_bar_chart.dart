import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/domain.dart';

/// 주 기간 문구. `10/27~11/2`
String weekRangeLabel(WeeklyCount week) =>
    '${Formatters.shortDate(week.weekStart)}~${Formatters.shortDate(week.weekEnd)}';

/// 최근 8주 주별 운동 횟수 막대그래프. 막대를 누르면 그 주 기간과 횟수를 위에 보여 준다.
class WeeklyBarChart extends StatefulWidget {
  const WeeklyBarChart({super.key, required this.weeks});

  final List<WeeklyCount> weeks;

  @override
  State<WeeklyBarChart> createState() => _WeeklyBarChartState();
}

class _WeeklyBarChartState extends State<WeeklyBarChart> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final weeks = widget.weeks;
    if (weeks.isEmpty) return const SizedBox.shrink();
    final selectedIndex = (_touched ?? weeks.length - 1).clamp(
      0,
      weeks.length - 1,
    );
    final selected = weeks[selectedIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${weekRangeLabel(selected)} · ${selected.workoutDays}회',
          key: const Key('weekly-selected'),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        AspectRatio(
          aspectRatio: 1.8,
          child: BarChart(
            BarChartData(
              minY: 0,
              maxY: 7,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 1,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: AppSpacing.xl,
                    getTitlesWidget: (value, meta) => value % 1 == 0
                        ? SideTitleWidget(
                            meta: meta,
                            child: Text(
                              value.toInt().toString(),
                              style: theme.textTheme.labelSmall,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: AppSpacing.xl + AppSpacing.xs,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= weeks.length) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          Formatters.shortDate(weeks[i].weekStart),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: i == selectedIndex
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => colors.inverseSurface,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${weekRangeLabel(weeks[groupIndex])}\n'
                        '${weeks[groupIndex].workoutDays}회',
                        theme.textTheme.labelMedium!.copyWith(
                          color: colors.onInverseSurface,
                        ),
                      ),
                ),
                touchCallback: (event, response) {
                  final spot = response?.spot;
                  if (event.isInterestedForInteractions && spot != null) {
                    setState(() => _touched = spot.touchedBarGroupIndex);
                  }
                },
              ),
              barGroups: [
                for (final (i, w) in weeks.indexed)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: w.workoutDays.toDouble(),
                        width: AppSpacing.lg + AppSpacing.xs,
                        color: i == selectedIndex
                            ? colors.primary
                            : colors.primary.withValues(alpha: 0.35),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(AppRadius.sm / 2),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
