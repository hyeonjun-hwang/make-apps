import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:workout/domain/domain.dart';

import 'watch.dart';

class _Entry {
  _Entry(this.id, this.exercise);

  final String id;
  final Exercise exercise;
  final List<WorkoutSet> sets = [];
}

class _Day {
  _Day(this.date);

  final DateTime date;
  String? memo;
  final List<_Entry> entries = [];
}

/// 메모리 가짜 운동 기록. 실제처럼 동작하고, 쓰기 호출을 [calls]에 남긴다.
class FakeWorkoutRepository implements WorkoutRepository {
  FakeWorkoutRepository({required this.lookupExercise, required this.today});

  final Exercise Function(String id) lookupExercise;
  final DateTime Function() today;

  final Map<DateTime, _Day> _days = {};
  final Map<String, WorkoutSet> _deletedSets = {};
  final Map<String, String> _deletedSetOwner = {};
  final _changes = StreamController<void>.broadcast();
  final calls = <String>[];
  final pastWorkoutsCalls = <DateTime>[];
  int _seq = 0;

  String _id(String prefix) => '$prefix-${++_seq}';
  static String _key(DateTime d) => DateUtil.toDateKey(d);
  void _changed() => _changes.add(null);

  // ── 테스트 준비용

  /// [date]에 종목 하나와 세트를 넣는다. 만든 workout_exercise id를 돌려준다.
  String seedEntry(
    DateTime date,
    Exercise exercise, [
    List<({double? kg, int? reps, bool done})> sets = const [],
  ]) {
    final day = _days.putIfAbsent(
      DateUtil.dateOnly(date),
      () => _Day(DateUtil.dateOnly(date)),
    );
    final entry = _Entry(_id('we'), exercise);
    for (final s in sets) {
      entry.sets.add(
        WorkoutSet(
          id: _id('set'),
          position: entry.sets.length,
          weightKg: s.kg,
          reps: s.reps,
          isCompleted: s.done,
        ),
      );
    }
    day.entries.add(entry);
    _changed();
    return entry.id;
  }

  void seedMemo(DateTime date, String memo) {
    _days.putIfAbsent(date, () => _Day(date)).memo = memo;
    _changed();
  }

  WorkoutDay? dayOf(DateTime date) => _toDay(_days[DateUtil.dateOnly(date)]);

  // ── 내부 변환

  WorkoutDay? _toDay(_Day? d) {
    if (d == null) return null;
    return WorkoutDay(
      id: 'w-${_key(d.date)}',
      date: d.date,
      memo: d.memo,
      entries: [
        for (final (i, e) in d.entries.indexed)
          WorkoutExerciseEntry(
            id: e.id,
            position: i,
            exercise: e.exercise,
            sets: [
              for (final (j, s) in e.sets.indexed)
                WorkoutSet(
                  id: s.id,
                  position: j,
                  weightKg: s.weightKg,
                  reps: s.reps,
                  isCompleted: s.isCompleted,
                ),
            ],
          ),
      ],
    );
  }

  WorkoutSummary? _summary(_Day? d) {
    if (d == null || d.entries.isEmpty) return null;
    return WorkoutSummary.fromDay(_toDay(d)!);
  }

  List<_Day> get _sortedDesc =>
      _days.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  ({_Day day, _Entry entry}) _findEntry(String id) {
    for (final d in _days.values) {
      for (final e in d.entries) {
        if (e.id == id) return (day: d, entry: e);
      }
    }
    throw StateError('no entry $id');
  }

  ({_Entry entry, int index}) _findSet(String id) {
    for (final d in _days.values) {
      for (final e in d.entries) {
        final i = e.sets.indexWhere((s) => s.id == id);
        if (i >= 0) return (entry: e, index: i);
      }
    }
    throw StateError('no set $id');
  }

  void _checkNotFuture(DateTime date) {
    if (DateUtil.isAfterDay(date, today())) {
      throw const ValidationException('미래 날짜는 기록할 수 없어요');
    }
  }

  // ── 읽기

  @override
  Stream<WorkoutDay?> watchDay(DateTime date) =>
      watchComputed(_changes.stream, () => _toDay(_days[date]));

