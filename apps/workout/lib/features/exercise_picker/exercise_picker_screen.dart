import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/feedback.dart';
import 'exercise_form_sheet.dart';

/// S6 종목 선택. 검색·부위 필터·여러 개 선택(선택 순서 유지) → 선택 순서대로 추가.
class ExercisePickerScreen extends ConsumerStatefulWidget {
  const ExercisePickerScreen({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<ExercisePickerScreen> createState() =>
      _ExercisePickerScreenState();
}

class _ExercisePickerScreenState extends ConsumerState<ExercisePickerScreen> {
  final _search = TextEditingController();
  BodyPart? _bodyPart;

  /// 선택한 순서대로.
  final List<Exercise> _selected = [];
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isSelected(Exercise e) => _selected.any((s) => s.id == e.id);

  void _toggle(Exercise e) => setState(() {
    if (_isSelected(e)) {
      _selected.removeWhere((s) => s.id == e.id);
    } else {
      _selected.add(e);
    }
  });

  Future<void> _create() async {
    final created = await showExerciseFormSheet(
      context,
      initialName: _search.text,
      initialBodyPart: _bodyPart,
    );
    if (created == null || !mounted) return;
    setState(() {
      _selected.add(created);
      _search.clear();
      _bodyPart = null;
    });
  }

  Future<void> _add() async {
    if (_selected.isEmpty || _adding) return;
    setState(() => _adding = true);
    final ok = await runGuarded(
      context,
      () => ref.read(workoutRepositoryProvider).addExercises(widget.date, [
        for (final e in _selected) e.id,
      ]),
    );
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final count = _selected.length;

    return Scaffold(
      appBar: AppBar(title: const Text('운동 선택')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
            ),
            child: TextField(
              key: const Key('picker-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '운동 이름 검색',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '지우기',
                        icon: const Icon(Icons.close),
                        onPressed: _search.clear,
                      ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: AppSize.buttonHeight,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              children: [
                _FilterChip(
                  label: '전체',
                  selected: _bodyPart == null,
                  onTap: () => setState(() => _bodyPart = null),
                ),
                for (final part in BodyPart.values)
                  _FilterChip(
                    label: part.label,
                    selected: _bodyPart == part,
                    onTap: () => setState(() => _bodyPart = part),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncValueView<List<Exercise>>(
              value: ref.watch(pickerExercisesProvider),
              data: (all) {
                final items = filterExercises(
                  all,
                  query: query,
                  bodyPart: _bodyPart,
                );
                return ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    ListTile(
                      key: const Key('picker-create'),
                      leading: Icon(
                        Icons.add_circle_outline,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(
                        query.isEmpty ? '새 종목 만들기' : "'$query' 새로 만들기",
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: _create,
                    ),
                    const Divider(height: 1),
                    if (items.isEmpty)
                      EmptyState(
                        icon: Icons.search_off,
                        title: '찾는 운동이 없나요?',
                        action: AppButton(
                          label: '새로 만들기',
                          variant: AppButtonVariant.secondary,
                          onPressed: _create,
                        ),
                      )
                    else
                      for (final e in items)
                        _ExerciseTile(
                          exercise: e,
                          order: _selected.indexWhere((s) => s.id == e.id),
                          onTap: () => _toggle(e),
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_selected.isNotEmpty)
              SizedBox(
                height: AppSize.buttonHeight,
                child: ListView(
                  key: const Key('picker-selected'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding,
                  ),
                  children: [
                    for (final e in _selected)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: InputChip(
                          label: Text(e.name),
                          onDeleted: () => _toggle(e),
                          deleteButtonTooltipMessage: '빼기',
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                AppSpacing.sm,
                AppSpacing.screenPadding,
                AppSpacing.sm,
              ),
              child: AppButton(
                label: count == 0 ? '운동을 선택해 주세요' : '$count개의 운동 추가하기',
                isLoading: _adding,
                onPressed: count == 0 ? null : _add,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: Center(
        child: ChoiceChip(
          key: Key('filter-$label'),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          onSelected: (_) => onTap(),
        ),
      ),
    );
  }
}

class _ExerciseTile extends StatelessWidget {
  const _ExerciseTile({
    required this.exercise,
    required this.order,
    required this.onTap,
  });

  final Exercise exercise;

  /// 선택 순서(0부터). 선택 안 했으면 -1.
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = order >= 0;
    return ListTile(
      key: Key('picker-item-${exercise.id}'),
      minTileHeight: AppSize.buttonHeight + AppSpacing.sm,
      selected: selected,
      selectedTileColor: colors.primaryContainer.withValues(alpha: 0.4),
      leading: Checkbox(value: selected, onChanged: (_) => onTap()),
      title: Text(
        exercise.name,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: colors.onSurface,
          fontWeight: selected ? FontWeight.w600 : null,
        ),
      ),
      subtitle: Row(
        children: [
          Text(exercise.bodyPart.label),
          if (exercise.isCustom) ...[
            const SizedBox(width: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs + AppSpacing.xs / 2,
              ),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                '내 종목',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      trailing: selected
          ? CircleAvatar(
              radius: AppSpacing.md,
              backgroundColor: colors.primary,
              child: Text(
                '${order + 1}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onPrimary,
                ),
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
