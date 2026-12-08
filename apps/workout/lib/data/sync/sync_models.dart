import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';

import '../local/workout_database.dart';

/// 동기화 JSON(§3 계약, snake_case)에 쓰는 테이블 이름.
abstract final class SyncTables {
  static const exercises = 'exercises';
  static const workouts = 'workouts';
  static const workoutExercises = 'workout_exercises';
  static const sets = 'sets';
  static const all = [exercises, workouts, workoutExercises, sets];
}

typedef JsonRow = Map<String, Object?>;

/// push 요청 본문.
class PushPayload {
  const PushPayload({
    this.exercises = const [],
    this.workouts = const [],
    this.workoutExercises = const [],
    this.sets = const [],
  });

  factory PushPayload.fromJson(Map<String, Object?> json) => PushPayload(
    exercises: _rows(json[SyncTables.exercises]),
    workouts: _rows(json[SyncTables.workouts]),
    workoutExercises: _rows(json[SyncTables.workoutExercises]),
    sets: _rows(json[SyncTables.sets]),
  );

  final List<JsonRow> exercises;
  final List<JsonRow> workouts;
  final List<JsonRow> workoutExercises;
  final List<JsonRow> sets;

  int get length =>
      exercises.length +
      workouts.length +
      workoutExercises.length +
      sets.length;

  bool get isEmpty => length == 0;

  List<JsonRow> rowsOf(String table) => switch (table) {
    SyncTables.exercises => exercises,
    SyncTables.workouts => workouts,
    SyncTables.workoutExercises => workoutExercises,
    SyncTables.sets => sets,
    _ => const [],
  };

  Map<String, Object?> toJson() => {
    SyncTables.exercises: exercises,
    SyncTables.workouts: workouts,
    SyncTables.workoutExercises: workoutExercises,
    SyncTables.sets: sets,
  };
}

/// 서버가 거부한 행.
class RejectedRow {
  const RejectedRow({
    required this.table,
    required this.id,
    required this.code,
    required this.message,
  });

  factory RejectedRow.fromJson(Map<String, Object?> json) => RejectedRow(
    table: json['table'] as String? ?? '',
    id: json['id']?.toString(),
    code: json['code'] as String? ?? '',
    message: json['message'] as String? ?? '',
  );

  final String table;
  final String? id;
  final String code;
  final String message;

  Map<String, Object?> toJson() => {
    'table': table,
    'id': id,
    'code': code,
    'message': message,
  };
}

/// push 응답.
class PushResult {
  const PushResult({
    this.applied = const [],
    this.ignored = const [],
    this.rejected = const [],
  });

  factory PushResult.fromJson(Map<String, Object?> json) => PushResult(
    applied: [for (final id in json['applied'] as List? ?? const []) '$id'],
    ignored: [for (final id in json['ignored'] as List? ?? const []) '$id'],
    rejected: [
      for (final r in json['rejected'] as List? ?? const [])
        RejectedRow.fromJson((r as Map).cast<String, Object?>()),
    ],
  );

  final List<String> applied;
  final List<String> ignored;
  final List<RejectedRow> rejected;

  Map<String, Object?> toJson() => {
    'applied': applied,
    'ignored': ignored,
    'rejected': [for (final r in rejected) r.toJson()],
  };
}

/// pull 응답.
class PullResult {
  const PullResult({
    this.exercises = const [],
    this.workouts = const [],
    this.workoutExercises = const [],
    this.sets = const [],
    required this.nextCursor,
    required this.hasMore,
  });

  factory PullResult.fromJson(Map<String, Object?> json) {
    final changes = (json['changes'] as Map? ?? const {})
        .cast<String, Object?>();
    return PullResult(
      exercises: _rows(changes[SyncTables.exercises]),
      workouts: _rows(changes[SyncTables.workouts]),
      workoutExercises: _rows(changes[SyncTables.workoutExercises]),
      sets: _rows(changes[SyncTables.sets]),
      nextCursor: (json['next_cursor'] as num? ?? 0).toInt(),
      hasMore: json['has_more'] as bool? ?? false,
    );
  }

  final List<JsonRow> exercises;
  final List<JsonRow> workouts;
  final List<JsonRow> workoutExercises;
  final List<JsonRow> sets;
  final int nextCursor;
  final bool hasMore;

  int get length =>
      exercises.length +
      workouts.length +
      workoutExercises.length +
      sets.length;

  Map<String, Object?> toJson() => {
    'changes': {
      SyncTables.exercises: exercises,
      SyncTables.workouts: workouts,
      SyncTables.workoutExercises: workoutExercises,
      SyncTables.sets: sets,
    },
    'next_cursor': nextCursor,
    'has_more': hasMore,
  };
}

List<JsonRow> _rows(Object? value) => [
  for (final r in value as List? ?? const [])
    (r as Map).cast<String, Object?>(),
];

