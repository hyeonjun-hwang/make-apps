import { beforeAll, describe, expect, it } from 'vitest'
import { at, exerciseRow, setRow, workoutExerciseRow, workoutRow } from './fixtures'
import { createTestApp, newUserId } from './helpers'

type TestApp = Awaited<ReturnType<typeof createTestApp>>
type Row = Record<string, unknown> & { id: string; server_seq: number }
type PullRes = {
  changes: { exercises: Row[]; workouts: Row[]; workout_exercises: Row[]; sets: Row[] }
  next_cursor: number
  has_more: boolean
}

let t: TestApp

beforeAll(async () => {
  t = await createTestApp()
})

const push = async (userId: string, body: Record<string, unknown>) => {
  const res = await t.request('POST', '/v1/workout/sync/push', { userId, body })
  expect(res.status).toBe(200)
  return res.json()
}

const pull = async (userId: string, query = '') => {
  const res = await t.request('GET', `/v1/workout/sync/pull${query}`, { userId })
  return { status: res.status, json: (await res.json()) as PullRes & { error?: unknown } }
}

const allRows = (c: PullRes['changes']) => [
  ...c.exercises,
  ...c.workouts,
  ...c.workout_exercises,
  ...c.sets,
]

describe('GET /v1/workout/sync/pull', () => {
  it('since=0: 기본 종목 54개 + 내 행, 다른 사용자 행은 없음', async () => {
    const me = newUserId()
    const other = newUserId()
    const mine = { ex: exerciseRow(), w: workoutRow(), s: setRow() }
    await push(me, { exercises: [mine.ex], workouts: [mine.w], sets: [mine.s] })
    await push(other, { exercises: [exerciseRow()], workouts: [workoutRow()], sets: [setRow()] })

    const { status, json } = await pull(me)
    expect(status).toBe(200)
    expect(json.has_more).toBe(false)
    expect(json.changes.exercises).toHaveLength(55)
    expect(json.changes.exercises.filter((e) => e.user_id === null)).toHaveLength(54)
    expect(json.changes.workouts.map((r) => r.id)).toEqual([mine.w.id])
    expect(json.changes.sets.map((r) => r.id)).toEqual([mine.s.id])
    expect(json.changes.workout_exercises).toEqual([])
    expect(allRows(json.changes).every((r) => r.user_id === null || r.user_id === me)).toBe(true)
    expect(json.next_cursor).toBe(Math.max(...allRows(json.changes).map((r) => r.server_seq)))
  })

  it('행 형식: weight_kg number, workout_date YYYY-MM-DD, server_seq number, 시각은 밀리초 Z', async () => {
    const me = newUserId()
    const w = workoutRow({ workout_date: '2026-10-15', memo: '좋았음' })
    const we = workoutExerciseRow({ workout_id: w.id, position: 3 })
    const s = setRow({ workout_exercise_id: we.id, weight_kg: 42.5, reps: 10, updated_at: at(1234) })
    const ex = exerciseRow({ is_hidden: true })
    await push(me, { exercises: [ex], workouts: [w], workout_exercises: [we], sets: [s] })

    const { json } = await pull(me)
    const set = json.changes.sets[0]!
    expect(set).toEqual({
      id: s.id,
      user_id: me,
      workout_exercise_id: we.id,
      position: 0,
      weight_kg: 42.5,
      reps: 10,
      is_completed: true,
      created_at: s.created_at,
      updated_at: '2026-11-01T10:00:01.234Z',
      deleted_at: null,
      server_seq: expect.any(Number),
    })
    expect(json.changes.workouts[0]).toEqual({
      id: w.id,
      user_id: me,
      workout_date: '2026-10-15',
      memo: '좋았음',
      created_at: w.created_at,
      updated_at: w.updated_at,
      deleted_at: null,
      server_seq: expect.any(Number),
    })
    expect(json.changes.workout_exercises[0]).toEqual({
      id: we.id,
      user_id: me,
      workout_id: w.id,
      exercise_id: we.exercise_id,
      position: 3,
      created_at: we.created_at,
      updated_at: we.updated_at,
      deleted_at: null,
      server_seq: expect.any(Number),
    })
    expect(json.changes.exercises.find((e) => e.id === ex.id)).toEqual({
      id: ex.id,
      user_id: me,
      name: '케이블 풀오버',
      body_part: 'back',
      record_type: 'weight_reps',
      is_hidden: true,
      created_at: ex.created_at,
      updated_at: ex.updated_at,
      deleted_at: null,
      server_seq: expect.any(Number),
    })
    expect(json.changes.exercises.find((e) => e.id === 'e0000000-0000-4000-8000-000000000001')).toMatchObject({
      user_id: null,
      name: '벤치프레스',
      created_at: '2026-11-02T00:00:00.000Z',
    })
  })

  it('삭제 표시 행도 포함한다', async () => {
    const me = newUserId()
    const s = setRow()
    await push(me, { sets: [s] })
    await push(me, { sets: [{ ...s, updated_at: at(9000), deleted_at: at(9000) }] })
    const { json } = await pull(me)
    expect(json.changes.sets).toHaveLength(1)
    expect(json.changes.sets[0]!.deleted_at).toBe(at(9000))
  })

  it('limit·has_more·next_cursor로 페이지를 넘기면 전체를 빠짐·중복 없이 받는다', async () => {
    const me = newUserId()
    const w = workoutRow()
    const wes = Array.from({ length: 5 }, (_, i) => workoutExerciseRow({ workout_id: w.id, position: i }))
    const sets = Array.from({ length: 12 }, (_, i) => setRow({ workout_exercise_id: wes[i % 5]!.id, position: i }))
    await push(me, { exercises: [exerciseRow(), exerciseRow({ name: '다른 운동' })], workouts: [w] })
    await push(me, { workout_exercises: wes, sets })
    // 수정으로 seq가 다시 매겨진 행도 한 번만 받아야 한다
    await push(me, { sets: [{ ...sets[0]!, updated_at: at(60_000), reps: 3 }] })

    const full = await pull(me)
    const expected = allRows(full.json.changes)
    expect(expected).toHaveLength(54 + 2 + 1 + 5 + 12)

    const seen: Row[] = []
    let cursor = 0
    let pages = 0
    for (;;) {
      const { status, json } = await pull(me, `?since=${cursor}&limit=7`)
      expect(status).toBe(200)
      const rows = allRows(json.changes)
      expect(rows.length).toBeLessThanOrEqual(7)
      seen.push(...rows)
      pages += 1
      if (rows.length > 0) expect(json.next_cursor).toBe(Math.max(...rows.map((r) => r.server_seq)))
      else expect(json.next_cursor).toBe(cursor)
      cursor = json.next_cursor
      if (!json.has_more) break
      expect(pages).toBeLessThan(50)
    }
    expect(pages).toBe(Math.ceil(expected.length / 7))
    expect(seen.map((r) => r.id).sort()).toEqual(expected.map((r) => r.id).sort())
    expect(new Set(seen.map((r) => r.id)).size).toBe(seen.length)
    expect(seen.find((r) => r.id === sets[0]!.id)!.reps).toBe(3)

    // 끝까지 받은 뒤에는 빈 응답 + 커서 유지
    const after = await pull(me, `?since=${cursor}`)
    expect(allRows(after.json.changes)).toEqual([])
    expect(after.json).toMatchObject({ next_cursor: cursor, has_more: false })
  })

  it('정확히 limit개만 남았으면 has_more=false', async () => {
    const me = newUserId()
    const base = await pull(me)
    const cursor = base.json.next_cursor
    await push(me, { sets: [setRow(), setRow()] })
    const { json } = await pull(me, `?since=${cursor}&limit=2`)
    expect(json.changes.sets).toHaveLength(2)
    expect(json.has_more).toBe(false)
  })

  it('잘못된 since/limit → 400 invalid_query', async () => {
    const me = newUserId()
    for (const q of ['?since=-1', '?since=abc', '?since=1.5', '?since=', '?limit=0', '?limit=501', '?limit=x']) {
      const { status, json } = await pull(me, q)
      expect(status, q).toBe(400)
      expect(json.error).toEqual({ code: 'invalid_query', message: '요청 값이 올바르지 않아요' })
    }
  })

  it('토큰 없음 → 401', async () => {
    const res = await t.request('GET', '/v1/workout/sync/pull')
    expect(res.status).toBe(401)
  })
})
