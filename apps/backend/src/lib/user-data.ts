/**
 * 사용자 데이터가 들어 있는 앱 테이블(모두 `user_id` 컬럼이 있음).
 * 계정 삭제(DELETE /v1/me) 때 이 순서대로 지운다. 새 앱이 생기면 여기에 추가한다.
 */
export const USER_DATA_TABLES = [
  'workout_sets',
  'workout_workout_exercises',
  'workout_workouts',
  'workout_exercises',
] as const

/** 한 사용자의 앱 데이터를 모두 지우는 쿼리 목록 (트랜잭션에 넣어 쓴다) */
export const deleteUserDataQueries = (userId: string) =>
  USER_DATA_TABLES.map((table) => ({
    text: `DELETE FROM ${table} WHERE user_id = $1`,
    params: [userId],
  }))
