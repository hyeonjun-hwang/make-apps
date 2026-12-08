import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../common/feedback.dart';

/// S6-1 새 종목 만들기 / S11 내 종목 수정 시트.
/// 저장하면 만든(고친) [Exercise]를 돌려준다. 닫으면 null.
Future<Exercise?> showExerciseFormSheet(
  BuildContext context, {
  Exercise? editing,
  String initialName = '',
  BodyPart? initialBodyPart,
}) {
  return showModalBottomSheet<Exercise>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => ExerciseFormSheet(
      editing: editing,
      initialName: initialName,
      initialBodyPart: initialBodyPart,
    ),
  );
}

class ExerciseFormSheet extends ConsumerStatefulWidget {
  const ExerciseFormSheet({
    super.key,
    this.editing,
    this.initialName = '',
    this.initialBodyPart,
  });

  final Exercise? editing;
  final String initialName;
  final BodyPart? initialBodyPart;

  static const maxNameLength = 30;

  @override
  ConsumerState<ExerciseFormSheet> createState() => _ExerciseFormSheetState();
}

class _ExerciseFormSheetState extends ConsumerState<ExerciseFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.editing?.name ?? widget.initialName.trim(),
  );
  late BodyPart? _bodyPart = widget.editing?.bodyPart ?? widget.initialBodyPart;
  late RecordType _recordType =
      widget.editing?.recordType ?? RecordType.weightReps;

  /// 수정 중인 종목에 기록이 있으면 기록 방식을 바꿀 수 없다.
  bool _recordTypeLocked = false;
  bool _saving = false;
  String? _nameError;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    _name.addListener(() {
      if (_nameError != null) _nameError = null;
      setState(() {});
    });
    final editing = widget.editing;
    if (editing != null) {
      ref.read(exerciseRepositoryProvider).hasRecords(editing.id).then((has) {
        if (mounted) setState(() => _recordTypeLocked = has);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _canSave {
    final name = _name.text.trim();
    return !_saving &&
        name.isNotEmpty &&
        name.length <= ExerciseFormSheet.maxNameLength &&
        _bodyPart != null;
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final repo = ref.read(exerciseRepositoryProvider);
    final name = _name.text.trim();
    final bodyPart = _bodyPart!;
    setState(() => _saving = true);
    try {
      final Exercise result;
      final editing = widget.editing;
      if (editing == null) {
        result = await repo.createCustom(
          name: name,
          bodyPart: bodyPart,
          recordType: _recordType,
        );
      } else {
        await repo.updateCustom(
          id: editing.id,
          name: name,
          bodyPart: bodyPart,
          recordType: _recordType,
        );
        result = Exercise(
          id: editing.id,
          name: name,
          bodyPart: bodyPart,
          recordType: _recordType,
          isCustom: true,
          isHidden: editing.isHidden,
        );
      }
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() => _nameError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEdit ? '운동 수정' : '새 운동 만들기',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xl),
            TextField(
              key: const Key('exercise-form-name'),
              controller: _name,
              autofocus: !_isEdit && widget.initialName.isEmpty,
              maxLength: ExerciseFormSheet.maxNameLength,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: '이름',
                hintText: '예: 케이블 풀오버',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('부위', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final part in BodyPart.values)
                  ChoiceChip(
                    key: Key('form-part-${part.wire}'),
                    label: Text(part.label),
                    selected: _bodyPart == part,
                    onSelected: (_) => setState(() => _bodyPart = part),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            Text('기록 방식', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<RecordType>(
              segments: [
                for (final type in RecordType.values)
                  ButtonSegment(value: type, label: Text(type.label)),
              ],
              selected: {_recordType},
              showSelectedIcon: false,
              onSelectionChanged: _recordTypeLocked
                  ? null
                  : (s) => setState(() => _recordType = s.first),
            ),
            if (_recordTypeLocked) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '이미 기록이 있어서 기록 방식을 바꿀 수 없어요',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: '저장',
              isLoading: _saving,
              onPressed: _canSave ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}
