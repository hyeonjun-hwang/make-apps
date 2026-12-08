import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/domain.dart';
import '../local/workout_database.dart';
import 'local_reader.dart';

/// 폰 DB(drift)에 저장하는 [WorkoutRepository].
///
/// 모든 쓰기는 하나의 트랜잭션에서: 행 저장(`is_dirty=true`) + 부모 workout
/// "터치"(updated_at 갱신, deleted_at 해제) → 끝나면 [onChanged](동기화 예약).
class DriftWorkoutRepository implements WorkoutRepository {
  DriftWorkoutRepository({
    required WorkoutDatabase db,
    required Clock clock,
    required this.currentUserId,
    void Function()? onChanged,
  }) : _db = db,
       _r = LocalReader(db, clock),
       _onChanged = onChanged ?? _noop;

  static void _noop() {}
  static const _uuid = Uuid();

  final WorkoutDatabase _db;
  final LocalReader _r;

  /// 로그인 사용자 id(workout id 계산용). 로그인 안 했으면 null.
  final String? Function() currentUserId;
  final void Function() _onChanged;

  // ───────────────────────── 읽기

  @override
  Stream<WorkoutDay?> watchDay(DateTime date) =>
      _r.watch(() => _r.loadDay(DateUtil.dateOnly(date)));

  @override
  Stream<WorkoutSummary?> watchSummary(DateTime date) => _r.watch(() async {
    final day = await _r.loadDay(DateUtil.dateOnly(date));
    if (day == null || day.entries.isEmpty) return null;
    return WorkoutSummary.fromDay(day);
  });

  @override
  Stream<Set<DateTime>> watchWorkoutDates({
    required DateTime from,
    required DateTime to,
  }) => _r.watch(() async {
    final days = await _r.loadDays(
      fromKey: DateUtil.toDateKey(from),
      toKey: DateUtil.toDateKey(to),
    );
    return Set.unmodifiable({
      for (final d in days)
        if (d.entries.any((e) => e.completedSetCount > 0)) d.date,
    });
  });

  @override
  Stream<List<WorkoutSummary>> watchMonthSummaries(DateTime anyDayInMonth) =>
      _r.watch(() async {
        final start = DateUtil.startOfMonth(anyDayInMonth);
        final end = DateTime(start.year, start.month + 1, 0);
        final days = await _r.loadDays(
          fromKey: DateUtil.toDateKey(start),
          toKey: DateUtil.toDateKey(end),
          requireEntries: true,
        );
        return List.unmodifiable(days.reversed.map(WorkoutSummary.fromDay));
      });

  @override
  Stream<PreviousExerciseRecord?> watchPreviousRecord({
    required String exerciseId,
    required DateTime before,
  }) =>
      _r.watch(() => _r.previousRecord(exerciseId, DateUtil.toDateKey(before)));

  @override
  Future<List<WorkoutSummary>> pastWorkouts({
    required DateTime before,
    int limit = 20,
  }) async {
    final days = await _r.loadDays(
      beforeKey: DateUtil.toDateKey(before),
      requireEntries: true,
      limitNewest: limit,
    );
    return List.unmodifiable(days.reversed.map(WorkoutSummary.fromDay));
  }

  @override
  Future<WorkoutDay?> getDay(DateTime date) =>
      _r.loadDay(DateUtil.dateOnly(date));

  // ───────────────────────── 쓰기

  @override
  Future<void> addExercises(DateTime date, List<String> exerciseIds) =>
      _write(() async {
        _checkNotFuture(date);
        final workout = await _ensureWorkout(date);
        var position = await _nextEntryPosition(workout.id);
        for (final exerciseId in exerciseIds) {
          await _insertEntry(workout.id, exerciseId, position++);
        }
      });

  @override
  Future<void> removeExercise(String workoutExerciseId) => _write(() async {
    final we = await _entry(workoutExerciseId);
    if (we == null) return;
    final now = _r.nowMs();
    await _softDeleteEntry(we, now);
    await _touchWorkout(we.workoutId);
  });

