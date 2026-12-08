import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/feedback.dart';
import '../exercise_picker/exercise_form_sheet.dart';

/// S11 내 종목 관리: 내가 만든 종목 목록, 숨기기, 수정 시트.
class MyExercisesScreen extends ConsumerWidget {
  const MyExercisesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('내 종목 관리')),
      body: AsyncValueView<List<Exercise>>(
        value: ref.watch(customExercisesProvider),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.playlist_add,
                title: '직접 만든 운동이 없어요',
                description: '운동 선택 화면에서 새 종목을 만들 수 있어요.',
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            children: [
              Text(
                '숨긴 종목은 운동 선택에서 안 보이지만, 지난 기록과 통계에는 그대로 남아요.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, e) in items.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      _MyExerciseTile(exercise: e),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MyExerciseTile extends ConsumerWidget {
  const _MyExerciseTile({required this.exercise});

  final Exercise exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final hidden = exercise.isHidden;
    return ListTile(
      key: Key('my-exercise-${exercise.id}'),
      minTileHeight: AppSize.buttonHeight + AppSpacing.md,
      title: Text(
        exercise.name,
        style: TextStyle(color: hidden ? colors.onSurfaceVariant : null),
      ),
      subtitle: Text(
        '${exercise.bodyPart.label} · ${exercise.recordType.label}'
        '${hidden ? ' · 숨김' : ''}',
      ),
      trailing: IconButton(
        key: Key('hide-${exercise.id}'),
        tooltip: hidden ? '다시 보이기' : '숨기기',
        icon: Icon(
          hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
        onPressed: () => runGuarded(
          context,
          () => ref
              .read(exerciseRepositoryProvider)
              .setHidden(exercise.id, hidden: !hidden),
        ),
      ),
      onTap: () => showExerciseFormSheet(context, editing: exercise),
    );
  }
}
