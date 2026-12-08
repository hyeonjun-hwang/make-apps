import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/async_value_view.dart';
import '../common/feedback.dart';
import '../common/routes.dart';
import '../shell/sync_status_badge.dart';
import 'exercise_entry_card.dart';
import 'set_row.dart';

/// S5 운동 기록(핵심 화면). 저장 버튼 없이 모든 변경이 바로 폰에 저장된다.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key, required this.date, this.openPicker = false});

  final DateTime date;

  /// 열자마자 종목 선택(S6)을 띄운다(홈의 [운동 추가]).
  final bool openPicker;

  static const memoMaxLength = 1000;

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  late final WorkoutRepository _repo;
  final _pendingEdits = PendingEdits();

  DateTime get _date => DateUtil.dateOnly(widget.date);

  @override
  void initState() {
    super.initState();
    _repo = ref.read(workoutRepositoryProvider);
    if (widget.openPicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.push(AppRoutes.pick(_date));
      });
    }
  }

  @override
  void dispose() {
    // 종목 없이 나가면 빈 기록을 남기지 않는다.
    unawaited(_repo.discardIfEmpty(_date).catchError((_) {}));
    super.dispose();
  }

  Future<void> _deleteDay() async {
    final ok = await showConfirmDialog(
      context,
      title: '이 날 운동을 모두 삭제할까요?',
      message: '${Formatters.monthDayWeekday(_date)}의 종목·세트·메모가 모두 삭제돼요.',
      confirmLabel: '삭제',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await runGuarded(context, () => _repo.deleteDay(_date));
    if (deleted && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(workoutDayProvider(_date));
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(Formatters.monthDayWeekday(_date)),
        actions: [
          const SyncStatusBadge(),
          PopupMenuButton<void>(
            key: const Key('workout-menu'),
            tooltip: '메뉴',
            itemBuilder: (context) => [
              PopupMenuItem(
                onTap: _deleteDay,
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: colors.error),
                  title: Text(
                    '이 날 운동 전체 삭제',
                    style: TextStyle(color: colors.error),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: PendingEditsScope(
        edits: _pendingEdits,
        child: GestureDetector(
          // 빈 곳을 누르면 키보드를 닫는다.
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: AsyncValueView<WorkoutDay?>(
            value: day,
            data: (day) {
              final entries = day?.entries ?? const <WorkoutExerciseEntry>[];
              if (entries.isEmpty) {
                return const Center(
                  child: EmptyState(
                    icon: Icons.fitness_center,
                    title: '아직 추가한 운동이 없어요',
                    description: '아래 [운동 추가]로 종목을 고르거나\n지난 운동을 불러오세요.',
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding,
                  AppSpacing.sm,
                  AppSpacing.screenPadding,
                  AppSpacing.xxl,
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  for (final (i, entry) in entries.indexed) ...[
                    ExerciseEntryCard(
                      key: ValueKey(entry.id),
                      entry: entry,
                      index: i,
                      date: _date,
                      isFirst: i == 0,
                      isLast: i == entries.length - 1,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  const SectionHeader(title: '운동 메모'),
                  _MemoField(
                    key: ValueKey('memo-${DateUtil.toDateKey(_date)}'),
                    date: _date,
                    initial: day?.memo ?? '',
                  ),
                ],
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            AppSpacing.sm,
            AppSpacing.screenPadding,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: AppButton(
                  label: '운동 추가',
                  icon: Icons.add,
                  onPressed: () => context.push(AppRoutes.pick(_date)),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: '불러오기',
                  icon: Icons.history,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => context.push(
                    AppRoutes.importWorkout(_date, returnToWorkout: true),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 운동 메모(최대 1,000자). 입력이 멈추고 0.5초 뒤 저장.
class _MemoField extends ConsumerStatefulWidget {
  const _MemoField({super.key, required this.date, required this.initial});

  final DateTime date;
  final String initial;

  @override
  ConsumerState<_MemoField> createState() => _MemoFieldState();
}

class _MemoFieldState extends ConsumerState<_MemoField> {
  late final WorkoutRepository _repo;
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  Timer? _timer;
  String _saved = '';

  @override
  void initState() {
    super.initState();
    _repo = ref.read(workoutRepositoryProvider);
    _saved = widget.initial;
  }

  @override
  void dispose() {
    if (_timer?.isActive ?? false) {
      _timer!.cancel();
      unawaited(_save(showErrors: false));
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save({bool showErrors = true}) async {
    final text = _controller.text;
    if (text == _saved) return;
    _saved = text;
    if (showErrors && mounted) {
      await runGuarded(context, () => _repo.updateMemo(widget.date, text));
    } else {
      await _repo.updateMemo(widget.date, text).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('workout-memo'),
      controller: _controller,
      minLines: 3,
      maxLines: 8,
      maxLength: WorkoutScreen.memoMaxLength,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(hintText: '오늘 운동은 어땠나요?'),
      onChanged: (_) {
        _timer?.cancel();
        _timer = Timer(const Duration(milliseconds: 500), _save);
      },
    );
  }
}
