import { afterEach, beforeAll, describe, expect, it, vi } from 'vitest'
import { exerciseRow, setRow, workoutExerciseRow, workoutRow } from './fixtures'
import { createTestApp, newId, newUserId } from './helpers'

type TestApp = Awaited<ReturnType<typeof createTestApp>>

let t: TestApp

beforeAll(async () => {
  t = await createTestApp()
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
})

const TABLES = ['workout_exercises', 'workout_workouts', 'workout_workout_exercises', 'workout_sets']

/** 앱 데이터 4개 테이블 + neon_auth 스텁에 사용자 행을 만든다. */
const seedUser = async (userId: string) => {
  const w = workoutRow()
  const we = workoutExerciseRow({ workout_id: w.id })
  const res = await t.request('POST', '/v1/workout/sync/push', {
    userId,
    body: {
      exercises: [exerciseRow()],
      workouts: [w],
      workout_exercises: [we],
      sets: [setRow({ workout_exercise_id: we.id })],
    },
  })
  expect(((await res.json()) as { applied: string[] }).applied).toHaveLength(4)
  await t.pg.query(`INSERT INTO neon_auth."user" (id, email) VALUES ($1, $2)`, [userId, `${userId}@ex.com`])
  await t.pg.query(`INSERT INTO neon_auth.session (id, "userId") VALUES ($1, $2)`, [newId(), userId])
  await t.pg.query(`INSERT INTO neon_auth.account (id, "userId") VALUES ($1, $2)`, [newId(), userId])
}

const countRows = async (userId: string) => {
  const counts: Record<string, number> = {}
  for (const table of TABLES) {
    const { rows } = await t.pg.query<{ n: number }>(
      `SELECT count(*)::int AS n FROM ${table} WHERE user_id = $1`,
      [userId],
    )
    counts[table] = rows[0]!.n
  }
  for (const [name, sql] of [
    ['user', `SELECT count(*)::int AS n FROM neon_auth."user" WHERE id = $1`],
    ['session', `SELECT count(*)::int AS n FROM neon_auth.session WHERE "userId" = $1`],
    ['account', `SELECT count(*)::int AS n FROM neon_auth.account WHERE "userId" = $1`],
  ] as const) {
    counts[name] = (await t.pg.query<{ n: number }>(sql, [userId])).rows[0]!.n
  }
  return counts
}

const allZero = { workout_exercises: 0, workout_workouts: 0, workout_workout_exercises: 0, workout_sets: 0, user: 0, session: 0, account: 0 }
const allOne = { workout_exercises: 1, workout_workouts: 1, workout_workout_exercises: 1, workout_sets: 1, user: 1, session: 1, account: 1 }

describe('DELETE /v1/me — SQL 경로(기본)', () => {
  it('내 4개 테이블 행과 neon_auth 행을 지우고, 다른 사용자 행은 남긴다. 두 번 호출해도 200', async () => {
    const me = newUserId()
    const other = newUserId()
    await seedUser(me)
    await seedUser(other)
    expect(await countRows(me)).toEqual(allOne)

    const res = await t.request('DELETE', '/v1/me', { userId: me })
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ deleted: true })
    expect(await countRows(me)).toEqual(allZero)
    expect(await countRows(other)).toEqual(allOne)

    const again = await t.request('DELETE', '/v1/me', { userId: me })
    expect(again.status).toBe(200)
    expect(await again.json()).toEqual({ deleted: true })

    // 기본 종목은 그대로
    const { rows } = await t.pg.query<{ n: number }>(
      'SELECT count(*)::int AS n FROM workout_exercises WHERE user_id IS NULL',
    )
    expect(rows[0]!.n).toBe(54)
  })

  it('중간에 실패하면 전부 롤백된다(데이터 그대로) → 500', async () => {
    const me = newUserId()
    await seedUser(me)
    await t.pg.exec(`ALTER TABLE neon_auth.account RENAME TO account_tmp`)
    try {
      vi.spyOn(console, 'error').mockImplementation(() => {})
      const res = await t.request('DELETE', '/v1/me', { userId: me })
      expect(res.status).toBe(500)
      expect(await res.json()).toEqual({ error: { code: 'internal', message: '서버 오류가 발생했어요' } })
    } finally {
      await t.pg.exec(`ALTER TABLE neon_auth.account_tmp RENAME TO account`)
    }
    expect(await countRows(me)).toEqual(allOne)
  })

  it('토큰 없음 → 401', async () => {
    expect((await t.request('DELETE', '/v1/me')).status).toBe(401)
  })
})

describe('DELETE /v1/me — Neon API 경로', () => {
  const neonEnv = { NEON_API_KEY: 'test-key', NEON_PROJECT_ID: 'proj-1', NEON_BRANCH_ID: 'br-1' }

  it('데이터 삭제 후 올바른 URL·헤더로 Neon API DELETE를 호출한다', async () => {
    const me = newUserId()
    await seedUser(me)
    const fetchMock = vi.fn(async () => new Response('{}', { status: 200 }))
    vi.stubGlobal('fetch', fetchMock)

    const res = await t.request('DELETE', '/v1/me', { userId: me, envOverride: neonEnv })
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ deleted: true })

    expect(fetchMock).toHaveBeenCalledTimes(1)
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit]
    expect(url).toBe(`https://console.neon.tech/api/v2/projects/proj-1/branches/br-1/auth/users/${me}`)
    expect(init.method).toBe('DELETE')
    expect((init.headers as Record<string, string>).Authorization).toBe('Bearer test-key')

    // 앱 데이터는 지워지고, neon_auth 행은 API가 지우므로 SQL로는 건드리지 않음
    const counts = await countRows(me)
    expect(counts).toMatchObject({ workout_exercises: 0, workout_workouts: 0, workout_workout_exercises: 0, workout_sets: 0 })
    expect(counts.user).toBe(1)
  })

  it('Neon API 404도 성공(이미 지워진 사용자)', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => new Response('', { status: 404 })))
    const res = await t.request('DELETE', '/v1/me', { userId: newUserId(), envOverride: neonEnv })
    expect(res.status).toBe(200)
  })

  it('Neon API 500 → 502 auth_delete_failed (데이터는 이미 삭제됨)', async () => {
    const me = newUserId()
    await seedUser(me)
    vi.spyOn(console, 'error').mockImplementation(() => {})
    vi.stubGlobal('fetch', vi.fn(async () => new Response('oops', { status: 500 })))
    const res = await t.request('DELETE', '/v1/me', { userId: me, envOverride: neonEnv })
    expect(res.status).toBe(502)
    expect(await res.json()).toEqual({
      error: { code: 'auth_delete_failed', message: '계정 삭제 중 문제가 생겼어요. 잠시 후 다시 시도해 주세요' },
    })
    expect((await countRows(me)).workout_sets).toBe(0)
  })

  it('네트워크 오류 → 502 auth_delete_failed', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new TypeError('network down') }))
    const res = await t.request('DELETE', '/v1/me', { userId: newUserId(), envOverride: neonEnv })
    expect(res.status).toBe(502)
  })

  it('3개 중 하나라도 비어 있으면 SQL 경로', async () => {
    const me = newUserId()
    await seedUser(me)
    const fetchMock = vi.fn()
    vi.stubGlobal('fetch', fetchMock)
    const res = await t.request('DELETE', '/v1/me', {
      userId: me,
      envOverride: { ...neonEnv, NEON_BRANCH_ID: '' },
    })
    expect(res.status).toBe(200)
    expect(fetchMock).not.toHaveBeenCalled()
    expect(await countRows(me)).toEqual(allZero)
  })
})
