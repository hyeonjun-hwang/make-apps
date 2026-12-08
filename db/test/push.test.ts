import type { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  at,
  createDb,
  DEFAULT_EXERCISE_ID,
  exerciseRow,
  newId,
  newUserId,
  pgError,
  push,
  setRow,
  utcDay,
  workoutExerciseRow,
  workoutRow,
} from './helpers'

let pg: PGlite

beforeAll(async () => {
  pg = await createDb()
})

const getSet = async (id: string) =>
  (
    await pg.query<{ weight_kg: number; reps: number; user_id: string }>(
      `SELECT weight_kg::float8 AS weight_kg, reps, user_id FROM workout_sets WHERE id = $1`,
      [id],
    )
  ).rows[0]

const SET_MSG = '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요'

describe('workout_sync_push', () => {
  it('새 행은 4개 테이블 모두 applied, user_id는 토큰의 sub (보낸 user_id·server_seq 무시)', async () => {
    const user = newUserId()
    const ex = exerciseRow()
    const w = workoutRow()
    const we = workoutExerciseRow({ workout_id: w.id, exercise_id: ex.id })
    const s = setRow({ workout_exercise_id: we.id })
    const res = await push(pg, user, {
      exercises: [ex],
      workouts: [w],
      workout_exercises: [we],
      sets: [{ ...s, user_id: newUserId(), server_seq: 999 }],
    })
    expect(res.applied).toEqual([ex.id, w.id, we.id, s.id])
    expect(res.ignored).toEqual([])
    expect(res.rejected).toEqual([])
    expect((await getSet(s.id))!.user_id).toBe(user)
  })

  it('키가 없으면 빈 배열로 취급한다', async () => {
    expect(await push(pg, newUserId(), {})).toEqual({ applied: [], ignored: [], rejected: [] })
  })

  it('LWW: 오래된/같은 updated_at은 ignored, 더 새 것은 applied로 덮어쓴다', async () => {
    const user = newUserId()
    const s = setRow({ updated_at: at(1000), weight_kg: 40 })
    expect((await push(pg, user, { sets: [s] })).applied).toEqual([s.id])

    expect(await push(pg, user, { sets: [{ ...s, updated_at: at(500), weight_kg: 10 }] })).toEqual({
      applied: [],
      ignored: [s.id],
      rejected: [],
    })
    expect(await push(pg, user, { sets: [{ ...s, weight_kg: 20 }] })).toEqual({
      applied: [],
      ignored: [s.id],
      rejected: [],
    })
    expect((await getSet(s.id))!.weight_kg).toBe(40)

    expect(await push(pg, user, { sets: [{ ...s, updated_at: at(2000), weight_kg: 60, reps: 5 }] })).toEqual({
      applied: [s.id],
      ignored: [],
      rejected: [],
    })
    expect(await getSet(s.id)).toMatchObject({ weight_kg: 60, reps: 5 })
  })

  it('같은 배치 안의 같은 id는 updated_at이 늦은 것만 반영, 나머지는 ignored', async () => {
    const user = newUserId()
    const s = setRow({ updated_at: at(1000), weight_kg: 40 })
    const res = await push(pg, user, { sets: [{ ...s, updated_at: at(3000), weight_kg: 50 }, s] })
    expect(res.applied).toEqual([s.id])
    expect(res.ignored).toEqual([s.id])
    expect((await getSet(s.id))!.weight_kg).toBe(50)
  })

  it('다른 사용자의 행 id → forbidden, 원래 행은 그대로', async () => {
    const owner = newUserId()
    const s = setRow({ weight_kg: 40 })
    await push(pg, owner, { sets: [s] })
    const res = await push(pg, newUserId(), { sets: [{ ...s, updated_at: at(99_000), weight_kg: 100 }] })
    expect(res.applied).toEqual([])
    expect(res.rejected).toEqual([
      { table: 'sets', id: s.id, code: 'forbidden', message: '수정할 수 없는 기록이에요' },
    ])
    expect(await getSet(s.id)).toMatchObject({ weight_kg: 40, user_id: owner })
  })

  it('기본 종목 id 수정 → forbidden', async () => {
    const res = await push(pg, newUserId(), {
      exercises: [exerciseRow({ id: DEFAULT_EXERCISE_ID, name: '바꾼 이름', updated_at: at(99_000) })],
    })
    expect(res.rejected).toEqual([
      { table: 'exercises', id: DEFAULT_EXERCISE_ID, code: 'forbidden', message: '수정할 수 없는 기록이에요' },
    ])
    const { rows } = await pg.query<{ name: string }>('SELECT name FROM workout_exercises WHERE id = $1', [
      DEFAULT_EXERCISE_ID,
    ])
    expect(rows[0]!.name).toBe('벤치프레스')
  })

  it('값 범위 위반은 rejected, 나머지 행은 applied', async () => {
    const user = newUserId()
    const ok = { ex: exerciseRow(), w: workoutRow(), we: workoutExerciseRow(), s: setRow() }
    const bad = {
      weight1000: setRow({ weight_kg: 1000 }),
      weight423: setRow({ weight_kg: 42.3 }),
      reps0: setRow({ reps: 0 }),
      completedNoReps: setRow({ reps: null, is_completed: true }),
      name31: exerciseRow({ name: '가'.repeat(31) }),
      badBodyPart: exerciseRow({ body_part: 'neck' }),
      memo1001: workoutRow({ memo: '메'.repeat(1001) }),
      future: workoutRow({ workout_date: utcDay(2) }),
      badDate: workoutRow({ workout_date: '2026-02-30' }),
      position: workoutExerciseRow({ position: 1000 }),
      badUuid: setRow({ id: 'not-a-uuid' }),
      badTs: setRow({ updated_at: 'yesterday' }),
      farFuture: setRow({ updated_at: new Date(Date.now() + 11 * 60_000).toISOString() }),
    }
    const res = await push(pg, user, {
      exercises: [ok.ex, bad.name31, bad.badBodyPart],
      workouts: [ok.w, bad.memo1001, bad.future, bad.badDate],
      workout_exercises: [ok.we, bad.position],
      sets: [
        ok.s,
        bad.weight1000,
        bad.weight423,
        bad.reps0,
        bad.completedNoReps,
        bad.badUuid,
        bad.badTs,
        bad.farFuture,
        'not-an-object',
      ],
    })
    expect(res.applied).toEqual([ok.ex.id, ok.w.id, ok.we.id, ok.s.id])
    expect(res.ignored).toEqual([])
    expect(res.rejected).toHaveLength(14)
    expect(res.rejected.every((r) => r.code === 'invalid_value')).toBe(true)

    const msg = (id: string | null) => res.rejected.find((r) => r.id === id)?.message
    for (const r of [bad.weight1000, bad.weight423, bad.reps0, bad.completedNoReps]) {
      expect(res.rejected.find((x) => x.id === r.id)).toEqual({
        table: 'sets',
        id: r.id,
        code: 'invalid_value',
        message: SET_MSG,
      })
    }
    expect(msg(bad.name31.id)).toBe('운동 이름·부위·기록 방식을 확인해 주세요')
    expect(msg(bad.badBodyPart.id)).toBe('운동 이름·부위·기록 방식을 확인해 주세요')
    expect(msg(bad.memo1001.id)).toBe('날짜나 메모를 확인해 주세요')
    expect(msg(bad.badDate.id)).toBe('날짜나 메모를 확인해 주세요')
    expect(msg(bad.future.id)).toBe('미래 날짜는 기록할 수 없어요')
    expect(msg(bad.position.id)).toBe('순서 값이 올바르지 않아요')
    expect(msg('not-a-uuid')).toBe('저장할 수 없는 값이 있어요')
    expect(msg(bad.badTs.id)).toBe('저장할 수 없는 값이 있어요')
    expect(msg(bad.farFuture.id)).toBe('저장할 수 없는 값이 있어요')
    expect(res.rejected.find((r) => r.id === null)).toMatchObject({ table: 'sets', code: 'invalid_value' })
  })

  it('경계값: 0kg·999.75kg·내일 날짜·30자 이름(앞뒤 공백 제거)·1000자 메모·무게 없는 세트는 통과', async () => {
    const user = newUserId()
    const ex = exerciseRow({ name: `  ${'가'.repeat(30)}  ` })
    const res = await push(pg, user, {
      exercises: [ex],
      workouts: [workoutRow({ workout_date: utcDay(1), memo: '메'.repeat(1000) })],
      sets: [
        setRow({ weight_kg: 0 }),
        setRow({ weight_kg: 999.75, reps: 999 }),
        setRow({ weight_kg: null, reps: null, is_completed: false }),
      ],
    })
    expect(res.rejected).toEqual([])
    expect(res.applied).toHaveLength(5)
    const { rows } = await pg.query<{ name: string }>('SELECT name FROM workout_exercises WHERE id = $1', [ex.id])
    expect(rows[0]!.name).toBe('가'.repeat(30))
  })

  it('같은 날짜 다른 id → workout_date_conflict (서버에 있음 / 배치 안 중복), 다른 사용자는 무관', async () => {
    const user = newUserId()
    const first = workoutRow()
    await push(pg, user, { workouts: [first] })

    const sameDay = workoutRow({ workout_date: first.workout_date })
    const other = workoutRow()
    const otherDup = workoutRow({ workout_date: other.workout_date })
    const res = await push(pg, user, { workouts: [sameDay, other, otherDup] })
    expect(res.applied).toEqual([other.id])
    const conflict = { table: 'workouts', code: 'workout_date_conflict', message: '같은 날짜의 기록이 이미 있어요' }
    expect(res.rejected).toEqual([
      { ...conflict, id: sameDay.id },
      { ...conflict, id: otherDup.id },
    ])

    const someoneElse = await push(pg, newUserId(), { workouts: [workoutRow({ workout_date: first.workout_date })] })
    expect(someoneElse.rejected).toEqual([])
  })

  it('소프트 삭제(deleted_at)도 LWW로 반영된다', async () => {
    const user = newUserId()
    const w = workoutRow()
    await push(pg, user, { workouts: [w] })
    const res = await push(pg, user, { workouts: [{ ...w, updated_at: at(5000), deleted_at: at(5000) }] })
    expect(res.applied).toEqual([w.id])
    const { rows } = await pg.query<{ deleted: boolean }>(
      'SELECT deleted_at IS NOT NULL AS deleted FROM workout_workouts WHERE id = $1',
      [w.id],
    )
    expect(rows[0]!.deleted).toBe(true)
  })

  it('대문자 UUID도 받고, 응답에는 보낸 id 그대로 돌려준다', async () => {
    const id = newId().toUpperCase()
    expect((await push(pg, newUserId(), { sets: [setRow({ id })] })).applied).toEqual([id])
  })

  it('500행은 받는다', async () => {
    const res = await push(pg, newUserId(), { sets: Array.from({ length: 500 }, () => setRow()) })
    expect(res.applied).toHaveLength(500)
  })

  it('501행 → 22023 too_many_rows', async () => {
    const err = await pgError(push(pg, newUserId(), { sets: Array.from({ length: 501 }, () => setRow()) }))
    expect(err).toEqual({ code: '22023', detail: 'too_many_rows', message: '한 번에 보낼 수 있는 양(500행)을 넘었어요' })
  })

  it('객체가 아니거나 키가 배열이 아니면 22023 invalid_body', async () => {
    for (const body of [{ sets: {} }, { workouts: 'x' }, [], 'str']) {
      const err = await pgError(push(pg, newUserId(), body))
      expect(err).toEqual({ code: '22023', detail: 'invalid_body', message: '요청 형식이 올바르지 않아요' })
    }
  })

  it('JWT 없음(sub 없음) → 42501 로그인이 필요해요', async () => {
    const err = await pgError(push(pg, null, {}))
    expect(err).toMatchObject({ code: '42501', message: '로그인이 필요해요' })
  })
})
