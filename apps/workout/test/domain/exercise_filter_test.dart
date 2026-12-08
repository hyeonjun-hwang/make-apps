import 'package:flutter_test/flutter_test.dart';
import 'package:workout/data/local/default_exercises.dart';
import 'package:workout/domain/domain.dart';

void main() {
  test('normalizeExerciseName은 공백을 모두 지우고 소문자로 만든다', () {
    expect(normalizeExerciseName(' 벤치 프레스 '), '벤치프레스');
    expect(normalizeExerciseName('Cable  Fly'), 'cablefly');
    expect(normalizeExerciseName('벤치 프레스'), normalizeExerciseName('벤치프레스'));
  });

  test("'벤치' 검색 → 벤치프레스·인클라인 벤치프레스·덤벨 벤치프레스 (+벤치 딥스), 입력 순서 유지", () {
    final names = filterExercises(
      defaultExercises,
      query: '벤치',
    ).map((e) => e.name).toList();
    expect(names.take(3), ['벤치프레스', '인클라인 벤치프레스', '덤벨 벤치프레스']);
    expect(names, contains('벤치 딥스'));
  });

  test('검색어의 공백은 무시한다', () {
    final names = filterExercises(
      defaultExercises,
      query: '벤치 프레스',
    ).map((e) => e.name);
    expect(names, ['벤치프레스', '인클라인 벤치프레스', '덤벨 벤치프레스']);
  });

  test('부위 필터', () {
    final back = filterExercises(defaultExercises, bodyPart: BodyPart.back);
    expect(back, hasLength(10));
    expect(back.every((e) => e.bodyPart == BodyPart.back), isTrue);
    expect(
      filterExercises(
        defaultExercises,
        query: '로우',
        bodyPart: BodyPart.back,
      ).map((e) => e.name),
      everyElement(contains('로우')),
    );
    expect(
      filterExercises(defaultExercises, query: '로우', bodyPart: BodyPart.chest),
      isEmpty,
    );
  });

  test('빈 검색어 + 부위 없음이면 전부', () {
    expect(filterExercises(defaultExercises), hasLength(54));
  });

  test('BodyPart/RecordType.fromWire는 모르는 값에 기본값', () {
    expect(BodyPart.fromWire('legs'), BodyPart.legs);
    expect(BodyPart.fromWire('tail'), BodyPart.other);
    expect(RecordType.fromWire('reps_only'), RecordType.repsOnly);
    expect(RecordType.fromWire('??'), RecordType.weightReps);
  });
}
