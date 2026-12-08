import '../models/enums.dart';
import '../models/exercise.dart';

abstract interface class ExerciseRepository {
  /// S6용: 숨기지 않은 종목(기본+내 종목). 정렬: 최근에 한 종목(가장 최근
  /// workout_date 내림차순) → 나머지 이름 가나다순.
  Stream<List<Exercise>> watchPickerExercises();

  /// S11용: 내가 만든 종목 전부(숨긴 것 포함), 이름순.
  Stream<List<Exercise>> watchCustomExercises();

  /// 이름 정규화(normalizeExerciseName) 기준으로 기본+내 종목(숨김 포함) 중
  /// 같은 이름이 있는지.
  Future<bool> isNameTaken(String name, {String? excludeId});

  /// 실패: ValidationException('이미 있는 운동이에요'),
  ///       ValidationException('이름은 1~30자로 입력해 주세요')
  Future<Exercise> createCustom({
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  });

  /// recordType이 바뀌는데 기록이 있으면
  /// ValidationException('이미 기록이 있어서 기록 방식을 바꿀 수 없어요')
  Future<void> updateCustom({
    required String id,
    required String name,
    required BodyPart bodyPart,
    required RecordType recordType,
  });

  Future<void> setHidden(String id, {required bool hidden});

  /// 삭제 안 된 workout_exercises에서 한 번이라도 쓰였는지
  Future<bool> hasRecords(String exerciseId);
}
