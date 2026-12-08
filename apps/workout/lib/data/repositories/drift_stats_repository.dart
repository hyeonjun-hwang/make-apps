import 'package:app_core/app_core.dart';

import '../../domain/domain.dart';
import '../local/workout_database.dart';
import 'local_reader.dart';

/// 폰 DB 기록으로 통계를 계산하는 [StatsRepository]. 계산은 [StatsCalculator].
class DriftStatsRepository implements StatsRepository {
  DriftStatsRepository({required WorkoutDatabase db, required Clock clock})
    : _r = LocalReader(db, clock);

  final LocalReader _r;

  @override
  Stream<StreakStats> watchCurrentStreak({required DateTime today}) => _r.watch(
    () async => StatsCalculator.currentStreak(
      await _r.loadDays(toKey: DateUtil.toDateKey(today)),
      today: today,
    ),
  );

  @override
  Stream<WeekStats> watchWeekStats(DateTime anyDayInWeek) => _r.watch(() async {
    final monday = DateUtil.startOfWeek(anyDayInWeek);
    final days = await _r.loadDays(
      fromKey: DateUtil.toDateKey(DateUtil.addDays(monday, -7)),
      toKey: DateUtil.toDateKey(DateUtil.addDays(monday, 6)),
    );
    return StatsCalculator.weekStats(days, anyDayInWeek);
  });

  @override
  Stream<List<WeeklyCount>> watchWeeklyCounts({
    required DateTime endingWeekOf,
    int weeks = 8,
  }) => _r.watch(() async {
    final lastMonday = DateUtil.startOfWeek(endingWeekOf);
    final days = await _r.loadDays(
      fromKey: DateUtil.toDateKey(
        DateUtil.addDays(lastMonday, -7 * (weeks - 1)),
      ),
      toKey: DateUtil.toDateKey(DateUtil.addDays(lastMonday, 6)),
    );
    return StatsCalculator.weeklyCounts(
      days,
      endingWeekOf: endingWeekOf,
      weeks: weeks,
    );
  });

  @override
  Stream<List<ExerciseStatsItem>> watchExerciseStatsList() => _r.watch(
    () async => StatsCalculator.exerciseStatsList(await _r.loadDays()),
  );

  @override
  Stream<ExerciseProgress> watchExerciseProgress({
    required String exerciseId,
    required StatsPeriod period,
    required ExerciseMetric metric,
    required DateTime today,
  }) => _r.watch(() async {
    final exercises = await _r.exerciseMap();
    final exercise = exercises[exerciseId];
    if (exercise == null) {
      throw const ValidationException('운동을 찾을 수 없어요');
    }
    return StatsCalculator.exerciseProgress(
      await _r.loadDays(),
      exercise,
      period: period,
      metric: metric,
      today: today,
    );
  });
}
