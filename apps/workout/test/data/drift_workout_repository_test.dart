import 'package:app_core/app_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import 'companions_factory.dart';
import 'test_helpers.dart';

void main() {
  late Device d;
  final today = DateTime(2026, 11, 2);
  final yesterday = DateTime(2026, 11, 1);

  setUp(() => d = Device(userId: 'user-1'));
  tearDown(() => d.close());

  Future<WorkoutDay> dayOf(DateTime date) async =>
      (await d.workouts.getDay(date))!;

  test('addExercises: 선택 순서대로 뒤에 추가, workout id는 UUID v5', () async {
    await d.workouts.addExercises(today, [squatId, benchId]);
    await d.workouts.addExercises(today, [pullupId]);
    final day = await dayOf(today);
    expect(day.id, workoutIdFor('user-1', today));
    expect(day.entries.map((e) => e.exercise.id), [squatId, benchId, pullupId]);
    expect(day.entries.map((e) => e.position), [0, 1, 2]);
  });

  test('미래 날짜는 거부', () async {
    final tomorrow = DateTime(2026, 11, 3);
    await expectLater(
      d.workouts.addExercises(tomorrow, [benchId]),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '미래 날짜는 기록할 수 없어요',
        ),
      ),
    );
    await expectLater(
      d.workouts.updateMemo(tomorrow, '메모'),
      throwsA(isA<ValidationException>()),
    );
    await d.workouts.addExercises(yesterday, [benchId]);
    await expectLater(
      d.workouts.importWorkout(sourceDate: yesterday, targetDate: tomorrow),
      throwsA(isA<ValidationException>()),
    );
  });

  test('addSet: 첫 세트는 빈 칸, 이후는 마지막 세트 값 복사(완료 꺼짐)', () async {
    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    final first = await d.workouts.addSet(weId);
    expect(
      (first.weightKg, first.reps, first.isCompleted),
      (null, null, false),
    );
    await d.workouts.updateSet(first.id, weightKg: 42.5, reps: 10);
    await d.workouts.setCompleted(first.id, completed: true);
    final second = await d.workouts.addSet(weId);
    expect(
      (second.weightKg, second.reps, second.isCompleted, second.position),
      (42.5, 10, false, 1),
    );
  });

  test('updateSet·setCompleted 검증', () async {
    await d.workouts.addExercises(today, [benchId, pullupId]);
    final entries = (await dayOf(today)).entries;
    final set = await d.workouts.addSet(entries[0].id);

    await expectLater(
      d.workouts.setCompleted(set.id, completed: true),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '무게와 횟수를 먼저 입력해 주세요',
        ),
      ),
    );
    await expectLater(
      d.workouts.updateSet(set.id, weightKg: 42.3, reps: 10),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          SetRules.weightErrorMessage,
        ),
      ),
    );
    await expectLater(
      d.workouts.updateSet(set.id, weightKg: 40, reps: 1000),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          SetRules.repsErrorMessage,
        ),
      ),
    );

    await d.workouts.updateSet(set.id, weightKg: 40, reps: 10);
    await d.workouts.setCompleted(set.id, completed: true);
    expect((await dayOf(today)).entries[0].sets.single.isCompleted, isTrue);

    // 값을 비우면 완료도 해제
    await d.workouts.updateSet(set.id, weightKg: null, reps: 10);
    final cleared = (await dayOf(today)).entries[0].sets.single;
    expect((cleared.weightKg, cleared.isCompleted), (null, false));

    // 횟수만 종목: 무게는 항상 null, 횟수만 있으면 완료 가능
    final pullSet = await d.workouts.addSet(entries[1].id);
    await d.workouts.updateSet(pullSet.id, weightKg: 10, reps: 12);
    await d.workouts.setCompleted(pullSet.id, completed: true);
    final saved = (await dayOf(today)).entries[1].sets.single;
    expect((saved.weightKg, saved.reps, saved.isCompleted), (null, 12, true));
  });

  test('removeLastSet + restoreSet (실행 취소)', () async {
    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    await d.workouts.addSet(weId);
    final second = await d.workouts.addSet(weId);
    final removed = await d.workouts.removeLastSet(weId);
    expect(removed?.id, second.id);
    expect((await dayOf(today)).entries.single.sets, hasLength(1));
    await d.workouts.restoreSet(second.id);
    expect(
      (await dayOf(today)).entries.single.sets.map((s) => s.id).last,
      second.id,
    );
    await d.workouts.removeLastSet(weId);
    await d.workouts.removeLastSet(weId);
    expect(await d.workouts.removeLastSet(weId), isNull);
  });

  test('moveExercise는 순서를 저장하고 범위 밖은 무시', () async {
    await d.workouts.addExercises(today, [benchId, squatId, pullupId]);
    final ids = (await dayOf(today)).entries.map((e) => e.id).toList();
    await d.workouts.moveExercise(ids[2], -1);
    expect((await dayOf(today)).entries.map((e) => e.exercise.id), [
      benchId,
      pullupId,
      squatId,
    ]);
    await d.workouts.moveExercise(ids[0], -1); // 맨 위에서 위로: 무시
    await d.workouts.moveExercise(ids[1], 1); // squat 맨 아래에서 아래로: 무시
    expect((await dayOf(today)).entries.map((e) => e.exercise.id), [
      benchId,
      pullupId,
      squatId,
    ]);
    await d.workouts.moveExercise(ids[0], 1);
    expect((await dayOf(today)).entries.map((e) => e.exercise.id), [
      pullupId,
      benchId,
      squatId,
    ]);
  });

  test('removeExercise는 종목과 세트를 소프트 삭제', () async {
    await d.workouts.addExercises(today, [benchId, squatId]);
    final weId = (await dayOf(today)).entries.first.id;
    await d.workouts.addSet(weId);
    await d.workouts.removeExercise(weId);
    expect((await dayOf(today)).entries.map((e) => e.exercise.id), [squatId]);
    final rawSets = await d.db.select(d.db.sets).get();
    expect(rawSets.single.deletedAtMs, isNotNull);
    expect(rawSets.single.isDirty, isTrue);
  });

  Future<void> recordDay(
    DateTime date,
    String exerciseId,
    List<(double?, int, bool)> sets,
  ) async {
    await d.workouts.addExercises(date, [exerciseId]);
    final entry = (await dayOf(date)).entries.last;
    for (final (kg, reps, done) in sets) {
      final s = await d.workouts.addSet(entry.id);
      await d.workouts.updateSet(s.id, weightKg: kg, reps: reps);
      if (done) await d.workouts.setCompleted(s.id, completed: true);
    }
  }

  test('importWorkout: 뒤에 덧붙임, 완료 꺼짐, 원본 불변, 메모 미복사', () async {
    await recordDay(yesterday, benchId, [(40, 10, true), (45, 8, false)]);
    await d.workouts.updateMemo(yesterday, '어제 메모');
    await d.workouts.addExercises(today, [squatId]);

    await d.workouts.importWorkout(sourceDate: yesterday, targetDate: today);

    final target = await dayOf(today);
    expect(target.entries.map((e) => e.exercise.id), [squatId, benchId]);
    final copied = target.entries[1].sets;
    expect(copied.map((s) => (s.weightKg, s.reps, s.isCompleted)), [
      (40.0, 10, false),
      (45.0, 8, false),
    ]);
    expect(target.memo, isNull);

    final source = await dayOf(yesterday);
    expect(source.memo, '어제 메모');
    expect(source.entries.single.sets.map((s) => s.isCompleted), [true, false]);
    expect(
      copied
          .map((s) => s.id)
          .toSet()
          .intersection(source.entries.single.sets.map((s) => s.id).toSet()),
      isEmpty,
    );
  });

  test('appendPreviousSets: 이 날짜 이전 완료 세트만 무게·횟수 복사', () async {
    await recordDay(DateTime(2026, 10, 28), benchId, [(50, 5, true)]);
    await recordDay(DateTime(2026, 10, 30), benchId, [
      (40, 10, true),
      (42.5, 8, true),
      (45, 6, false),
    ]);
    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    await d.workouts.addSet(weId);
    await d.workouts.appendPreviousSets(weId);
    final sets = (await dayOf(today)).entries.single.sets;
    expect(sets.map((s) => (s.weightKg, s.reps, s.isCompleted)), [
      (null, null, false),
      (40.0, 10, false),
      (42.5, 8, false),
    ]);

    // 지난 기록 없으면 아무것도 안 함
    await d.workouts.addExercises(today, [squatId]);
    final squatWe = (await dayOf(today)).entries.last.id;
    await d.workouts.appendPreviousSets(squatWe);
    expect((await dayOf(today)).entries.last.sets, isEmpty);
  });

  test('watchPreviousRecord는 "이 날짜 이전"의 마지막 완료 기록', () async {
    await recordDay(DateTime(2026, 10, 28), benchId, [(50, 5, true)]);
    await recordDay(DateTime(2026, 10, 30), benchId, [
      (55, 5, false),
    ]); // 완료 없음 → 건너뜀
    await recordDay(today, benchId, [(60, 5, true)]);
    final prev = await d.workouts
        .watchPreviousRecord(exerciseId: benchId, before: today)
        .first;
    expect(prev?.date, DateTime(2026, 10, 28));
    expect(prev?.sets.single.weightKg, 50);
    expect(
      await d.workouts
          .watchPreviousRecord(
            exerciseId: benchId,
            before: DateTime(2026, 10, 28),
          )
          .first,
      isNull,
    );
    expect(
      await d.workouts
          .watchPreviousRecord(exerciseId: squatId, before: today)
          .first,
      isNull,
    );
  });

  test('watchWorkoutDates: 완료 세트 있는 날만, discardIfEmpty 후 점 없음', () async {
    await recordDay(DateTime(2026, 10, 30), benchId, [(40, 10, true)]);
    await recordDay(DateTime(2026, 10, 31), benchId, [(40, 10, false)]);
    await d.workouts.updateMemo(yesterday, '메모만');
    final range = (from: DateTime(2026, 10, 26), to: DateTime(2026, 11, 8));
    expect(
      await d.workouts.watchWorkoutDates(from: range.from, to: range.to).first,
      {DateTime(2026, 10, 30)},
    );

    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    final s = await d.workouts.addSet(weId);
    await d.workouts.updateSet(s.id, weightKg: 40, reps: 10);
    await d.workouts.setCompleted(s.id, completed: true);
    expect(
      await d.workouts.watchWorkoutDates(from: range.from, to: range.to).first,
      contains(today),
    );

    await d.workouts.removeExercise(weId);
    await d.workouts.discardIfEmpty(today);
    await d.workouts.discardIfEmpty(yesterday); // 메모만 있어도 삭제
    expect(await d.workouts.getDay(today), isNull);
    expect(await d.workouts.getDay(yesterday), isNull);
    expect(
      await d.workouts.watchWorkoutDates(from: range.from, to: range.to).first,
      {DateTime(2026, 10, 30)},
    );
  });

  test('watchDay는 변경 때 새 값을 낸다', () async {
    final stream = d.workouts.watchDay(today);
    expect(await stream.first, isNull);
    final expectation = expectLater(
      stream.map((day) => day?.entries.length),
      emitsThrough(1),
    );
    await d.workouts.addExercises(today, [benchId]);
    await expectation;
  });

  test('deleteDay는 자식까지 소프트 삭제', () async {
    await recordDay(today, benchId, [(40, 10, true)]);
    await d.workouts.deleteDay(today);
    expect(await d.workouts.getDay(today), isNull);
    expect(await d.workouts.watchSummary(today).first, isNull);
    final we = await d.db.select(d.db.workoutExercises).get();
    final sets = await d.db.select(d.db.sets).get();
    final w = await d.db.select(d.db.workouts).get();
    expect([
      ...we.map((r) => r.deletedAtMs),
      ...sets.map((r) => r.deletedAtMs),
      ...w.map((r) => r.deletedAtMs),
    ], everyElement(isNotNull));
    // 다시 추가하면 같은 workout(id)이 되살아난다
    await d.workouts.addExercises(today, [squatId]);
    final day = await dayOf(today);
    expect(day.id, workoutIdFor('user-1', today));
    expect(day.entries.map((e) => e.exercise.id), [squatId]);
  });

  test('updateMemo: 1000자 제한, 빈 문자열은 null', () async {
    await d.workouts.addExercises(today, [benchId]);
    await expectLater(
      d.workouts.updateMemo(today, 'a' * 1001),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '메모는 1,000자까지 쓸 수 있어요',
        ),
      ),
    );
    await d.workouts.updateMemo(today, 'a' * 1000);
    expect((await dayOf(today)).memo, hasLength(1000));
    await d.workouts.updateMemo(today, '');
    expect((await dayOf(today)).memo, isNull);
  });

  test('메모의 NUL(U+0000)은 저장 전에 지운다', () async {
    await d.workouts.addExercises(today, [benchId]);
    await d.workouts.updateMemo(today, '좋\u0000았다\u0000');
    expect((await dayOf(today)).memo, '좋았다');
    await d.workouts.updateMemo(today, '\u0000');
    expect((await dayOf(today)).memo, isNull);
  });

  test('summary·month summaries·pastWorkouts', () async {
    await recordDay(DateTime(2026, 10, 5), benchId, [(40, 10, true)]);
    await recordDay(DateTime(2026, 10, 20), squatId, [(100, 5, true)]);
    await d.workouts.updateMemo(DateTime(2026, 10, 25), '종목 없는 날');
    await recordDay(yesterday, benchId, [(40, 10, true), (40, 10, true)]);

    final sum = await d.workouts.watchSummary(yesterday).first;
    expect(
      (sum?.exerciseCount, sum?.completedSetCount, sum?.totalVolumeKg),
      (1, 2, 800.0),
    );

    final oct = await d.workouts
        .watchMonthSummaries(DateTime(2026, 10, 15))
        .first;
    expect(oct.map((s) => s.date), [
      DateTime(2026, 10, 20),
      DateTime(2026, 10, 5),
    ]);

    final page1 = await d.workouts.pastWorkouts(before: today, limit: 2);
    expect(page1.map((s) => s.date), [yesterday, DateTime(2026, 10, 20)]);
    final page2 = await d.workouts.pastWorkouts(
      before: page1.last.date,
      limit: 2,
    );
    expect(page2.map((s) => s.date), [DateTime(2026, 10, 5)]);
  });

  test('모든 쓰기는 is_dirty=true + 부모 workout 터치 + 동기화 예약', () async {
    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    final before = (await d.db.select(d.db.workouts).getSingle()).updatedAtMs;
    final changesBefore = d.changes;
    d.tick();
    final s = await d.workouts.addSet(weId);
    final workout = await d.db.select(d.db.workouts).getSingle();
    expect(workout.updatedAtMs, greaterThan(before));
    expect(workout.isDirty, isTrue);
    final setRow = await d.db.select(d.db.sets).getSingle();
    expect(setRow.id, s.id);
    expect(setRow.isDirty, isTrue);
    expect(
      (await d.db.select(d.db.workoutExercises).getSingle()).isDirty,
      isTrue,
    );
    expect(d.changes, changesBefore + 1);
  });

  test('updated_at은 시계가 멈춰 있어도 매번 증가한다', () async {
    await d.workouts.addExercises(today, [benchId]);
    final weId = (await dayOf(today)).entries.single.id;
    final s = await d.workouts.addSet(weId);
    final t1 = (await d.db.select(d.db.sets).getSingle()).updatedAtMs;
    await d.workouts.updateSet(s.id, weightKg: 40, reps: 10);
    final t2 = (await d.db.select(d.db.sets).getSingle()).updatedAtMs;
    expect(t2, greaterThan(t1));
  });

  test('로그인 안 했으면 쓰기는 UnauthorizedException', () async {
    d.userId = null;
    await expectLater(
      d.workouts.addExercises(today, [benchId]),
      throwsA(isA<UnauthorizedException>()),
    );
  });

  test('1년치(250일×6종목×4세트) 시드 후 월 요약·통계 1초 이내', () async {
    await _seedYear(d);
    final sw = Stopwatch()..start();
    final month = await d.workouts
        .watchMonthSummaries(DateTime(2026, 10, 1))
        .first;
    final week = await d.stats.watchWeekStats(today).first;
    final counts = await d.stats.watchWeeklyCounts(endingWeekOf: today).first;
    final streak = await d.stats.watchCurrentStreak(today: today).first;
    final list = await d.stats.watchExerciseStatsList().first;
    final progress = await d.stats
        .watchExerciseProgress(
          exerciseId: benchId,
          period: StatsPeriod.all,
          metric: ExerciseMetric.maxWeight,
          today: today,
        )
        .first;
    sw.stop();
    expect(month, isNotEmpty);
    expect(week.previousWeekVolumeKg, greaterThan(0));
    expect(counts, hasLength(8));
    expect(streak.hasAnyWorkout, isTrue);
    expect(list, hasLength(6));
    expect(progress.points.length, greaterThan(100));
    expect(progress.estimatedOneRepMax, isNotNull);
    expect(
      sw.elapsed,
      lessThan(const Duration(seconds: 1)),
      reason: '${sw.elapsedMilliseconds}ms',
    );
  });
}

/// 오늘 이전 250일에 6종목×4세트(완료)를 DB에 직접 넣는다.
Future<void> _seedYear(Device d) async {
  final ids = [
    benchId,
    inclineBenchId,
    deadliftId,
    squatId,
    latPulldownId,
    pullupId,
  ];
  final ts = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;
  await d.db.batch((b) {
    var day = DateTime(2026, 11, 1);
    for (var n = 0; n < 250; n++) {
      final key = DateUtil.toDateKey(day);
      final wid = 'w-$key';
      b.insert(d.db.workouts, WorkoutsCompanionFactory.workout(wid, key, ts));
      for (var e = 0; e < ids.length; e++) {
        final weId = '$wid-$e';
        b.insert(
          d.db.workoutExercises,
          WorkoutsCompanionFactory.entry(weId, wid, ids[e], e, ts),
        );
        for (var s = 0; s < 4; s++) {
          b.insert(
            d.db.sets,
            WorkoutsCompanionFactory.set(
              '$weId-$s',
              weId,
              s,
              ids[e] == pullupId ? null : 40.0 + (n % 10),
              10,
              ts,
            ),
          );
        }
      }
      day = DateUtil.addDays(day, n.isEven ? -1 : -2);
    }
  });
}
