import { beforeAll, describe, expect, it } from 'vitest'
import {
  at,
  DEFAULT_EXERCISE_ID,
  exerciseRow,
  setRow,
  utcDay,
  workoutExerciseRow,
  workoutRow,
} from './fixtures'
import { createTestApp, newId, newUserId } from './helpers'

type TestApp = Awaited<ReturnType<typeof createTestApp>>
type PushBody = Record<string, unknown>
type PushRes = {
  applied: string[]
  ignored: string[]
  rejected: { table: string; id: string | null; code: string; message: string }[]
}

let t: TestApp

beforeAll(async () => {
  t = await createTestApp()
})

const push = async (userId: string, body: PushBody | string) => {
  const res = await t.request('POST', '/v1/workout/sync/push', { userId, body })
  return { status: res.status, json: (await res.json()) as PushRes & { error?: { code: string; message: string } } }
}

const getSet = async (id: string) =>
  (
    await t.pg.query<{ weight_kg: number; reps: number; user_id: string; updated_at: string }>(
      `SELECT weight_kg::float8 AS weight_kg, reps, user_id, updated_at::text FROM workout_sets WHERE id = $1`,
      [id],
    )
  ).rows[0]

describe('POST /v1/workout/sync/push', () => {
  it('새 행은 4개 테이블 모두 applied, user_id는 토큰의 sub', async () => {
    const user = newUserId()
    const ex = exerciseRow()
    const w = workoutRow()
    const we = workoutExerciseRow({ workout_id: w.id, exercise_id: ex.id })
    const s = setRow({ workout_exercise_id: we.id })
    const { status, json } = await push(user, {
      exercises: [ex],
      workouts: [w],
      workout_exercises: [we],
      sets: [{ ...s, user_id: 'someone-else', server_seq: 999 }],
    })
    expect(status).toBe(200)
    expect(json.applied.sort()).toEqual([ex.id, w.id, we.id, s.id].sort())
    expect(json.ignored).toEqual([])
    expect(json.rejected).toEqual([])
    expect((await getSet(s.id))!.user_id).toBe(user)
  })

  it('키가 없으면 빈 배열로 취급한다', async () => {
    const { status, json } = await push(newUserId(), {})
    expect(status).toBe(200)
    expect(json).toEqual({ applied: [], ignored: [], rejected: [] })
  })

  it('LWW: 오래된/같은 updated_at은 ignored, 더 새 것은 applied로 덮어쓴다', async () => {
    const user = newUserId()
    const s = setRow({ updated_at: at(1000), weight_kg: 40 })
    expect((await push(user, { sets: [s] })).json.applied).toEqual([s.id])

    const older = await push(user, { sets: [{ ...s, updated_at: at(500), weight_kg: 10 }] })
    expect(older.json).toEqual({ applied: [], ignored: [s.id], rejected: [] })

    const same = await push(user, { sets: [{ ...s, weight_kg: 20 }] })
    expect(same.json).toEqual({ applied: [], ignored: [s.id], rejected: [] })
    expect((await getSet(s.id))!.weight_kg).toBe(40)

    const newer = await push(user, { sets: [{ ...s, updated_at: at(2000), weight_kg: 60, reps: 5 }] })
    expect(newer.json).toEqual({ applied: [s.id], ignored: [], rejected: [] })
    expect(await getSet(s.id)).toMatchObject({ weight_kg: 60, reps: 5 })
  })

  it('같은 배치 안의 같은 id는 updated_at이 늦은 것만 반영한다', async () => {
    const user = newUserId()
    const s = setRow({ updated_at: at(1000), weight_kg: 40 })
    const { json } = await push(user, {
      sets: [{ ...s, updated_at: at(3000), weight_kg: 50 }, s],
    })
    expect(json.applied).toEqual([s.id])
    expect(json.ignored).toEqual([s.id])
    expect((await getSet(s.id))!.weight_kg).toBe(50)
  })

  it('다른 사용자의 행 id → forbidden, 원래 행은 그대로', async () => {
    const owner = newUserId()
    const s = setRow({ weight_kg: 40 })
    await push(owner, { sets: [s] })

    const { json } = await push(newUserId(), {
      sets: [{ ...s, updated_at: at(99_000), weight_kg: 100 }],
    })
    expect(json.applied).toEqual([])
    expect(json.rejected).toEqual([
      { table: 'sets', id: s.id, code: 'forbidden', message: '수정할 수 없는 기록이에요' },
    ])
    expect(await getSet(s.id)).toMatchObject({ weight_kg: 40, user_id: owner })
  })

  it('기본 종목 id 수정 → forbidden', async () => {
    const { json } = await push(newUserId(), {
      exercises: [exerciseRow({ id: DEFAULT_EXERCISE_ID, name: '바꾼 이름', updated_at: at(99_000) })],
    })
    expect(json.rejected).toEqual([
      { table: 'exercises', id: DEFAULT_EXERCISE_ID, code: 'forbidden', message: '수정할 수 없는 기록이에요' },
    ])
    const { rows } = await t.pg.query<{ name: string }>('SELECT name FROM workout_exercises WHERE id = $1', [
      DEFAULT_EXERCISE_ID,
    ])
    expect(rows[0]!.name).toBe('벤치프레스')
  })

  it('값 범위 위반은 rejected, 나머지 행은 applied', async () => {
    const user = newUserId()
    const ok = {
      ex: exerciseRow(),
      w: workoutRow(),
      we: workoutExerciseRow(),
      s: setRow(),
    }
    const bad = {
      weight1000: setRow({ weight_kg: 1000 }),
      weight423: setRow({ weight_kg: 42.3 }),
      reps0: setRow({ reps: 0 }),
      completedNoReps: setRow({ reps: null, is_completed: true }),
      name31: exerciseRow({ name: '가'.repeat(31) }),
      memo1001: workoutRow({ memo: '메'.repeat(1001) }),
      future: workoutRow({ workout_date: utcDay(2) }),
      position: workoutExerciseRow({ position: 1000 }),
      badUuid: setRow({ id: 'not-a-uuid' }),
      badTs: setRow({ updated_at: 'yesterday' }),
      farFuture: setRow({ updated_at: new Date(Date.now() + 11 * 60_000).toISOString() }),
      badDate: workoutRow({ workout_date: '2026-02-30' }),
      badBodyPart: exerciseRow({ body_part: 'neck' }),
      nul: workoutRow({ memo: 'a\u0000b' }),
    }
    const { status, json } = await push(user, {
      exercises: [ok.ex, bad.name31, bad.badBodyPart],
      workouts: [ok.w, bad.memo1001, bad.future, bad.badDate, bad.nul],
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
    expect(status).toBe(200)
    expect(json.applied.sort()).toEqual([ok.ex.id, ok.w.id, ok.we.id, ok.s.id].sort())
    expect(json.ignored).toEqual([])

    const byId = new Map(json.rejected.map((r) => [r.id, r]))
    const setMsg = '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요'
    for (const r of [bad.weight1000, bad.weight423, bad.reps0, bad.completedNoReps]) {
      expect(byId.get(r.id)).toEqual({ table: 'sets', id: r.id, code: 'invalid_value', message: setMsg })
    }
    expect(byId.get(bad.name31.id)?.message).toBe('운동 이름·부위·기록 방식을 확인해 주세요')
    expect(byId.get(bad.badBodyPart.id)?.message).toBe('운동 이름·부위·기록 방식을 확인해 주세요')
    expect(byId.get(bad.memo1001.id)?.message).toBe('날짜나 메모를 확인해 주세요')
    expect(byId.get(bad.badDate.id)?.message).toBe('날짜나 메모를 확인해 주세요')
    expect(byId.get(bad.nul.id)?.message).toBe('날짜나 메모를 확인해 주세요')
    expect(byId.get(bad.future.id)?.message).toBe('미래 날짜는 기록할 수 없어요')
    expect(byId.get(bad.position.id)?.message).toBe('순서 값이 올바르지 않아요')
    expect(byId.get('not-a-uuid')?.message).toBe('저장할 수 없는 값이 있어요')
    expect(byId.get(bad.badTs.id)?.message).toBe('저장할 수 없는 값이 있어요')
    expect(byId.get(bad.farFuture.id)?.message).toBe('저장할 수 없는 값이 있어요')
    expect(byId.get(null)).toMatchObject({ table: 'sets', code: 'invalid_value' })
    expect(json.rejected.every((r) => r.code === 'invalid_value')).toBe(true)
    expect(json.rejected).toHaveLength(15)
  })

  it('경계값: 0kg·999.75kg·내일 날짜·30자 이름·1000자 메모·무게 없는 세트는 통과', async () => {
    const { json } = await push(newUserId(), {
      exercises: [exerciseRow({ name: `  ${'가'.repeat(30)}  ` })],
      workouts: [workoutRow({ workout_date: utcDay(1), memo: '메'.repeat(1000) })],
      sets: [
        setRow({ weight_kg: 0 }),
        setRow({ weight_kg: 999.75, reps: 999 }),
        setRow({ weight_kg: null, reps: null, is_completed: false }),
      ],
    })
    expect(json.rejected).toEqual([])
    expect(json.applied).toHaveLength(5)
  })

  it('같은 날짜 다른 id → workout_date_conflict (기존 행 / 배치 안 중복)', async () => {
    const user = newUserId()
    const first = workoutRow()
    await push(user, { workouts: [first] })

    const sameDay = workoutRow({ workout_date: first.workout_date })
    const other = workoutRow()
    const otherDup = workoutRow({ workout_date: other.workout_date })
    const { json } = await push(user, { workouts: [sameDay, other, otherDup] })
    expect(json.applied).toEqual([other.id])
    const conflict = {
      table: 'workouts',
      code: 'workout_date_conflict',
      message: '같은 날짜의 기록이 이미 있어요',
    }
    expect(json.rejected).toEqual([
      { ...conflict, id: sameDay.id },
      { ...conflict, id: otherDup.id },
    ])

    // 다른 사용자는 같은 날짜를 써도 된다
    const other2 = await push(newUserId(), { workouts: [workoutRow({ workout_date: first.workout_date })] })
    expect(other2.json.rejected).toEqual([])
  })

  it('소프트 삭제(deleted_at)도 LWW로 반영된다', async () => {
    const user = newUserId()
    const w = workoutRow()
    await push(user, { workouts: [w] })
    const { json } = await push(user, { workouts: [{ ...w, updated_at: at(5000), deleted_at: at(5000) }] })
    expect(json.applied).toEqual([w.id])
    const { rows } = await t.pg.query<{ deleted: boolean }>(
      'SELECT deleted_at IS NOT NULL AS deleted FROM workout_workouts WHERE id = $1',
      [w.id],
    )
    expect(rows[0]!.deleted).toBe(true)
  })

  it('501행 → 400 too_many_rows', async () => {
    const sets = Array.from({ length: 501 }, () => setRow())
    const { status, json } = await push(newUserId(), { sets })
    expect(status).toBe(400)
    expect(json.error).toEqual({ code: 'too_many_rows', message: '한 번에 보낼 수 있는 양(500행)을 넘었어요' })
  })

  it('500행은 받는다', async () => {
    const sets = Array.from({ length: 500 }, () => setRow())
    const { status, json } = await push(newUserId(), { sets })
    expect(status).toBe(200)
    expect(json.applied).toHaveLength(500)
  })

  it('배열이 아니면 400 invalid_body', async () => {
    for (const body of [{ sets: {} }, { workouts: 'x' }, [], '{broken json']) {
      const { status, json } = await push(newUserId(), body as PushBody | string)
      expect(status).toBe(400)
      expect(json.error).toEqual({ code: 'invalid_body', message: '요청 형식이 올바르지 않아요' })
    }
  })

  it('토큰 없음 → 401', async () => {
    const res = await t.request('POST', '/v1/workout/sync/push', { body: {} })
    expect(res.status).toBe(401)
    expect(await res.json()).toEqual({ error: { code: 'unauthorized', message: '로그인이 필요해요' } })
  })

  it('대문자 UUID도 받고, 응답에는 보낸 id 그대로 돌려준다', async () => {
    const id = newId().toUpperCase()
    const { json } = await push(newUserId(), { sets: [setRow({ id })] })
    expect(json.applied).toEqual([id])
  })
})