  @override
  Future<void> moveExercise(String workoutExerciseId, int delta) =>
      _write(() async {
        final we = await _entry(workoutExerciseId);
        if (we == null) return;
        final siblings = await _entries(we.workoutId);
        final index = siblings.indexWhere((e) => e.id == we.id);
        final target = index + delta;
        if (index < 0 || target < 0 || target >= siblings.length) return;
        final moved = siblings.removeAt(index);
        siblings.insert(target, moved);
        for (var i = 0; i < siblings.length; i++) {
          final s = siblings[i];
          if (s.position == i) continue;
          await (_db.update(
            _db.workoutExercises,
          )..where((t) => t.id.equals(s.id))).write(
            WorkoutExercisesCompanion(
              position: Value(i),
              updatedAtMs: Value(_r.nextUpdatedAt(s.updatedAtMs)),
              isDirty: const Value(true),
              syncRejected: const Value(false),
            ),
          );
        }
        await _touchWorkout(we.workoutId);
      });

  @override
  Future<WorkoutSet> addSet(String workoutExerciseId) => _write(() async {
    final we = await _requireEntry(workoutExerciseId);
    final type = await _recordTypeOf(we.exerciseId);
    final sets = await _sets(we.id);
    final last = sets.isEmpty ? null : sets.last;
    final row = await _insertSet(
      we.id,
      position: last == null ? 0 : last.position + 1,
      weightKg: type == RecordType.repsOnly ? null : last?.weightKg,
      reps: last?.reps,
    );
    await _touchWorkout(we.workoutId);
    return LocalReader.toSet(row);
  });

  @override
  Future<void> updateSet(
    String setId, {
    required double? weightKg,
    required int? reps,
  }) => _write(() async {
    if (weightKg != null && !SetRules.isValidWeight(weightKg)) {
      throw const ValidationException(SetRules.weightErrorMessage);
    }
    if (reps != null && !SetRules.isValidReps(reps)) {
      throw const ValidationException(SetRules.repsErrorMessage);
    }
    final set = await _requireSet(setId);
    final we = await _requireEntry(set.workoutExerciseId);
    final type = await _recordTypeOf(we.exerciseId);
    final weight = type == RecordType.repsOnly ? null : weightKg;
    final stillCompletable = SetRules.canComplete(
      type,
      weightKg: weight,
      reps: reps,
    );
    await _updateSetRow(
      set,
      SetsCompanion(
        weightKg: Value(weight),
        reps: Value(reps),
        isCompleted: Value(set.isCompleted && stillCompletable),
      ),
    );
    await _touchWorkout(we.workoutId);
  });

  @override
  Future<void> setCompleted(String setId, {required bool completed}) =>
      _write(() async {
        final set = await _requireSet(setId);
        final we = await _requireEntry(set.workoutExerciseId);
        if (completed) {
          final type = await _recordTypeOf(we.exerciseId);
          if (!SetRules.canComplete(
            type,
            weightKg: set.weightKg,
            reps: set.reps,
          )) {
            throw const ValidationException('무게와 횟수를 먼저 입력해 주세요');
          }
        }
        await _updateSetRow(set, SetsCompanion(isCompleted: Value(completed)));
        await _touchWorkout(we.workoutId);
      });

  @override
  Future<WorkoutSet?> removeLastSet(String workoutExerciseId) => _write(
    () async {
      final we = await _entry(workoutExerciseId);
      if (we == null) return null;
      final sets = await _sets(we.id);
      if (sets.isEmpty) return null;
      final last = sets.last;
      await _updateSetRow(last, SetsCompanion(deletedAtMs: Value(_r.nowMs())));
      await _touchWorkout(we.workoutId);
      return LocalReader.toSet(last);
    },
  );

