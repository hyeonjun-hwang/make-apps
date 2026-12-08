import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/domain.dart';
import '../local/workout_database.dart';
import 'local_reader.dart';

/// 폰 DB(drift)에 저장하는 [ExerciseRepository].
class DriftExerciseRepository implements ExerciseRepository {
  DriftExerciseRepository({
    required WorkoutDatabase db,
    required Clock clock,
    void Function()? onChanged,
  }) : _db = db,
       _r = LocalReader(db, clock),
       _onChanged = onChanged ?? _noop;

  static void _noop() {}

  final WorkoutDatabase _db;
  final LocalReader _r;
  final void Function() _onChanged;

  @override
  Stream<List<Exercise>> watchPickerExercises() => _r.watch(() async {
    final all = await _r.exerciseMap();
    final visible = all.values.where((e) => !e.isHidden).toList();
    final lastUsed = await _lastUsedDates();
    visible.sort((a, b) {
      final da = lastUsed[a.id];
      final db = lastUsed[b.id];
      if (da != null && db != null) {
        final byDate = db.compareTo(da);
        if (byDate != 0) return byDate;
      } else if (da != null) {
        return -1;
      } else if (db != null) {
        return 1;
      }
      return a.name.compareTo(b.name);
    });
    return List.unmodifiable(visible);
  });

  @override
  Stream<List<Exercise>> watchCustomExercises() => _r.watch(() async {
    final all = await _r.exerciseMap();
    final custom = all.values.where((e) => e.isCustom).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(custom);
  });

  @override
  Future<bool> isNameTaken(String name, {String? excludeId}) async {
    final target = normalizeExerciseName(LocalReader.stripNul(name));
    final all = await _r.exerciseMap();
    return all.values.any(
      (e) => e.id != excludeId && normalizeExerciseName(e.name) == target,
    );
  }

  @override
  Future<Exercise> createCustom({
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  }) async {
    final trimmed = await _validateName(name);
    final now = _r.nowMs();
    final row = await _db
        .into(_db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: const Uuid().v4(),
            name: trimmed,
            bodyPart: bodyPart.wire,
            recordType: recordType.wire,
            isCustom: const Value(true),
            createdAtMs: now,
            updatedAtMs: now,
            isDirty: const Value(true),
          ),
        );
    _onChanged();
    return LocalReader.toExercise(row);
  }

  @override
  Future<void> updateCustom({
    required String id,
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  }) async {
    await _db.transaction(() async {
      final row = await _requireCustom(id);
      final trimmed = await _validateName(name, excludeId: id);
      if (row.recordType != recordType.wire && await hasRecords(id)) {
        throw const ValidationException('이미 기록이 있어서 기록 방식을 바꿀 수 없어요');
      }
      await (_db.update(_db.exercises)..where((t) => t.id.equals(id))).write(
        ExercisesCompanion(
          name: Value(trimmed),
          bodyPart: Value(bodyPart.wire),
          recordType: Value(recordType.wire),
          updatedAtMs: Value(_r.nextUpdatedAt(row.updatedAtMs)),
          isDirty: const Value(true),
          syncRejected: const Value(false),
        ),
      );
    });
    _onChanged();
  }

  @override
  Future<void> setHidden(String id, {required bool hidden}) async {
    await _db.transaction(() async {
      final row = await _requireCustom(id);
      if (row.isHidden == hidden) return;
      await (_db.update(_db.exercises)..where((t) => t.id.equals(id))).write(
        ExercisesCompanion(
          isHidden: Value(hidden),
          updatedAtMs: Value(_r.nextUpdatedAt(row.updatedAtMs)),
          isDirty: const Value(true),
          syncRejected: const Value(false),
        ),
      );
    });
    _onChanged();
  }

  @override
  Future<bool> hasRecords(String exerciseId) async {
    final row =
        await (_db.select(_db.workoutExercises)
              ..where(
                (t) => t.exerciseId.equals(exerciseId) & t.deletedAtMs.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  Future<String> _validateName(String name, {String? excludeId}) async {
    final trimmed = LocalReader.stripNul(name).trim();
    final length = trimmed.runes.length;
    if (length < 1 || length > 30) {
      throw const ValidationException('이름은 1~30자로 입력해 주세요');
    }
    if (await isNameTaken(trimmed, excludeId: excludeId)) {
      throw const ValidationException('이미 있는 운동이에요');
    }
    return trimmed;
  }

  Future<ExerciseRow> _requireCustom(String id) async {
    final row =
        await (_db.select(_db.exercises)
              ..where((t) => t.id.equals(id) & t.deletedAtMs.isNull()))
            .getSingleOrNull();
    if (row == null || !row.isCustom) {
      throw const ValidationException('기본 운동은 바꿀 수 없어요');
    }
    return row;
  }

  /// 종목별 마지막으로 쓴 날짜(`YYYY-MM-DD`, 삭제 안 된 기록 기준).
  Future<Map<String, String>> _lastUsedDates() async {
    final rows = await _db
        .customSelect(
          'SELECT we.exercise_id AS id, MAX(w.workout_date) AS d '
          'FROM workout_exercises we JOIN workouts w ON w.id = we.workout_id '
          'WHERE we.deleted_at_ms IS NULL AND w.deleted_at_ms IS NULL '
          'GROUP BY we.exercise_id',
          readsFrom: {_db.workoutExercises, _db.workouts},
        )
        .get();
    return {for (final r in rows) r.read<String>('id'): r.read<String>('d')};
  }
}
