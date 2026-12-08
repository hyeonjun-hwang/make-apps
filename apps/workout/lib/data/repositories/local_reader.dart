import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:drift/drift.dart';

import '../../domain/domain.dart';
import '../local/workout_database.dart';

/// 리포지토리들이 같이 쓰는 폰 DB 읽기·시각 도우미.
class LocalReader {
  LocalReader(this.db, this.clock);

  final WorkoutDatabase db;
  final Clock clock;

  /// 지금(UTC epoch 밀리초).
  int nowMs() => clock.now().toUtc().millisecondsSinceEpoch;

  /// 쓰기용 updated_at: max(now, 이전 updated_at + 1) — 시계가 뒤로 가도 LWW가 깨지지 않게.
  int nextUpdatedAt(int? previousMs) {
    final now = nowMs();
    return previousMs == null ? now : math.max(now, previousMs + 1);
  }

  DateTime today() => DateUtil.dateOnly(clock.now());

  /// 4개 기록 테이블 중 하나라도 바뀌면 [load] 결과를 다시 내보내는 스트림.
  Stream<T> watch<T>(Future<T> Function() load) => db
      .customSelect(
        'SELECT 1',
        readsFrom: {db.exercises, db.workouts, db.workoutExercises, db.sets},
      )
      .watch()
      .asyncMap((_) => load());

  /// U+0000(NUL) 제거. Postgres jsonb가 NUL을 받지 않아 push 요청 전체가
  /// 400이 되므로, 이름·메모는 폰 DB에 저장하기 전에 지운다.
  static String stripNul(String value) => value.replaceAll('\u0000', '');

  static Exercise toExercise(ExerciseRow r) => Exercise(
    id: r.id,
    name: r.name,
    bodyPart: BodyPart.fromWire(r.bodyPart),
    recordType: RecordType.fromWire(r.recordType),
    isCustom: r.isCustom,
    isHidden: r.isHidden,
  );

  static WorkoutSet toSet(SetRow r) => WorkoutSet(
    id: r.id,
    position: r.position,
    weightKg: r.weightKg,
    reps: r.reps,
    isCompleted: r.isCompleted,
  );

  /// 삭제 안 된 것 포함 모든 종목(id → Exercise).
  Future<Map<String, Exercise>> exerciseMap() async {
    final rows = await (db.select(
      db.exercises,
    )..where((t) => t.deletedAtMs.isNull())).get();
    return {for (final r in rows) r.id: toExercise(r)};
  }

  /// 삭제 안 된 기록을 하루 단위로 조립한다. [fromKey]·[toKey]는 포함 범위
  /// (`YYYY-MM-DD`, null이면 끝 없음). 날짜 오름차순.
  /// 종목이 없는(고아) 항목은 보이지 않는다.
  Future<List<WorkoutDay>> loadDays({
    String? fromKey,
    String? toKey,
    String? beforeKey,
    int? limitNewest,
    bool requireEntries = false,
  }) async {
    Expression<bool> dateFilter($WorkoutsTable w) {
      Expression<bool> e = w.deletedAtMs.isNull();
      if (fromKey != null) {
        e = e & w.workoutDate.isBiggerOrEqualValue(fromKey);
      }
      if (toKey != null) {
        e = e & w.workoutDate.isSmallerOrEqualValue(toKey);
      }
      if (beforeKey != null) {
        e = e & w.workoutDate.isSmallerThanValue(beforeKey);
      }
      return e;
    }

    final exercises = await exerciseMap();

    final weQuery =
        db.select(db.workoutExercises).join([
          innerJoin(
            db.workouts,
            db.workouts.id.equalsExp(db.workoutExercises.workoutId),
          ),
        ])..where(
          db.workoutExercises.deletedAtMs.isNull() & dateFilter(db.workouts),
        );
    final weRows = await weQuery.get();

    final setQuery =
        db.select(db.sets).join([
          innerJoin(
            db.workoutExercises,
            db.workoutExercises.id.equalsExp(db.sets.workoutExerciseId),
          ),
          innerJoin(
            db.workouts,
            db.workouts.id.equalsExp(db.workoutExercises.workoutId),
          ),
        ])..where(
          db.sets.deletedAtMs.isNull() &
              db.workoutExercises.deletedAtMs.isNull() &
              dateFilter(db.workouts),
        );
    final setRows = await setQuery.get();

    final setsByWe = <String, List<SetRow>>{};
    for (final row in setRows) {
      final s = row.readTable(db.sets);
      (setsByWe[s.workoutExerciseId] ??= []).add(s);
    }
    final entriesByWorkout = <String, List<WorkoutExerciseEntry>>{};
    for (final row in weRows) {
      final we = row.readTable(db.workoutExercises);
      final exercise = exercises[we.exerciseId];
      if (exercise == null) continue;
      final sets = (setsByWe[we.id] ?? [])
        ..sort((a, b) => a.position.compareTo(b.position));
      (entriesByWorkout[we.workoutId] ??= []).add(
        WorkoutExerciseEntry(
          id: we.id,
          position: we.position,
          exercise: exercise,
          sets: List.unmodifiable(sets.map(toSet)),
        ),
      );
    }

    final workoutQuery = db.select(db.workouts)
      ..where(dateFilter)
      ..orderBy([(w) => OrderingTerm.asc(w.workoutDate)]);
    final workouts = await workoutQuery.get();

    final days = <WorkoutDay>[];
    for (final w in workouts) {
      final entries = entriesByWorkout[w.id] ?? [];
      if (requireEntries && entries.isEmpty) continue;
      entries.sort((a, b) => a.position.compareTo(b.position));
      days.add(
        WorkoutDay(
          id: w.id,
          date: DateUtil.parseDateKey(w.workoutDate),
          memo: w.memo,
          entries: List.unmodifiable(entries),
        ),
      );
    }
    if (limitNewest != null && days.length > limitNewest) {
      return days.sublist(days.length - limitNewest);
    }
    return days;
  }

