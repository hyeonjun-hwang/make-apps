import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';

import '../../domain/domain.dart';

class StreakCard extends StatelessWidget {
  const StreakCard({super.key, required this.stats});

  final StreakStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = stats.streakDays > 0;
    final value = !stats.hasAnyWorkout
        ? '아직 기록이 없어요'
        : active
        ? '${Formatters.number(stats.streakDays)}일 연속'
        : '0일';
    final hint = !stats.hasAnyWorkout
        ? '운동을 기록하면 연속 운동일이 보여요'
        : stats.workedToday
        ? '오늘까지 이어졌어요'
        : active
        ? '오늘 운동하면 ${Formatters.number(stats.streakDays + 1)}일이 돼요'
        : '오늘 운동하면 다시 시작돼요';
    return Semantics(
      container: true,
      label: '연속 운동 $value. $hint',
      child: ExcludeSemantics(
        child: AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: AppSpacing.xxl + AppSpacing.lg,
                height: AppSpacing.xxl + AppSpacing.lg,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? colors.primaryContainer
                      : colors.surfaceContainerHighest,
                ),
                child: Icon(
                  Icons.local_fire_department,
                  size: AppSpacing.xl + AppSpacing.xs,
                  color: active ? colors.primary : colors.outline,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '연속 운동',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs / 2),
                    if (stats.hasAnyWorkout)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: Formatters.number(stats.streakDays),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: active ? '일 연속' : '일',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(value, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs / 2),
                    Text(
                      hint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
