import '../models/enums.dart';
import '../models/exercise.dart';

/// 공백 전부 제거 + 소문자. 이름 중복 판정·검색에 쓴다.
String normalizeExerciseName(String name) =>
    name.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// query 정규화 부분 일치(공백 무시) + bodyPart(null=전체) 필터. 입력 순서 유지.
List<Exercise> filterExercises(
  List<Exercise> all, {
  String query = '',
  BodyPart? bodyPart,
}) {
  final q = normalizeExerciseName(query);
  return List.unmodifiable(
    all.where(
      (e) =>
          (bodyPart == null || e.bodyPart == bodyPart) &&
          (q.isEmpty || normalizeExerciseName(e.name).contains(q)),
    ),
  );
}