  @override
  Future<void> restoreSet(String setId) => _write(() async {
    final set = await (_db.select(
      _db.sets,
    )..where((t) => t.id.equals(setId))).getSingleOrNull();
    if (set == null) return;
    await _updateSetRow(set, const SetsCompanion(deletedAtMs: Value(null)));
    final we = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.id.equals(set.workoutExerciseId))).getSingleOrNull();
    if (we != null) await _touchWorkout(we.workoutId);
  });

  @override
  Future<void> appendPreviousSets(String workoutExerciseId) => _write(() async {
    final we = await _requireEntry(workoutExerciseId);
    final workout = await (_db.select(
      _db.workouts,
    )..where((t) => t.id.equals(we.workoutId))).getSingle();
    final previous = await _r.previousRecord(
      we.exerciseId,
      workout.workoutDate,
    );
    if (previous == null || previous.sets.isEmpty) return;
    final type = await _recordTypeOf(we.exerciseId);
    final existing = await _sets(we.id);
    var position = existing.isEmpty ? 0 : existing.last.position + 1;
    for (final s in previous.sets) {
      await _insertSet(
        we.id,
        position: position++,
        weightKg: type == RecordType.repsOnly ? null : s.weightKg,
        reps: s.reps,
      );
    }
    await _touchWorkout(we.workoutId);
  });

  @override
  Future<void> importWorkout({
    required DateTime sourceDate,
    required DateTime targetDate,
  }) => _write(() async {
    _checkNotFuture(targetDate);
    final source = await _r.loadDay(DateUtil.dateOnly(sourceDate));
    if (source == null || source.entries.isEmpty) return;
    final target = await _ensureWorkout(targetDate);
    var position = await _nextEntryPosition(target.id);
    for (final entry in source.entries) {
      final we = await _insertEntry(target.id, entry.exercise.id, position++);
      for (final s in entry.sets) {
        await _insertSet(
          we.id,
          position: s.position,
          weightKg: entry.exercise.recordType == RecordType.repsOnly
              ? null
              : s.weightKg,
          reps: s.reps,
        );
      }
    }
  });

  @override
  Future<void> updateMemo(DateTime date, String memo) => _write(() async {
    _checkNotFuture(date);
    final cleaned = LocalReader.stripNul(memo);
    if (cleaned.length > 1000) {
      throw const ValidationException('메모는 1,000자까지 쓸 수 있어요');
    }
    final value = cleaned.trim().isEmpty ? null : cleaned;
    final existing = await _r.workoutRowOn(date);
    if (existing == null && value == null) return;
    final workout = existing ?? await _ensureWorkout(date);
    await (_db.update(
      _db.workouts,
    )..where((t) => t.id.equals(workout.id))).write(
      WorkoutsCompanion(
        memo: Value(value),
        updatedAtMs: Value(_r.nextUpdatedAt(workout.updatedAtMs)),
        deletedAtMs: const Value(null),
        isDirty: const Value(true),
        syncRejected: const Value(false),
      ),
    );
  });

  @override
  Future<void> deleteDay(DateTime date) => _write(() async {
    final workout = await _r.workoutRowOn(date);
    if (workout == null) return;
    final now = _r.nowMs();
    for (final we in await _entries(workout.id)) {
      await _softDeleteEntry(we, now);
    }
    await _softDeleteWorkout(workout, now);
  });

  @override
  Future<void> discardIfEmpty(DateTime date) => _write(() async {
    final workout = await _r.workoutRowOn(date);
    if (workout == null) return;
    if ((await _entries(workout.id)).isNotEmpty) return;
    await _softDeleteWorkout(workout, _r.nowMs());
  });

  // ───────────────────────── 내부 도우미

  Future<T> _write<T>(Future<T> Function() body) async {
    final result = await _db.transaction(body);
    _onChanged();
    return result;
  }

  void _checkNotFuture(DateTime date) {
    if (DateUtil.isAfterDay(date, _r.today())) {
      throw const ValidationException('미래 날짜는 기록할 수 없어요');
    }
  }

  /// 그날 workout(UUID v5)을 찾거나 만든다. 삭제돼 있었으면 되살린다.
  Future<WorkoutRow> _ensureWorkout(DateTime date) async {
    final userId = currentUserId();
    if (userId == null) throw const UnauthorizedException();
    final id = workoutIdFor(userId, date);
    final existing = await (_db.select(
      _db.workouts,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final now = _r.nowMs();
    if (existing == null) {
      final row = WorkoutsCompanion.insert(
        id: id,
        workoutDate: DateUtil.toDateKey(date),
        createdAtMs: now,
        updatedAtMs: now,
        isDirty: const Value(true),
      );
      await _db.into(_db.workouts).insert(row);
    } else {
      await (_db.update(_db.workouts)..where((t) => t.id.equals(id))).write(
        WorkoutsCompanion(
          updatedAtMs: Value(_r.nextUpdatedAt(existing.updatedAtMs)),
          deletedAtMs: const Value(null),
          isDirty: const Value(true),
          syncRejected: const Value(false),
        ),
      );
    }
    return (_db.select(
      _db.workouts,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  /// 부모 workout "터치": updated_at 갱신 + deleted_at 해제.
  Future<void> _touchWorkout(String workoutId) async {
    final w = await (_db.select(
      _db.workouts,
    )..where((t) => t.id.equals(workoutId))).getSingleOrNull();
    if (w == null) return;
    await (_db.update(
      _db.workouts,
    )..where((t) => t.id.equals(workoutId))).write(
      WorkoutsCompanion(
        updatedAtMs: Value(_r.nextUpdatedAt(w.updatedAtMs)),
        deletedAtMs: const Value(null),
        isDirty: const Value(true),
        syncRejected: const Value(false),
      ),
    );
  }

  Future<void> _softDeleteWorkout(WorkoutRow w, int now) =>
      (_db.update(_db.workouts)..where((t) => t.id.equals(w.id))).write(
        WorkoutsCompanion(
          deletedAtMs: Value(now),
          updatedAtMs: Value(_r.nextUpdatedAt(w.updatedAtMs)),
          isDirty: const Value(true),
          syncRejected: const Value(false),
        ),
      );

  Future<void> _softDeleteEntry(WorkoutExerciseRow we, int now) async {
    for (final s in await _sets(we.id)) {
      await _updateSetRow(s, SetsCompanion(deletedAtMs: Value(now)));
    }
    await (_db.update(
      _db.workoutExercises,
    )..where((t) => t.id.equals(we.id))).write(
      WorkoutExercisesCompanion(
        deletedAtMs: Value(now),
        updatedAtMs: Value(_r.nextUpdatedAt(we.updatedAtMs)),
        isDirty: const Value(true),
        syncRejected: const Value(false),
      ),
    );
  }

  Future<int> _nextEntryPosition(String workoutId) async {
    final entries = await _entries(workoutId);
    return entries.isEmpty ? 0 : entries.last.position + 1;
  }

  Future<WorkoutExerciseRow> _insertEntry(
    String workoutId,
    String exerciseId,
    int position,
  ) async {
    final now = _r.nowMs();
    final row = WorkoutExercisesCompanion.insert(
      id: _uuid.v4(),
      workoutId: workoutId,
      exerciseId: exerciseId,
      position: position,
      createdAtMs: now,
      updatedAtMs: now,
      isDirty: const Value(true),
    );
    return _db.into(_db.workoutExercises).insertReturning(row);
  }

  Future<SetRow> _insertSet(
    String workoutExerciseId, {
    required int position,
    double? weightKg,
    int? reps,
  }) {
    final now = _r.nowMs();
    return _db
        .into(_db.sets)
        .insertReturning(
          SetsCompanion.insert(
            id: _uuid.v4(),
            workoutExerciseId: workoutExerciseId,
            position: position,
            weightKg: Value(weightKg),
            reps: Value(reps),
            isCompleted: const Value(false),
            createdAtMs: now,
            updatedAtMs: now,
            isDirty: const Value(true),
          ),
        );
  }

  Future<void> _updateSetRow(SetRow set, SetsCompanion values) =>
      (_db.update(_db.sets)..where((t) => t.id.equals(set.id))).write(
        values.copyWith(
          updatedAtMs: Value(_r.nextUpdatedAt(set.updatedAtMs)),
          isDirty: const Value(true),
          syncRejected: const Value(false),
        ),
      );

  /// 삭제 안 된 종목 항목, position 순.
  Future<List<WorkoutExerciseRow>> _entries(String workoutId) =>
      (_db.select(_db.workoutExercises)
            ..where(
              (t) => t.workoutId.equals(workoutId) & t.deletedAtMs.isNull(),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

  /// 삭제 안 된 세트, position 순.
  Future<List<SetRow>> _sets(String workoutExerciseId) =>
      (_db.select(_db.sets)
            ..where(
              (t) =>
                  t.workoutExerciseId.equals(workoutExerciseId) &
                  t.deletedAtMs.isNull(),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

  Future<WorkoutExerciseRow?> _entry(String id) => (_db.select(
    _db.workoutExercises,
  )..where((t) => t.id.equals(id) & t.deletedAtMs.isNull())).getSingleOrNull();

  Future<WorkoutExerciseRow> _requireEntry(String id) async =>
      await _entry(id) ?? (throw const ValidationException('운동을 찾을 수 없어요'));

  Future<SetRow> _requireSet(String id) async =>
      await (_db.select(_db.sets)
            ..where((t) => t.id.equals(id) & t.deletedAtMs.isNull()))
          .getSingleOrNull() ??
      (throw const ValidationException('세트를 찾을 수 없어요'));

  Future<RecordType> _recordTypeOf(String exerciseId) async {
    final row = await (_db.select(
      _db.exercises,
    )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
    return row == null
        ? RecordType.weightReps
        : RecordType.fromWire(row.recordType);
  }
}
