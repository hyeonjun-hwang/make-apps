import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../common/date_helpers.dart';

/// 지표 값을 화면 문구로. 무게·볼륨은 kg, 횟수는 회.
String metricValueLabel(ExerciseMetric metric, double value) =>
    switch (metric) {
      ExerciseMetric.maxWeight ||
      ExerciseMetric.totalVolume => Formatters.kg(value),
      ExerciseMetric.maxReps ||
      ExerciseMetric.totalReps => Formatters.reps(value.round()),
    };

/// 종목 기록 변화 꺾은선 그래프. x축은 실제 날짜 간격, 점을 누르면 날짜·값 표시.
/// 점이 2개 이상일 때만 쓴다.
class ProgressLineChart extends StatelessWidget {
  const ProgressLineChart({
    super.key,
    required this.points,
    required this.metric,
  });

  final List<ProgressPoint> points;
  final ExerciseMetric metric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final first = points.first.date;
    final xs = [for (final p in points) daysBetween(first, p.date).toDouble()];
    final maxX = xs.last <= 0 ? 1.0 : xs.last;
    final values = [for (final p in points) p.value];
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final pad = (maxValue - minValue).abs() < 1e-9
        ? (maxValue == 0 ? 1.0 : maxValue * 0.1)
        : (maxValue - minValue) * 0.15;

    String dateAt(double x) =>
        Formatters.shortDate(DateUtil.addDays(first, x.round()));

    return AspectRatio(
      aspectRatio: 1.6,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: maxX,
          minY: (minValue - pad) < 0 ? 0 : minValue - pad,
          maxY: maxValue + pad,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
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
                reservedSize: AppSpacing.xxl + AppSpacing.md,
                getTitlesWidget: (value, meta) {
                  if (value == meta.min || value == meta.max) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      Formatters.decimal(value),
                      style: theme.textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: AppSpacing.xl + AppSpacing.xs,
                interval: maxX / 3 < 1 ? 1 : maxX / 3,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(dateAt(value), style: theme.textTheme.labelSmall),
                ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => colors.inverseSurface,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${Formatters.shortDate(points[s.spotIndex].date)}\n'
                    '${metricValueLabel(metric, s.y)}',
                    theme.textTheme.labelMedium!.copyWith(
                      color: colors.onInverseSurface,
                    ),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (final (i, p) in points.indexed) FlSpot(xs[i], p.value),
              ],
              color: colors.primary,
              barWidth: 3,
              isCurved: false,
              dotData: FlDotData(
                getDotPainter: (spot, percent, bar, index) =>
                    FlDotCirclePainter(
                      radius: AppSpacing.xs,
                      color: colors.primary,
                      strokeWidth: 2,
                      strokeColor: colors.surface,
                    ),
              ),
              belowBarData: BarAreaData(
                show: true,
                color: colors.primary.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
