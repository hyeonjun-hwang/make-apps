import type { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  createDb,
  deleteMyAccount,
  exerciseRow,
  newId,
  newUserId,
  pgError,
  push,
  setRow,
  workoutExerciseRow,
  workoutRow,
} from './helpers'

let pg: PGlite

beforeAll(async () => {
  pg = await createDb()
})

const TABLES = ['workout_exercises', 'workout_workouts', 'workout_workout_exercises', 'workout_sets']

const seedUser = async (userId: string) => {
  const w = workoutRow()
  const we = workoutExerciseRow({ workout_id: w.id })
  const res = await push(pg, userId, {
    exercises: [exerciseRow()],
    workouts: [w],
    workout_exercises: [we],
    sets: [setRow({ workout_exercise_id: we.id })],
  })
  expect(res.applied).toHaveLength(4)
  await pg.query(`INSERT INTO neon_auth."user" (id, email) VALUES ($1, $2)`, [userId, `${userId}@ex.com`])
  await pg.query(`INSERT INTO neon_auth.session (id, "userId") VALUES ($1, $2)`, [newId(), userId])
  await pg.query(`INSERT INTO neon_auth.account (id, "userId") VALUES ($1, $2)`, [newId(), userId])
}

const countRows = async (userId: string) => {
  const counts: Record<string, number> = {}
  for (const table of TABLES) {
    counts[table] = (
      await pg.query<{ n: number }>(`SELECT count(*)::int AS n FROM public.${table} WHERE user_id = $1`, [userId])
    ).rows[0]!.n
  }
  for (const [name, sql] of [
    ['user', `SELECT count(*)::int AS n FROM neon_auth."user" WHERE id = $1`],
    ['session', `SELECT count(*)::int AS n FROM neon_auth.session WHERE "userId" = $1`],
    ['account', `SELECT count(*)::int AS n FROM neon_auth.account WHERE "userId" = $1`],
  ] as const) {
    counts[name] = (await pg.query<{ n: number }>(sql, [userId])).rows[0]!.n
  }
  return counts
}

const all = (n: number) => ({
  workout_exercises: n,
  workout_workouts: n,
  workout_workout_exercises: n,
  workout_sets: n,
  user: n,
  session: n,
  account: n,
})

describe('delete_my_account', () => {
  it('내 4개 테이블·neon_auth 행 삭제, 다른 사용자·기본 종목 유지, 두 번 호출해도 {"deleted":true}', async () => {
    const me = newUserId()
    const other = newUserId()
    await seedUser(me)
    await seedUser(other)
    expect(await countRows(me)).toEqual(all(1))

    expect(await deleteMyAccount(pg, me)).toEqual({ deleted: true })
    expect(await countRows(me)).toEqual(all(0))
    expect(await countRows(other)).toEqual(all(1))

    expect(await deleteMyAccount(pg, me)).toEqual({ deleted: true })

    const { rows } = await pg.query<{ n: number }>(
      'SELECT count(*)::int AS n FROM workout_exercises WHERE user_id IS NULL',
    )
    expect(rows[0]!.n).toBe(54)
  })

  it('JWT 없음 → 42501', async () => {
    expect(await pgError(deleteMyAccount(pg, null))).toMatchObject({ code: '42501', message: '로그인이 필요해요' })
  })
})
