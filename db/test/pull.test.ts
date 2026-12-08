import type { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  at,
  createDb,
  exerciseRow,
  newUserId,
  pgError,
  pull,
  type PullResult,
  push,
  type Row,
  setRow,
  workoutExerciseRow,
  workoutRow,
} from './helpers'

let pg: PGlite

beforeAll(async () => {
  pg = await createDb()
})

const allRows = (c: PullResult['changes']) => [...c.exercises, ...c.workouts, ...c.workout_exercises, ...c.sets]
const TS_RE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/

describe('workout_sync_pull', () => {
  it('since=0: 기본 종목 54개 + 내 행, 다른 사용자 행은 없음', async () => {
    const me = newUserId()
    const other = newUserId()
    const mine = { ex: exerciseRow(), w: workoutRow(), s: setRow() }
    await push(pg, me, { exercises: [mine.ex], workouts: [mine.w], sets: [mine.s] })
    await push(pg, other, { exercises: [exerciseRow()], workouts: [workoutRow()], sets: [setRow()] })

    const res = await pull(pg, me)
    expect(res.has_more).toBe(false)
    expect(res.changes.exercises).toHaveLength(55)
    expect(res.changes.exercises.filter((e) => e.user_id === null)).toHaveLength(54)
    expect(res.changes.workouts.map((r) => r.id)).toEqual([mine.w.id])
    expect(res.changes.sets.map((r) => r.id)).toEqual([mine.s.id])
    expect(res.changes.workout_exercises).toEqual([])
    expect(allRows(res.changes).every((r) => r.user_id === null || r.user_id === me)).toBe(true)
    expect(res.next_cursor).toBe(Math.max(...allRows(res.changes).map((r) => r.server_seq)))
  })

  it('행 형식: 시각 밀리초 Z, weight_kg number, workout_date YYYY-MM-DD, server_seq·next_cursor number', async () => {
    const me = newUserId()
    const w = workoutRow({ workout_date: '2026-10-15', memo: '좋았음' })
    const we = workoutExerciseRow({ workout_id: w.id, position: 3 })
    const s = setRow({ workout_exercise_id: we.id, weight_kg: 42.5, reps: 10, updated_at: at(1234) })
    const ex = exerciseRow({ is_hidden: true })
    await push(pg, me, { exercises: [ex], workouts: [w], workout_exercises: [we], sets: [s] })

    const res = await pull(pg, me)
    expect(typeof res.next_cursor).toBe('number')
    expect(res.changes.sets[0]).toEqual({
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
    expect(res.changes.workouts[0]).toEqual({
      id: w.id,
      user_id: me,
      workout_date: '2026-10-15',
      memo: '좋았음',
      created_at: w.created_at,
      updated_at: w.updated_at,
      deleted_at: null,
      server_seq: expect.any(Number),
    })
    expect(res.changes.workout_exercises[0]).toEqual({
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
    expect(res.changes.exercises.find((e) => e.id === ex.id)).toEqual({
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
    expect(res.changes.exercises.find((e) => e.id === 'e0000000-0000-4000-8000-000000000001')).toMatchObject({
      user_id: null,
      name: '벤치프레스',
      created_at: '2026-11-02T00:00:00.000Z',
    })
    for (const r of allRows(res.changes)) {
      expect(r.created_at).toMatch(TS_RE)
      expect(r.updated_at).toMatch(TS_RE)
      expect(typeof r.server_seq).toBe('number')
    }
  })

  it('삭제 표시 행도 포함한다', async () => {
    const me = newUserId()
    const s = setRow()
    await push(pg, me, { sets: [s] })
    await push(pg, me, { sets: [{ ...s, updated_at: at(9000), deleted_at: at(9000) }] })
    const res = await pull(pg, me)
    expect(res.changes.sets).toHaveLength(1)
    expect(res.changes.sets[0]!.deleted_at).toBe(at(9000))
  })

  it('lim·has_more·next_cursor로 페이지를 넘기면 전체를 빠짐·중복 없이 받는다', async () => {
    const me = newUserId()
    const w = workoutRow()
    const wes = Array.from({ length: 5 }, (_, i) => workoutExerciseRow({ workout_id: w.id, position: i }))
    const sets = Array.from({ length: 12 }, (_, i) => setRow({ workout_exercise_id: wes[i % 5]!.id, position: i }))
    await push(pg, me, { exercises: [exerciseRow(), exerciseRow({ name: '다른 운동' })], workouts: [w] })
    await push(pg, me, { workout_exercises: wes, sets })
    // 수정으로 seq가 다시 매겨진 행도 한 번만 받아야 한다
    await push(pg, me, { sets: [{ ...sets[0]!, updated_at: at(60_000), reps: 3 }] })

    const expected = allRows((await pull(pg, me)).changes)
    expect(expected).toHaveLength(54 + 2 + 1 + 5 + 12)

    const seen: Row[] = []
    let cursor = 0
    let pages = 0
    for (;;) {
      const res = await pull(pg, me, cursor, 7)
      const rows = allRows(res.changes)
      expect(rows.length).toBeLessThanOrEqual(7)
      seen.push(...rows)
      pages += 1
      if (rows.length > 0) expect(res.next_cursor).toBe(Math.max(...rows.map((r) => r.server_seq)))
      cursor = res.next_cursor
      if (!res.has_more) break
      expect(pages).toBeLessThan(50)
    }
    expect(pages).toBe(Math.ceil(expected.length / 7))
    expect(seen.map((r) => r.id).sort()).toEqual(expected.map((r) => r.id).sort())
    expect(new Set(seen.map((r) => r.id)).size).toBe(seen.length)
    expect(seen.find((r) => r.id === sets[0]!.id)!.reps).toBe(3)

    const after = await pull(pg, me, cursor)
    expect(allRows(after.changes)).toEqual([])
    expect(after).toMatchObject({ next_cursor: cursor, has_more: false })
  })

  it('정확히 lim개만 남았으면 has_more=false', async () => {
    const me = newUserId()
    const cursor = (await pull(pg, me)).next_cursor
    await push(pg, me, { sets: [setRow(), setRow()] })
    const res = await pull(pg, me, cursor, 2)
    expect(res.changes.sets).toHaveLength(2)
    expect(res.has_more).toBe(false)
  })

  it('lim 0·501, since -1 → 22023 invalid_query', async () => {
    for (const [since, lim] of [
      [0, 0],
      [0, 501],
      [-1, 500],
    ] as const) {
      const err = await pgError(pull(pg, newUserId(), since, lim))
      expect(err).toEqual({ code: '22023', detail: 'invalid_query', message: '요청 값이 올바르지 않아요' })
    }
  })

  it('JWT 없음 → 42501', async () => {
    expect(await pgError(pull(pg, null))).toMatchObject({ code: '42501', message: '로그인이 필요해요' })
  })
})
