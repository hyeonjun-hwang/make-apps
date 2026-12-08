import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';
import 'package:workout/data/local/workout_database.dart';

import 'companions_factory.dart';
import 'test_helpers.dart';

void main() {
  late Device d;
  final today = DateTime(2026, 12, 8);
  setUp(() async {
    d = Device(userId: 'user', now: today);
    await d.db
        .into(d.db.workouts)
        .insert(WorkoutsCompanionFactory.workout('w', '2026-12-08', 1));
    await d.db
        .into(d.db.workoutExercises)
        .insert(WorkoutsCompanionFactory.entry('e', 'w', benchId, 0, 1));
    await d.db
        .into(d.db.sets)
        .insert(WorkoutsCompanionFactory.set('s', 'e', 0, 41.25, 12, 1));
  });
  tearDown(() => d.close());
  Future<ExerciseProgress> progress() => d.stats
      .watchExerciseProgress(
        exerciseId: benchId,
        period: StatsPeriod.all,
        metric: ExerciseMetric.maxWeight,
        today: today,
      )
      .first;

  test('로컬 완료 기록에서 근거와 스트릭 계산, 완료 취소 후 제거', () async {
    expect(
      (await d.stats.watchCurrentStreak(today: today).first).streakDays,
      1,
    );
    expect(
      (await progress()).estimatedOneRepMax?.valueKg,
      closeTo(57.75, 0.00001),
    );
    await (d.db.update(d.db.sets)..where((s) => s.id.equals('s'))).write(
      const SetsCompanion(isCompleted: Value(false)),
    );
    expect(
      (await d.stats.watchCurrentStreak(today: today).first).hasAnyWorkout,
      false,
    );
    expect((await progress()).estimatedOneRepMax, isNull);
  });
  for (final table in ['workout', 'entry', 'set', 'exercise']) {
    test('$table 삭제와 복구가 통계에 반영', () async {
      Future<void> mark(int? deleted) async {
        switch (table) {
          case 'workout':
            await d.db
                .update(d.db.workouts)
                .write(WorkoutsCompanion(deletedAtMs: Value(deleted)));
          case 'entry':
            await d.db
                .update(d.db.workoutExercises)
                .write(WorkoutExercisesCompanion(deletedAtMs: Value(deleted)));
          case 'set':
            await d.db
                .update(d.db.sets)
                .write(SetsCompanion(deletedAtMs: Value(deleted)));
          case 'exercise':
            await (d.db.update(d.db.exercises)
                  ..where((e) => e.id.equals(benchId)))
                .write(ExercisesCompanion(deletedAtMs: Value(deleted)));
        }
      }

      await mark(2);
      expect(
        (await d.stats.watchCurrentStreak(today: today).first).streakDays,
        0,
      );
      if (table != 'exercise') {
        expect((await progress()).estimatedOneRepMax, isNull);
      }
      await mark(null);
      expect(
        (await d.stats.watchCurrentStreak(today: today).first).streakDays,
        1,
      );
      expect((await progress()).estimatedOneRepMax, isNotNull);
    });
  }
  test('구독 중 완료 취소·복구 알림, 숨김과 dirty는 제외 조건 아님', () async {
    await (d.db.update(d.db.exercises)..where((e) => e.id.equals(benchId)))
        .write(const ExercisesCompanion(isHidden: Value(true)));
    await d.db
        .update(d.db.sets)
        .write(const SetsCompanion(isDirty: Value(true)));
    final values = <int>[];
    final sub = d.stats
        .watchCurrentStreak(today: today)
        .listen((v) => values.add(v.streakDays));
    Future<void> waitFor(int count) async {
      for (var i = 0; i < 100 && values.length < count; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(values.length, greaterThanOrEqualTo(count));
    }

    await waitFor(1);
    expect((await progress()).estimatedOneRepMax, isNotNull);
    await d.db
        .update(d.db.sets)
        .write(const SetsCompanion(isCompleted: Value(false)));
    await waitFor(2);
    await d.db
        .update(d.db.sets)
        .write(const SetsCompanion(isCompleted: Value(true)));
    await waitFor(3);
    expect(values, [1, 0, 1]);
    await sub.cancel();
  });
}