// ───────────────────────── 로컬 행 ↔ JSON

/// ISO-8601 UTC 밀리초 `Z` (예 `2026-11-02T01:23:45.678Z`).
String isoFromMs(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

int msFromIso(Object? value) =>
    DateTime.parse(value as String).millisecondsSinceEpoch;

int? msFromIsoOrNull(Object? value) => value == null ? null : msFromIso(value);

String? _isoOrNull(int? ms) => ms == null ? null : isoFromMs(ms);

abstract final class RowJson {
  static JsonRow exercise(ExerciseRow r) => {
    'id': r.id,
    'name': r.name,
    'body_part': r.bodyPart,
    'record_type': r.recordType,
    'is_hidden': r.isHidden,
    'created_at': isoFromMs(r.createdAtMs),
    'updated_at': isoFromMs(r.updatedAtMs),
    'deleted_at': _isoOrNull(r.deletedAtMs),
  };

  static JsonRow workout(WorkoutRow r) => {
    'id': r.id,
    'workout_date': r.workoutDate,
    'memo': r.memo,
    'created_at': isoFromMs(r.createdAtMs),
    'updated_at': isoFromMs(r.updatedAtMs),
    'deleted_at': _isoOrNull(r.deletedAtMs),
  };

  static JsonRow workoutExercise(WorkoutExerciseRow r) => {
    'id': r.id,
    'workout_id': r.workoutId,
    'exercise_id': r.exerciseId,
    'position': r.position,
    'created_at': isoFromMs(r.createdAtMs),
    'updated_at': isoFromMs(r.updatedAtMs),
    'deleted_at': _isoOrNull(r.deletedAtMs),
  };

  static JsonRow set(SetRow r) => {
    'id': r.id,
    'workout_exercise_id': r.workoutExerciseId,
    'position': r.position,
    'weight_kg': r.weightKg,
    'reps': r.reps,
    'is_completed': r.isCompleted,
    'created_at': isoFromMs(r.createdAtMs),
    'updated_at': isoFromMs(r.updatedAtMs),
    'deleted_at': _isoOrNull(r.deletedAtMs),
  };

  // 서버 행 → 로컬 행(is_dirty=false, sync_rejected=false).

  static ExercisesCompanion exerciseCompanion(JsonRow j) => ExercisesCompanion(
    id: Value(j['id'] as String),
    name: Value(j['name'] as String),
    bodyPart: Value(j['body_part'] as String),
    recordType: Value(j['record_type'] as String),
    isHidden: Value(j['is_hidden'] as bool? ?? false),
    isCustom: Value(j['user_id'] != null),
    createdAtMs: Value(msFromIso(j['created_at'])),
    updatedAtMs: Value(msFromIso(j['updated_at'])),
    deletedAtMs: Value(msFromIsoOrNull(j['deleted_at'])),
    isDirty: const Value(false),
    syncRejected: const Value(false),
  );

  static WorkoutsCompanion workoutCompanion(JsonRow j) => WorkoutsCompanion(
    id: Value(j['id'] as String),
    workoutDate: Value(
      DateUtil.toDateKey(DateUtil.parseDateKey(j['workout_date'] as String)),
    ),
    memo: Value(j['memo'] as String?),
    createdAtMs: Value(msFromIso(j['created_at'])),
    updatedAtMs: Value(msFromIso(j['updated_at'])),
    deletedAtMs: Value(msFromIsoOrNull(j['deleted_at'])),
    isDirty: const Value(false),
    syncRejected: const Value(false),
  );

  static WorkoutExercisesCompanion workoutExerciseCompanion(JsonRow j) =>
      WorkoutExercisesCompanion(
        id: Value(j['id'] as String),
        workoutId: Value(j['workout_id'] as String),
        exerciseId: Value(j['exercise_id'] as String),
        position: Value((j['position'] as num).toInt()),
        createdAtMs: Value(msFromIso(j['created_at'])),
        updatedAtMs: Value(msFromIso(j['updated_at'])),
        deletedAtMs: Value(msFromIsoOrNull(j['deleted_at'])),
        isDirty: const Value(false),
        syncRejected: const Value(false),
      );

  static SetsCompanion setCompanion(JsonRow j) => SetsCompanion(
    id: Value(j['id'] as String),
    workoutExerciseId: Value(j['workout_exercise_id'] as String),
    position: Value((j['position'] as num).toInt()),
    weightKg: Value((j['weight_kg'] as num?)?.toDouble()),
    reps: Value((j['reps'] as num?)?.toInt()),
    isCompleted: Value(j['is_completed'] as bool? ?? false),
    createdAtMs: Value(msFromIso(j['created_at'])),
    updatedAtMs: Value(msFromIso(j['updated_at'])),
    deletedAtMs: Value(msFromIsoOrNull(j['deleted_at'])),
    isDirty: const Value(false),
    syncRejected: const Value(false),
  );
}
