import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/data/local/workout_database.dart';
import 'package:workout/domain/domain.dart';

import 'companions_factory.dart';
import 'test_helpers.dart';

void main() {
  late Device d;
  final today = DateTime(2026, 12, 8);
  setUp(() => d = Device(userId: 'qa', now: today));
  tearDown(() => d.close());

  Future<void> seed(int date, double kg, int reps) async {
    await d.db
        .into(d.db.workouts)
        .insert(
          WorkoutsCompanionFactory.workout(
            'w$date',
            '2026-12-${date.toString().padLeft(2, '0')}',
            1,
          ),
        );
    await d.db
        .into(d.db.workoutExercises)
        .insert(
          WorkoutsCompanionFactory.entry('e$date', 'w$date', benchId, 0, 1),
        );
    await d.db
        .into(d.db.sets)
        .insert(
          WorkoutsCompanionFactory.set('s$date', 'e$date', 0, kg, reps, 1),
        );
  }

  Future<int> streak() async =>
      (await d.stats.watchCurrentStreak(today: today).first).streakDays;

  for (final kind in ['set', 'entry', 'workout']) {
    test('S18/S19 $kind 삭제 후 공백 재계산과 복구', () async {
      for (final date in [6, 7, 8]) {
        await seed(date, 40, 10);
      }
      final date = kind == 'set' ? 8 : 7;
      Future<void> mark(int? deleted) async {
        switch (kind) {
          case 'set':
            await (d.db.update(d.db.sets)..where((s) => s.id.equals('s$date')))
                .write(SetsCompanion(deletedAtMs: Value(deleted)));
          case 'entry':
            await (d.db.update(d.db.workoutExercises)
                  ..where((e) => e.id.equals('e$date')))
                .write(WorkoutExercisesCompanion(deletedAtMs: Value(deleted)));
          case 'workout':
            await (d.db.update(d.db.workouts)
                  ..where((w) => w.id.equals('w$date')))
                .write(WorkoutsCompanion(deletedAtMs: Value(deleted)));
        }
      }

      expect(await streak(), 3);
      await mark(2);
      expect(await streak(), kind == 'set' ? 2 : 1);
      await mark(null);
      expect(await streak(), 3);
    });
  }

  test('R20/R22 구독 중 최대 후보 삭제→차순위→후보 없음→복구', () async {
    await seed(7, 40, 10);
    await seed(8, 50, 12);
    final values = <double?>[];
    final errors = <Object>[];
    final sub = d.stats
        .watchExerciseProgress(
          exerciseId: benchId,
          period: StatsPeriod.oneMonth,
          metric: ExerciseMetric.maxWeight,
          today: today,
        )
        .listen(
          (p) => values.add(p.estimatedOneRepMax?.valueKg),
          onError: errors.add,
        );
    addTearDown(sub.cancel);
    Future<void> waitFor(int count) async {
      for (var i = 0; i < 200 && values.length < count && errors.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(errors, isEmpty);
      expect(values.length, count);
    }

    await waitFor(1);
    expect(values.last, 70);
    await (d.db.update(d.db.sets)..where((s) => s.id.equals('s8'))).write(
      const SetsCompanion(deletedAtMs: Value(2)),
    );
    await waitFor(2);
    expect(values.last, closeTo(160 / 3, 0.000001));
    await (d.db.update(d.db.sets)..where((s) => s.id.equals('s7'))).write(
      const SetsCompanion(isCompleted: Value(false)),
    );
    await waitFor(3);
    expect(values.last, isNull);
    await (d.db.update(d.db.sets)..where((s) => s.id.equals('s8'))).write(
      const SetsCompanion(deletedAtMs: Value(null)),
    );
    await waitFor(4);
    expect(values.last, 70);
  });
}
