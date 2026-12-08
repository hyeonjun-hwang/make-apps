import 'package:app_core/app_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/domain/domain.dart';

import 'test_helpers.dart';

void main() {
  late Device d;

  setUp(() => d = Device(userId: 'user-1'));
  tearDown(() => d.close());

  test('createCustom: 내 종목으로 저장, is_dirty', () async {
    final e = await d.exercises.createCustom(
      name: '  케이블 풀오버 ',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
    );
    expect((e.name, e.isCustom, e.isHidden), ('케이블 풀오버', true, false));
    final row = await (d.db.select(
      d.db.exercises,
    )..where((t) => t.id.equals(e.id))).getSingle();
    expect(row.isDirty, isTrue);
    expect(await d.exercises.watchCustomExercises().first, [e]);
    expect(d.changes, 1);
  });

  test('이름 중복(공백·대소문자 무시) 거부, 1~30자 검사', () async {
    expect(await d.exercises.isNameTaken('벤치 프레스'), isTrue);
    await expectLater(
      d.exercises.createCustom(
        name: '벤치 프레스',
        bodyPart: BodyPart.chest,
        recordType: RecordType.weightReps,
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '이미 있는 운동이에요',
        ),
      ),
    );
    await expectLater(
      d.exercises.createCustom(
        name: '   ',
        bodyPart: BodyPart.chest,
        recordType: RecordType.weightReps,
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '이름은 1~30자로 입력해 주세요',
        ),
      ),
    );
    await expectLater(
      d.exercises.createCustom(
        name: '가' * 31,
        bodyPart: BodyPart.chest,
        recordType: RecordType.weightReps,
      ),
      throwsA(isA<ValidationException>()),
    );
    final mine = await d.exercises.createCustom(
      name: 'Cable Fly',
      bodyPart: BodyPart.chest,
      recordType: RecordType.weightReps,
    );
    expect(await d.exercises.isNameTaken('cablefly'), isTrue);
    expect(
      await d.exercises.isNameTaken('cablefly', excludeId: mine.id),
      isFalse,
    );
    // 숨긴 종목도 중복으로 본다
    await d.exercises.setHidden(mine.id, hidden: true);
    expect(await d.exercises.isNameTaken('CABLE FLY'), isTrue);
  });

  test('updateCustom: 기록이 있으면 기록 방식 변경 거부, 이름·부위는 변경 가능', () async {
    final mine = await d.exercises.createCustom(
      name: '내 운동',
      bodyPart: BodyPart.other,
      recordType: RecordType.weightReps,
    );
    expect(await d.exercises.hasRecords(mine.id), isFalse);
    await d.workouts.addExercises(DateTime(2026, 11, 2), [mine.id]);
    expect(await d.exercises.hasRecords(mine.id), isTrue);

    await expectLater(
      d.exercises.updateCustom(
        id: mine.id,
        name: '내 운동',
        bodyPart: BodyPart.other,
        recordType: RecordType.repsOnly,
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.message,
          'message',
          '이미 기록이 있어서 기록 방식을 바꿀 수 없어요',
        ),
      ),
    );
    await d.exercises.updateCustom(
      id: mine.id,
      name: '내 운동 2',
      bodyPart: BodyPart.arms,
      recordType: RecordType.weightReps,
    );
    final updated = (await d.exercises.watchCustomExercises().first).single;
    expect((updated.name, updated.bodyPart), ('내 운동 2', BodyPart.arms));

    // 기본 종목은 수정 불가
    await expectLater(
      d.exercises.updateCustom(
        id: benchId,
        name: '바꿈',
        bodyPart: BodyPart.chest,
        recordType: RecordType.weightReps,
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('숨긴 종목은 picker에서 빠지고 내 종목 목록엔 남는다', () async {
    final mine = await d.exercises.createCustom(
      name: '숨길 운동',
      bodyPart: BodyPart.abs,
      recordType: RecordType.repsOnly,
    );
    expect(
      (await d.exercises.watchPickerExercises().first).map((e) => e.id),
      contains(mine.id),
    );
    await d.exercises.setHidden(mine.id, hidden: true);
    expect(
      (await d.exercises.watchPickerExercises().first).map((e) => e.id),
      isNot(contains(mine.id)),
    );
    expect(
      (await d.exercises.watchCustomExercises().first).single.isHidden,
      isTrue,
    );
  });

  test('picker 정렬: 최근에 한 종목(최근 날짜 순) → 나머지 가나다순', () async {
    await d.workouts.addExercises(DateTime(2026, 10, 20), [squatId]);
    await d.workouts.addExercises(DateTime(2026, 11, 1), [pullupId]);
    final list = await d.exercises.watchPickerExercises().first;
    expect(list, hasLength(54));
    expect(list.take(2).map((e) => e.id), [pullupId, squatId]);
    final rest = list.skip(2).map((e) => e.name).toList();
    expect(rest, [...rest]..sort());
  });

  test('이름의 NUL(U+0000)은 저장 전에 지운다', () async {
    final e = await d.exercises.createCustom(
      name: '케이블\u0000 풀오버',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
    );
    expect(e.name, '케이블 풀오버');
    expect(await d.exercises.isNameTaken('케이블 풀오버\u0000'), isTrue);
    await d.exercises.updateCustom(
      id: e.id,
      name: '\u0000새 이름',
      bodyPart: BodyPart.back,
      recordType: RecordType.weightReps,
    );
    expect(
      (await d.exercises.watchCustomExercises().first).single.name,
      '새 이름',
    );
  });
}
