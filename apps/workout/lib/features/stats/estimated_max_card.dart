import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';

import '../../domain/domain.dart';

class EstimatedMaxCard extends StatelessWidget {
  const EstimatedMaxCard({super.key, required this.record});

  final EstimatedOneRepMax record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final value = (record.valueKg * 10).round() / 10;
    final basis =
        '${Formatters.kg(record.weightKg)}×${record.reps} 기준 · ${Formatters.monthDay(record.date)}';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Icon(
              Icons.fitness_center,
              size: AppSpacing.xxl,
              color: colors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Semantics(
              container: true,
              label:
                  '예상 최대 무게 ${Formatters.decimal(value)}킬로그램, ${Formatters.decimal(record.weightKg)}킬로그램 ${record.reps}회 기준, ${Formatters.monthDay(record.date)}',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '예상 최대 무게',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        Formatters.kg(value),
                        key: const Key('orm-value'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        basis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '예상 최대 무게 설명 보기',
            icon: const Icon(Icons.info_outline),
            color: colors.onSurfaceVariant,
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (context) => const _EstimatedMaxExplanation(),
            ),
          ),
        ],
      ),
    );
  }
}

class _EstimatedMaxExplanation extends StatelessWidget {
  const _EstimatedMaxExplanation();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('예상 최대 무게란?', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            Text(
              '지금까지 기록한 세트로 계산한, 한 번에 들 수 있는 최대 무게(1RM)예요. 1~12회 한 세트로만 계산하고, 실제로 든 무게와는 다를 수 있어요.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('계산 방법 (Epley 공식)', style: theme.textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.xs),
                  const Text('무게 × (1 + 횟수 ÷ 30)'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: '확인',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
