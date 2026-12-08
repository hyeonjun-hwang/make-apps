import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';

import '../../domain/domain.dart';

/// 부위 목록 문구. `가슴 · 등`
String bodyPartsLabel(List<BodyPart> parts) =>
    parts.map((p) => p.label).join(' · ');

/// 종목 이름 최대 [max]개 + `외 N개`.
String exerciseNamesLabel(List<String> names, {int max = 4}) {
  if (names.length <= max) return names.join(', ');
  return '${names.take(max).join(', ')} 외 ${names.length - max}개';
}

/// S3·S4 공용 운동 요약 카드. 누르면 그날 운동 화면으로.
class WorkoutSummaryCard extends StatelessWidget {
  const WorkoutSummaryCard({super.key, required this.summary, this.onTap});

  final WorkoutSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  Formatters.monthDayWeekday(summary.date),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            ],
          ),
          if (summary.bodyParts.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              bodyPartsLabel(summary.bodyParts),
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.primary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              _Stat(label: '종목', value: '${summary.exerciseCount}개'),
              _Stat(label: '완료 세트', value: '${summary.completedSetCount}세트'),
              _Stat(label: '총 볼륨', value: Formatters.kg(summary.totalVolumeKg)),
            ],
          ),
          if (summary.exerciseNames.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: AppSpacing.md),
            Text(
              exerciseNamesLabel(summary.exerciseNames),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }
}

/// 목록용 한 줄 요약(S4 이번 달 목록). 왼쪽에 날짜, 오른쪽에 부위·종목 수·볼륨.
class WorkoutSummaryTile extends StatelessWidget {
  const WorkoutSummaryTile({super.key, required this.summary, this.onTap});

  final WorkoutSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: AppSize.buttonHeight,
              height: AppSize.buttonHeight,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${summary.date.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    Formatters.weekdayShort(summary.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary.bodyParts.isEmpty
                        ? Formatters.monthDay(summary.date)
                        : bodyPartsLabel(summary.bodyParts),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '종목 ${summary.exerciseCount}개 · '
                    '${Formatters.kg(summary.totalVolumeKg)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
