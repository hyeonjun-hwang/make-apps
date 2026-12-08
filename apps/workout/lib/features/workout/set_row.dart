import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../common/feedback.dart';
import 'number_input_formatters.dart';

/// S5 안에서 아직 저장 안 된(0.5초 대기 중) 세트 입력들.
/// 세트 추가·삭제·이동 전에 [flush]해서 방금 친 값이 먼저 저장되게 한다.
class PendingEdits {
  final _flushers = <Future<void> Function()>{};

  void add(Future<void> Function() flusher) => _flushers.add(flusher);
  void remove(Future<void> Function() flusher) => _flushers.remove(flusher);

  Future<void> flush() async {
    for (final f in [..._flushers]) {
      await f();
    }
  }
}

class PendingEditsScope extends InheritedWidget {
  const PendingEditsScope({
    super.key,
    required this.edits,
    required super.child,
  });

  final PendingEdits edits;

  static PendingEdits? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PendingEditsScope>()?.edits;

  /// [context] 아래 대기 중인 입력을 모두 저장한다.
  static Future<void> flushOf(BuildContext context) =>
      maybeOf(context)?.flush() ?? Future<void>.value();

  @override
  bool updateShouldNotify(PendingEditsScope oldWidget) =>
      edits != oldWidget.edits;
}

/// 세트 표 열 너비.
abstract final class SetColumns {
  static const double number = AppSpacing.xxl;
  static const double done = AppSize.buttonHeight;
}

/// 세트 표 머리줄: `세트 | kg | 회 | 완료` (횟수만 종목은 kg 없음).
class SetHeaderRow extends StatelessWidget {
  const SetHeaderRow({super.key, required this.recordType});

  final RecordType recordType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget cell(String text) =>
        Text(text, style: style, textAlign: TextAlign.center);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Row(
        children: [
          SizedBox(width: SetColumns.number, child: cell('세트')),
          const SizedBox(width: AppSpacing.sm),
          if (recordType == RecordType.weightReps) ...[
            Expanded(child: cell('kg')),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(child: cell('회')),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(width: SetColumns.done, child: cell('완료')),
        ],
      ),
    );
  }
}

/// 세트 한 줄. 입력은 멈추고 0.5초 뒤 저장, 완료 버튼은 바로 저장.
/// 완료된 줄은 브랜드색 배경 + 채워진 체크로 한눈에 구분된다.
class SetRow extends ConsumerStatefulWidget {
  const SetRow({
    super.key,
    required this.set,
    required this.index,
    required this.recordType,
  });

  final WorkoutSet set;
  final int index;
  final RecordType recordType;

  static const saveDelay = Duration(milliseconds: 500);

  @override
  ConsumerState<SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<SetRow> {
  late final WorkoutRepository _repo;
  late final TextEditingController _kg;
  late final TextEditingController _reps;
  final _kgFocus = FocusNode();
  final _repsFocus = FocusNode();
  Timer? _saveTimer;
  PendingEdits? _pendingEdits;

  bool get _hasWeight => widget.recordType == RecordType.weightReps;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(workoutRepositoryProvider);
    _kg = TextEditingController(text: formatWeightInput(widget.set.weightKg));
    _reps = TextEditingController(text: formatRepsInput(widget.set.reps));
    for (final (focus, controller) in [(_kgFocus, _kg), (_repsFocus, _reps)]) {
      focus.addListener(() => _onFocusChange(focus, controller));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final edits = PendingEditsScope.maybeOf(context);
    if (edits != _pendingEdits) {
      _pendingEdits?.remove(_flush);
      _pendingEdits = edits?..add(_flush);
    }
  }

  /// 대기 중인 입력이 있으면 지금 저장한다.
  Future<void> _flush() async {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      await _persist();
    }
  }

  @override
  void didUpdateWidget(SetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 바깥(실행 취소·동기화·세트 복사)에서 값이 바뀌었고, 지금 고치는 중이 아니면 반영.
    if (_saveTimer == null) {
      if (!_kgFocus.hasFocus &&
          parseWeightInput(_kg.text) != widget.set.weightKg) {
        _kg.text = formatWeightInput(widget.set.weightKg);
      }
      if (!_repsFocus.hasFocus &&
          parseRepsInput(_reps.text) != widget.set.reps) {
        _reps.text = formatRepsInput(widget.set.reps);
      }
    }
  }

