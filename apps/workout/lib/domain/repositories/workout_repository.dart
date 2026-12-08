import '../models/workout.dart';

abstract interface class WorkoutRepository {
  // ── 읽기 (모두 폰 DB, 스트림은 변경 시 자동으로 새 값)

  /// 없거나 삭제됐으면 null
  Stream<WorkoutDay?> watchDay(DateTime date);

  /// 종목 0개면 null
  Stream<WorkoutSummary?> watchSummary(DateTime date);

  /// [from, to] 포함 범위에서 "운동한 날"(완료 세트 ≥1)
  Stream<Set<DateTime>> watchWorkoutDates({
    required DateTime from,
    required DateTime to,
  });

  /// 그 달의 종목 ≥1 기록 요약, 최신순
  Stream<List<WorkoutSummary>> watchMonthSummaries(DateTime anyDayInMonth);

  Stream<PreviousExerciseRecord?> watchPreviousRecord({
    required String exerciseId,
    required DateTime before,
  });

  /// S7: before 이전(미포함) 종목 ≥1 기록, 최신순, 최대 limit개.
  /// 다음 페이지는 before = 마지막 항목 date.
  Future<List<WorkoutSummary>> pastWorkouts({
    required DateTime before,
    int limit = 20,
  });

  Future<WorkoutDay?> getDay(DateTime date);

  // ── 쓰기 — 모두 즉시 폰 DB 저장 + 부모 workout 터치 + 동기화 예약(3초 디바운스).
  // date가 오늘보다 미래면 ValidationException('미래 날짜는 기록할 수 없어요').

  /// 선택 순서대로 기존 종목 뒤에 추가. 그날 workout이 없으면 UUID v5 id로 생성.
  Future<void> addExercises(DateTime date, List<String> exerciseIds);

  /// 종목과 그 세트 모두 소프트 삭제
  Future<void> removeExercise(String workoutExerciseId);

  /// delta -1 = 위로, +1 = 아래로. 범위 밖이면 무시.
  Future<void> moveExercise(String workoutExerciseId, int delta);

  /// 마지막 세트의 weightKg·reps 복사(첫 세트면 빈 칸), isCompleted=false
  Future<WorkoutSet> addSet(String workoutExerciseId);

  /// 두 값을 항상 함께 넘긴다(null = 비움). 범위 밖이면
  /// ValidationException(set_rules 문구). 값이 비면서 완료 상태였다면 완료도 해제.
  Future<void> updateSet(
    String setId, {
    required double? weightKg,
    required int? reps,
  });

  /// 완료로 바꿀 때 canComplete가 false면
  /// ValidationException('무게와 횟수를 먼저 입력해 주세요')
  Future<void> setCompleted(String setId, {required bool completed});

  /// 마지막 세트 소프트 삭제, 삭제한 세트 반환(없으면 null) — "실행 취소"용
  Future<WorkoutSet?> removeLastSet(String workoutExerciseId);

  /// 실행 취소: deleted_at 해제
  Future<void> restoreSet(String setId);

  /// 이 종목의 지난 기록(이 workout 날짜 이전) 완료 세트를 무게·횟수만 복사해
  /// 뒤에 덧붙임(완료 꺼짐). 지난 기록 없으면 아무것도 안 함.
  Future<void> appendPreviousSets(String workoutExerciseId);

  /// sourceDate의 종목·세트를 targetDate 기존 종목 뒤에 복사.
  /// 세트 완료 꺼짐, 메모 복사 안 함, 원본 불변.
  Future<void> importWorkout({
    required DateTime sourceDate,
    required DateTime targetDate,
  });

  /// 최대 1000자(넘으면 ValidationException('메모는 1,000자까지 쓸 수 있어요')).
  /// 빈 문자열은 null로 저장.
  Future<void> updateMemo(DateTime date, String memo);

  /// 그날 workout과 모든 자식 소프트 삭제
  Future<void> deleteDay(DateTime date);

  /// S5를 나갈 때 호출: 종목이 0개면 그날 workout 소프트 삭제(메모만 있어도 삭제)
  Future<void> discardIfEmpty(DateTime date);
}
