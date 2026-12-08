import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../common/feedback.dart';
import 'set_row.dart';

enum _EntryAction { up, down, remove }

/// 세트 목록 요약. `40kg×20, 40kg×20`
String setsSummary(List<WorkoutSet> sets) => sets
    .where((s) => s.reps != null)
    .map((s) => Formatters.setSummary(s.weightKg, s.reps!))
    .join(', ');

/// S5의 종목 카드 하나: 제목·메뉴, 볼륨, 지난 기록, 세트 표, 세트 추가/삭제.
class ExerciseEntryCard extends ConsumerWidget {
  const ExerciseEntryCard({
    super.key,
    required this.entry,
    required this.index,
    required this.date,
    required this.isFirst,
    required this.isLast,
  });

  final WorkoutExerciseEntry entry;
  final int index;
  final DateTime date;
  final bool isFirst;
  final bool isLast;

  Future<void> _onMenu(
    BuildContext context,
    WorkoutRepository repo,
    _EntryAction action,
  ) async {
    await PendingEditsScope.flushOf(context);
    if (!context.mounted) return;
    switch (action) {
      case _EntryAction.up:
        await runGuarded(context, () => repo.moveExercise(entry.id, -1));
      case _EntryAction.down:
        await runGuarded(context, () => repo.moveExercise(entry.id, 1));
      case _EntryAction.remove:
        final ok = await showConfirmDialog(
          context,
          title: '이 종목을 삭제할까요?',
          message: '${entry.exercise.name}의 세트도 모두 삭제돼요.',
          confirmLabel: '삭제',
          destructive: true,
        );
        if (ok && context.mounted) {
          await runGuarded(context, () => repo.removeExercise(entry.id));
        }
    }
  }

  Future<void> _removeLastSet(BuildContext context, WorkoutRepository repo) =>
      runGuarded(context, () async {
        await PendingEditsScope.flushOf(context);
        final removed = await repo.removeLastSet(entry.id);
        if (removed == null || !context.mounted) return;
        showUndoSnackBar(
          context,
          message: '${removed.position + 1}세트를 삭제했어요',
          onUndo: () => repo.restoreSet(removed.id),
        );
      });

  Future<void> _appendPrevious(
    BuildContext context,
    WorkoutRepository repo,
  ) async {
    if (entry.sets.isNotEmpty) {
      final ok = await showConfirmDialog(
        context,
        title: '기존 세트 뒤에 추가할까요?',
        confirmLabel: '추가',
      );
      if (!ok || !context.mounted) return;
    }
    await runGuarded(context, () async {
      await PendingEditsScope.flushOf(context);
      await repo.appendPreviousSets(entry.id);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final repo = ref.read(workoutRepositoryProvider);
    final exercise = entry.exercise;
    final completed = entry.completedSetCount;
    final totalReps = entry.sets
        .where((s) => s.isCompleted)
        .fold<int>(0, (sum, s) => sum + (s.reps ?? 0));

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: AppSpacing.md + AppSpacing.xs / 2,
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                child: Text(
                  '${index + 1}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  '${exercise.bodyPart.label} · ${exercise.name}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              PopupMenuButton<_EntryAction>(
                key: Key('entry-menu-${entry.id}'),
                tooltip: '종목 메뉴',
                onSelected: (a) => _onMenu(context, repo, a),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _EntryAction.up,
                    enabled: !isFirst,
                    child: const ListTile(
                      leading: Icon(Icons.arrow_upward),
                      title: Text('위로 이동'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _EntryAction.down,
                    enabled: !isLast,
                    child: const ListTile(
                      leading: Icon(Icons.arrow_downward),
                      title: Text('아래로 이동'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _EntryAction.remove,
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: colors.error),
                      title: Text(
                        '종목 삭제',
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    left: AppSpacing.xxl + AppSpacing.sm,
                  ),
                  child: Text(
                    exercise.recordType == RecordType.weightReps
                        ? '완료 $completed세트 · 볼륨 ${Formatters.kg(entry.volumeKg)}'
                        : '완료 $completed세트 · 총 ${Formatters.reps(totalReps)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _PreviousRecordLine(
                  exerciseId: exercise.id,
                  date: date,
                  onAppend: () => _appendPrevious(context, repo),
                ),
                const SizedBox(height: AppSpacing.md),
                SetHeaderRow(recordType: exercise.recordType),
                const SizedBox(height: AppSpacing.xs),
                for (final (i, set) in entry.sets.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: SetRow(
                      key: ValueKey(set.id),
                      set: set,
                      index: i,
                      recordType: exercise.recordType,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: Key('remove-set-${entry.id}'),
                        onPressed: entry.sets.isEmpty
                            ? null
                            : () => _removeLastSet(context, repo),
                        icon: const Icon(Icons.remove),
                        label: const Text('세트 삭제'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: Key('add-set-${entry.id}'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            AppSize.buttonHeight,
                          ),
                        ),
                        onPressed: () => runGuarded(context, () async {
                          await PendingEditsScope.flushOf(context);
                          await repo.addSet(entry.id);
                        }),
                        icon: const Icon(Icons.add),
                        label: const Text('세트 추가'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "지난번 10/30 · 40kg×20, 40kg×20" + [지난 세트 불러오기] / "첫 기록이에요".
class _PreviousRecordLine extends ConsumerWidget {
  const _PreviousRecordLine({
    required this.exerciseId,
    required this.date,
    required this.onAppend,
  });

  final String exerciseId;
  final DateTime date;
  final VoidCallback onAppend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final previous = ref
        .watch(
          previousRecordProvider((
            exerciseId: exerciseId,
            before: DateUtil.dateOnly(date),
          )),
        )
        .value;

    final text = Text(
      previous == null
          ? '첫 기록이에요'
          : '지난번 ${Formatters.shortDate(previous.date)} · '
                '${setsSummary(previous.sets)}',
      style: theme.textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
    final button = previous == null
        ? null
        : TextButton(onPressed: onAppend, child: const Text('지난 세트 불러오기'));
    // 글자를 크게 키운 경우 버튼을 문구 아래로 내린다.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final line = Row(
      children: [
        Icon(
          Icons.history,
          size: AppSpacing.lg,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: text,
          ),
        ),
        if (!stacked) ?button,
      ],
    );

    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      constraints: const BoxConstraints(
        minHeight: AppSize.buttonHeight - AppSpacing.sm,
      ),
      child: stacked && button != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                line,
                Align(alignment: Alignment.centerRight, child: button),
              ],
            )
          : line,
    );
  }
}
