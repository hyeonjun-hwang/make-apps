import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:workout/domain/domain.dart';

import 'watch.dart';

/// 테스트용 기본 종목 몇 개.
abstract final class TestExercises {
  static const bench = Exercise(
    id: 'e-bench',
    name: '벤치프레스',
    bodyPart: BodyPart.chest,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const inclineBench = Exercise(
    id: 'e-incline',
    name: '인클라인 벤치프레스',
    bodyPart: BodyPart.chest,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const dumbbellBench = Exercise(
    id: 'e-db-bench',
    name: '덤벨 벤치프레스',
    bodyPart: BodyPart.chest,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const deadlift = Exercise(
    id: 'e-deadlift',
    name: '데드리프트',
    bodyPart: BodyPart.back,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const latPulldown = Exercise(
    id: 'e-lat',
    name: '랫풀다운',
    bodyPart: BodyPart.back,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const pullUp = Exercise(
    id: 'e-pullup',
    name: '풀업',
    bodyPart: BodyPart.back,
    recordType: RecordType.repsOnly,
    isCustom: false,
  );
  static const squat = Exercise(
    id: 'e-squat',
    name: '바벨 백스쿼트',
    bodyPart: BodyPart.legs,
    recordType: RecordType.weightReps,
    isCustom: false,
  );
  static const ohp = Exercise(
    id: 'e-ohp',
    name: '오버헤드 프레스',
    bodyPart: BodyPart.shoulders,
    recordType: RecordType.weightReps,
    isCustom: false,
  );

  static const all = [
    bench,
    inclineBench,
    dumbbellBench,
    deadlift,
    latPulldown,
    pullUp,
    squat,
    ohp,
  ];
}

class FakeExerciseRepository implements ExerciseRepository {
  FakeExerciseRepository([List<Exercise> initial = TestExercises.all])
    : exercises = [...initial];

  final List<Exercise> exercises;

  /// 기록이 있는 종목 id.
  final Set<String> withRecords = {};
  final calls = <String>[];
  final _changes = StreamController<void>.broadcast();
  int _seq = 0;

  Exercise byId(String id) => exercises.firstWhere((e) => e.id == id);

  void _changed() => _changes.add(null);

  @override
  Stream<List<Exercise>> watchPickerExercises() => watchComputed(
    _changes.stream,
    () => List.unmodifiable(exercises.where((e) => !e.isHidden)),
  );

  @override
  Stream<List<Exercise>> watchCustomExercises() => watchComputed(
    _changes.stream,
    () => List.unmodifiable(
      exercises.where((e) => e.isCustom).toList()
        ..sort((a, b) => a.name.compareTo(b.name)),
    ),
  );

  @override
  Future<bool> isNameTaken(String name, {String? excludeId}) async {
    final n = normalizeExerciseName(name);
    return exercises.any(
      (e) => e.id != excludeId && normalizeExerciseName(e.name) == n,
    );
  }

  @override
  Future<Exercise> createCustom({
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  }) async {
    calls.add('createCustom $name ${bodyPart.wire} ${recordType.wire}');
    if (await isNameTaken(name)) {
      throw const ValidationException('이미 있는 운동이에요');
    }
    final e = Exercise(
      id: 'custom-${++_seq}',
      name: name.trim(),
      bodyPart: bodyPart,
      recordType: recordType,
      isCustom: true,
    );
    exercises.add(e);
    _changed();
    return e;
  }

  @override
  Future<void> updateCustom({
    required String id,
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  }) async {
    calls.add('updateCustom $id $name ${bodyPart.wire} ${recordType.wire}');
    if (await isNameTaken(name, excludeId: id)) {
      throw const ValidationException('이미 있는 운동이에요');
    }
    final i = exercises.indexWhere((e) => e.id == id);
    final old = exercises[i];
    exercises[i] = Exercise(
      id: id,
      name: name,
      bodyPart: bodyPart,
      recordType: recordType,
      isCustom: true,
      isHidden: old.isHidden,
    );
    _changed();
  }

  @override
  Future<void> setHidden(String id, {required bool hidden}) async {
    calls.add('setHidden $id $hidden');
    final i = exercises.indexWhere((e) => e.id == id);
    final old = exercises[i];
    exercises[i] = Exercise(
      id: old.id,
      name: old.name,
      bodyPart: old.bodyPart,
      recordType: old.recordType,
      isCustom: old.isCustom,
      isHidden: hidden,
    );
    _changed();
  }

  @override
  Future<bool> hasRecords(String exerciseId) async =>
      withRecords.contains(exerciseId);
}
