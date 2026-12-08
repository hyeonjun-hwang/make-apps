import 'package:app_core/app_core.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/domain.dart';
import '../common/feedback.dart';
import '../common/routes.dart';
import '../common/workout_summary_card.dart';
import '../workout/exercise_entry_card.dart';

/// S7 지난 운동 불러오기. [targetDate] 이전 기록을 최신순으로 20개씩.
class ImportWorkoutScreen extends ConsumerStatefulWidget {
  const ImportWorkoutScreen({
    super.key,
    required this.targetDate,
    this.returnToWorkout = false,
  });

  final DateTime targetDate;

  /// S5에서 열었으면 불러온 뒤 닫기만 한다(S5가 바로 새 내용을 보여 줌).
  /// 홈에서 열었으면 S5로 교체한다.
  final bool returnToWorkout;

  static const pageSize = 20;

  @override
  ConsumerState<ImportWorkoutScreen> createState() =>
      _ImportWorkoutScreenState();
}

class _ImportWorkoutScreenState extends ConsumerState<ImportWorkoutScreen> {
  final _scroll = ScrollController();
  final List<WorkoutSummary> _items = [];
  final Map<DateTime, Future<WorkoutDay?>> _previews = {};
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  DateTime? _expanded;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < AppSize.buttonHeight * 4) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final before = _items.isEmpty
          ? DateUtil.dateOnly(widget.targetDate)
          : _items.last.date;
      final page = await ref
          .read(workoutRepositoryProvider)
          .pastWorkouts(before: before, limit: ImportWorkoutScreen.pageSize);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length >= ImportWorkoutScreen.pageSize;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(DateTime date) => setState(() {
    if (_expanded != null && DateUtil.isSameDay(_expanded!, date)) {
      _expanded = null;
    } else {
      _expanded = date;
      _previews.putIfAbsent(
        date,
        () => ref.read(workoutRepositoryProvider).getDay(date),
      );
    }
  });

  Future<void> _import(DateTime source) async {
    if (_importing) return;
    setState(() => _importing = true);
    final target = DateUtil.dateOnly(widget.targetDate);
    final ok = await runGuarded(
      context,
      () => ref
          .read(workoutRepositoryProvider)
          .importWorkout(sourceDate: source, targetDate: target),
    );
    if (!mounted) return;
    setState(() => _importing = false);
    if (!ok) return;
    if (widget.returnToWorkout && context.canPop()) {
      context.pop();
    } else {
      context.pushReplacement(AppRoutes.workout(target));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('지난 운동 불러오기')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_items.isEmpty) {
      if (_loading) return const LoadingView();
      if (_error != null) {
        return ErrorView(message: _error!, onRetry: _loadMore);
      }
      return const Center(
        child: EmptyState(icon: Icons.history, title: '불러올 지난 운동이 없어요'),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      itemCount: _items.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          if (_loading) return const LoadingView();
          if (_error != null) {
            return ErrorView(message: _error!, onRetry: _loadMore);
          }
          return const SizedBox(height: AppSpacing.xl);
        }
        final item = _items[i];
        final expanded =
            _expanded != null && DateUtil.isSameDay(_expanded!, item.date);
        return _PastWorkoutCard(
          key: Key('import-item-${DateUtil.toDateKey(item.date)}'),
          summary: item,
          expanded: expanded,
          preview: _previews[item.date],
          importing: _importing,
          onTap: () => _toggle(item.date),
          onImport: () => _import(item.date),
        );
      },
    );
  }
}

class _PastWorkoutCard extends StatelessWidget {
  const _PastWorkoutCard({
    super.key,
    required this.summary,
    required this.expanded,
    required this.preview,
    required this.importing,
    required this.onTap,
    required this.onImport,
  });

  final WorkoutSummary summary;
  final bool expanded;
  final Future<WorkoutDay?>? preview;
  final bool importing;
  final VoidCallback onTap;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: expanded
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide.none,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          Formatters.monthDayWeekday(summary.date),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${bodyPartsLabel(summary.bodyParts)} · '
                          '${Formatters.kg(summary.totalVolumeKg)}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          exerciseNamesLabel(summary.exerciseNames),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: AppSpacing.md),
                  FutureBuilder<WorkoutDay?>(
                    future: preview,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const LoadingView();
                      }
                      final day = snapshot.data;
                      if (day == null) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry in day.entries)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.sm,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.exercise.name,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  Text(
                                    entry.sets.isEmpty
                                        ? '세트 없음'
                                        : '${entry.sets.length}세트 · '
                                              '${setsSummary(entry.sets)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label: '이 운동 불러오기',
                    icon: Icons.download,
                    isLoading: importing,
                    onPressed: onImport,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