  @override
  Stream<WorkoutSummary?> watchSummary(DateTime date) =>
      watchComputed(_changes.stream, () => _summary(_days[date]));

  @override
  Stream<Set<DateTime>> watchWorkoutDates({
    required DateTime from,
    required DateTime to,
  }) => watchComputed(_changes.stream, () {
    return {
      for (final d in _days.values)
        if (!d.date.isBefore(from) &&
            !d.date.isAfter(to) &&
            d.entries.any((e) => e.sets.any((s) => s.isCompleted)))
          d.date,
    };
  });

  @override
  Stream<List<WorkoutSummary>> watchMonthSummaries(DateTime anyDayInMonth) =>
      watchComputed(_changes.stream, () {
        return [
          for (final d in _sortedDesc)
            if (d.date.year == anyDayInMonth.year &&
                d.date.month == anyDayInMonth.month &&
                d.entries.isNotEmpty)
              _summary(d)!,
        ];
      });

  @override
  Stream<PreviousExerciseRecord?> watchPreviousRecord({
    required String exerciseId,
    required DateTime before,
  }) => watchComputed(_changes.stream, () {
    for (final d in _sortedDesc) {
      if (!d.date.isBefore(before)) continue;
      final sets = [
        for (final e in d.entries)
          if (e.exercise.id == exerciseId)
            ...e.sets.where((s) => s.isCompleted),
      ];
      if (sets.isNotEmpty) {
        return PreviousExerciseRecord(date: d.date, sets: sets);
      }
    }
    return null;
  });

  @override
  Future<List<WorkoutSummary>> pastWorkouts({
    required DateTime before,
    int limit = 20,
  }) async {
    pastWorkoutsCalls.add(before);
    return [
      for (final d in _sortedDesc)
        if (d.date.isBefore(before) && d.entries.isNotEmpty) _summary(d)!,
    ].take(limit).toList();
  }

  @override
  Future<WorkoutDay?> getDay(DateTime date) async => _toDay(_days[date]);

  // ── 쓰기

  @override
  Future<void> addExercises(DateTime date, List<String> exerciseIds) async {
    calls.add('addExercises ${_key(date)} ${exerciseIds.join(',')}');
    _checkNotFuture(date);
    final day = _days.putIfAbsent(date, () => _Day(date));
    for (final id in exerciseIds) {
      day.entries.add(_Entry(_id('we'), lookupExercise(id)));
    }
    _changed();
  }

  @override
  Future<void> removeExercise(String workoutExerciseId) async {
    calls.add('removeExercise $workoutExerciseId');
    final found = _findEntry(workoutExerciseId);
    found.day.entries.remove(found.entry);
    _changed();
  }

  @override
  Future<void> moveExercise(String workoutExerciseId, int delta) async {
    calls.add('moveExercise $workoutExerciseId $delta');
    final found = _findEntry(workoutExerciseId);
    final list = found.day.entries;
    final i = list.indexOf(found.entry);
    final j = i + delta;
    if (j < 0 || j >= list.length) return;
    list
      ..removeAt(i)
      ..insert(j, found.entry);
    _changed();
  }

  @override
  Future<WorkoutSet> addSet(String workoutExerciseId) async {
    calls.add('addSet $workoutExerciseId');
    final entry = _findEntry(workoutExerciseId).entry;
    final last = entry.sets.isEmpty ? null : entry.sets.last;
    final set = WorkoutSet(
      id: _id('set'),
      position: entry.sets.length,
      weightKg: last?.weightKg,
      reps: last?.reps,
    );
    entry.sets.add(set);
    _changed();
    return set;
  }

  @override
  Future<void> updateSet(
    String setId, {
    required double? weightKg,
    required int? reps,
  }) async {
    calls.add('updateSet $setId $weightKg $reps');
    if (weightKg != null && !SetRules.isValidWeight(weightKg)) {
      throw const ValidationException(SetRules.weightErrorMessage);
    }
    if (reps != null && !SetRules.isValidReps(reps)) {
      throw const ValidationException(SetRules.repsErrorMessage);
    }
    final found = _findSet(setId);
    final old = found.entry.sets[found.index];
    final canStay = SetRules.canComplete(
      found.entry.exercise.recordType,
      weightKg: weightKg,
      reps: reps,
    );
    found.entry.sets[found.index] = WorkoutSet(
      id: old.id,
      position: old.position,
      weightKg: weightKg,
      reps: reps,
      isCompleted: old.isCompleted && canStay,
    );
    _changed();
  }