  @override
  void dispose() {
    _pendingEdits?.remove(_flush);
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      unawaited(_persist(showErrors: false));
    }
    _kg.dispose();
    _reps.dispose();
    _kgFocus.dispose();
    _repsFocus.dispose();
    super.dispose();
  }

  void _onFocusChange(FocusNode focus, TextEditingController controller) {
    if (focus.hasFocus) {
      // 들어가면 전체 선택 → 바로 새 숫자를 치면 덮어쓴다.
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    } else {
      _flush();
    }
  }

  double? get _weight => _hasWeight ? parseWeightInput(_kg.text) : null;
  int? get _repsValue => parseRepsInput(_reps.text);

  bool get _weightValid {
    final w = _weight;
    return w == null || SetRules.isValidWeight(w);
  }

  bool get _repsValid {
    final r = _repsValue;
    return r == null || SetRules.isValidReps(r);
  }

  bool get _canComplete =>
      _weightValid &&
      _repsValid &&
      SetRules.canComplete(
        widget.recordType,
        weightKg: _weight,
        reps: _repsValue,
      );

  void _onChanged(String _) {
    setState(() {}); // 완료 버튼 활성 상태·오류 표시 갱신
    _saveTimer?.cancel();
    _saveTimer = Timer(SetRow.saveDelay, _persist);
  }

  Future<void> _persist({bool showErrors = true}) async {
    _saveTimer = null;
    final weight = _weight;
    final reps = _repsValue;
    if (weight == widget.set.weightKg && reps == widget.set.reps) return;
    if (!_weightValid || !_repsValid) {
      if (showErrors && mounted) {
        showMessage(
          context,
          _weightValid
              ? SetRules.repsErrorMessage
              : SetRules.weightErrorMessage,
        );
      }
      return;
    }
    if (showErrors && mounted) {
      await runGuarded(
        context,
        () => _repo.updateSet(widget.set.id, weightKg: weight, reps: reps),
      );
    } else {
      try {
        await _repo.updateSet(widget.set.id, weightKg: weight, reps: reps);
      } catch (_) {
        // 화면을 떠나는 중이라 알릴 곳이 없다.
      }
    }
  }

  Future<void> _toggleCompleted() async {
    final completing = !widget.set.isCompleted;
    await _flush();
    if (!mounted) return;
    if (completing) {
      FocusScope.of(context).unfocus();
      HapticFeedback.mediumImpact();
    }
    await runGuarded(
      context,
      () => _repo.setCompleted(widget.set.id, completed: completing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = widget.set.isCompleted;
    final id = widget.set.id;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: done ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          SizedBox(
            width: SetColumns.number,
            child: Text(
              '${widget.index + 1}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: done
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (_hasWeight) ...[
            Expanded(
              child: _NumberField(
                key: Key('set-kg-$id'),
                controller: _kg,
                focusNode: _kgFocus,
                done: done,
                hasError: !_weightValid,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                formatter: const WeightInputFormatter(),
                textInputAction: TextInputAction.next,
                onChanged: _onChanged,
                onSubmitted: (_) => _repsFocus.requestFocus(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: _NumberField(
              key: Key('set-reps-$id'),
              controller: _reps,
              focusNode: _repsFocus,
              done: done,
              hasError: !_repsValid,
              keyboardType: TextInputType.number,
              formatter: const RepsInputFormatter(),
              textInputAction: TextInputAction.done,
              onChanged: _onChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: SetColumns.done,
            height: AppSize.buttonHeight,
            child: Center(
              child: done
                  ? IconButton.filled(
                      key: Key('set-done-$id'),
                      tooltip: '완료 취소',
                      iconSize: AppSpacing.xl + AppSpacing.xs,
                      onPressed: _toggleCompleted,
                      icon: const Icon(Icons.check),
                    )
                  : IconButton.outlined(
                      key: Key('set-done-$id'),
                      tooltip: '세트 완료',
                      iconSize: AppSpacing.xl + AppSpacing.xs,
                      onPressed: _canComplete ? _toggleCompleted : null,
                      icon: const Icon(Icons.check),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.done,
    required this.hasError,
    required this.keyboardType,
    required this.formatter,
    required this.textInputAction,
    required this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool done;
  final bool hasError;
  final TextInputType keyboardType;
  final TextInputFormatter formatter;
  final TextInputAction textInputAction;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(AppRadius.sm);
    return SizedBox(
      height: AppSize.buttonHeight - AppSpacing.xs,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        inputFormatters: [formatter],
        textInputAction: textInputAction,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: done ? colors.onPrimaryContainer : colors.onSurface,
        ),
        decoration: InputDecoration(
          hintText: '-',
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          filled: true,
          fillColor: done
              ? colors.surface.withValues(alpha: 0.6)
              : colors.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: hasError
                ? BorderSide(color: colors.error, width: 1.5)
                : BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(
              color: hasError ? colors.error : colors.primary,
              width: 2,
            ),
          ),
        ),
      ),
    );
  }
}