  /// 그 날짜의 삭제 안 된 workout 행.
  Future<WorkoutRow?> workoutRowOn(DateTime date) =>
      (db.select(db.workouts)
            ..where(
              (w) =>
                  w.workoutDate.equals(DateUtil.toDateKey(date)) &
                  w.deletedAtMs.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();

  Future<WorkoutDay?> loadDay(DateTime date) async {
    final key = DateUtil.toDateKey(date);
    final days = await loadDays(fromKey: key, toKey: key);
    return days.isEmpty ? null : days.first;
  }

  /// [exerciseId]의 [beforeKey] 이전(미포함) 마지막 "완료 세트가 있는 날" 기록.
  Future<PreviousExerciseRecord?> previousRecord(
    String exerciseId,
    String beforeKey,
  ) async {
    final query =
        db.select(db.sets).join([
            innerJoin(
              db.workoutExercises,
              db.workoutExercises.id.equalsExp(db.sets.workoutExerciseId),
            ),
            innerJoin(
              db.workouts,
              db.workouts.id.equalsExp(db.workoutExercises.workoutId),
            ),
          ])
          ..where(
            db.sets.deletedAtMs.isNull() &
                db.sets.isCompleted.equals(true) &
                db.workoutExercises.deletedAtMs.isNull() &
                db.workoutExercises.exerciseId.equals(exerciseId) &
                db.workouts.deletedAtMs.isNull() &
                db.workouts.workoutDate.isSmallerThanValue(beforeKey),
          )
          ..orderBy([OrderingTerm.desc(db.workouts.workoutDate)]);
    final rows = await query.get();
    if (rows.isEmpty) return null;
    final dateKey = rows.first.readTable(db.workouts).workoutDate;
    final sameDay =
        rows
            .where((r) => r.readTable(db.workouts).workoutDate == dateKey)
            .toList()
          ..sort((a, b) {
            final wa = a.readTable(db.workoutExercises);
            final wb = b.readTable(db.workoutExercises);
            final byEntry = wa.position.compareTo(wb.position);
            if (byEntry != 0) return byEntry;
            final byId = wa.id.compareTo(wb.id);
            if (byId != 0) return byId;
            return a
                .readTable(db.sets)
                .position
                .compareTo(b.readTable(db.sets).position);
          });
    return PreviousExerciseRecord(
      date: DateUtil.parseDateKey(dateKey),
      sets: List.unmodifiable(sameDay.map((r) => toSet(r.readTable(db.sets)))),
    );
  }
}