  @override
  Future<void> setCompleted(String setId, {required bool completed}) async {
    calls.add('setCompleted $setId $completed');
    final found = _findSet(setId);
    final old = found.entry.sets[found.index];
    if (completed &&
        !SetRules.canComplete(
          found.entry.exercise.recordType,
          weightKg: old.weightKg,
          reps: old.reps,
        )) {
      throw const ValidationException('무게와 횟수를 먼저 입력해 주세요');
    }
    found.entry.sets[found.index] = WorkoutSet(
      id: old.id,
      position: old.position,
      weightKg: old.weightKg,
      reps: old.reps,
      isCompleted: completed,
    );
    _changed();
  }

  @override
  Future<WorkoutSet?> removeLastSet(String workoutExerciseId) async {
    calls.add('removeLastSet $workoutExerciseId');
    final entry = _findEntry(workoutExerciseId).entry;
    if (entry.sets.isEmpty) return null;
    final removed = entry.sets.removeLast();
    _deletedSets[removed.id] = removed;
    _deletedSetOwner[removed.id] = workoutExerciseId;
    _changed();
    return removed;
  }

  @override
  Future<void> restoreSet(String setId) async {
    calls.add('restoreSet $setId');
    final set = _deletedSets.remove(setId);
    final owner = _deletedSetOwner.remove(setId);
    if (set == null || owner == null) return;
    _findEntry(owner).entry.sets.add(set);
    _changed();
  }

  @override
  Future<void> appendPreviousSets(String workoutExerciseId) async {
    calls.add('appendPreviousSets $workoutExerciseId');
    final found = _findEntry(workoutExerciseId);
    for (final d in _sortedDesc) {
      if (!d.date.isBefore(found.day.date)) continue;
      final sets = [
        for (final e in d.entries)
          if (e.exercise.id == found.entry.exercise.id)
            ...e.sets.where((s) => s.isCompleted),
      ];
      if (sets.isEmpty) continue;
      for (final s in sets) {
        found.entry.sets.add(
          WorkoutSet(
            id: _id('set'),
            position: found.entry.sets.length,
            weightKg: s.weightKg,
            reps: s.reps,
          ),
        );
      }
      break;
    }
    _changed();
  }

  @override
  Future<void> importWorkout({
    required DateTime sourceDate,
    required DateTime targetDate,
  }) async {
    calls.add('importWorkout ${_key(sourceDate)} ${_key(targetDate)}');
    _checkNotFuture(targetDate);
    final source = _days[sourceDate];
    if (source == null) return;
    final target = _days.putIfAbsent(targetDate, () => _Day(targetDate));
    for (final e in source.entries) {
      final copy = _Entry(_id('we'), e.exercise);
      for (final s in e.sets) {
        copy.sets.add(
          WorkoutSet(
            id: _id('set'),
            position: copy.sets.length,
            weightKg: s.weightKg,
            reps: s.reps,
          ),
        );
      }
      target.entries.add(copy);
    }
    _changed();
  }

  @override
  Future<void> updateMemo(DateTime date, String memo) async {
    calls.add('updateMemo ${_key(date)} ${memo.length}');
    if (memo.length > 1000) {
      throw const ValidationException('메모는 1,000자까지 쓸 수 있어요');
    }
    _days.putIfAbsent(date, () => _Day(date)).memo = memo.isEmpty ? null : memo;
    _changed();
  }

  @override
  Future<void> deleteDay(DateTime date) async {
    calls.add('deleteDay ${_key(date)}');
    _days.remove(date);
    _changed();
  }

  @override
  Future<void> discardIfEmpty(DateTime date) async {
    calls.add('discardIfEmpty ${_key(date)}');
    final day = _days[date];
    if (day != null && day.entries.isEmpty) {
      _days.remove(date);
      _changed();
    }
  }
}
