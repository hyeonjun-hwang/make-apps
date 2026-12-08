import type { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  asRole,
  asUser,
  createDb,
  newUserId,
  pgError,
  push,
  setRow,
  VARIANTS,
  workoutRow,
} from './helpers'

const WORKOUT_TABLES = ['workout_exercises', 'workout_workouts', 'workout_workout_exercises', 'workout_sets']
const RPCS = [
  'public.workout_sync_push(jsonb)',
  'public.workout_sync_pull(bigint,integer)',
  'public.delete_my_account()',
]

// 콘솔 "Grant public schema access"가 켜져 있었던 경우에도 똑같이 막혀야 한다.
describe.each(VARIANTS)('권한/보안 (%s)', (variant) => {
  let pg: PGlite
  const a = newUserId()
  const b = newUserId()
  const aSet = setRow()
  const bSet = setRow()
  const bWorkout = workoutRow()

  beforeAll(async () => {
    pg = await createDb(variant)
    await push(pg, a, { sets: [aSet] })
    await push(pg, b, { sets: [bSet], workouts: [bWorkout] })
  })

  it('authenticated A의 직접 SELECT: B의 행은 안 보이고 기본 종목은 보인다', async () => {
    await asUser(pg, a, async () => {
      const sets = await pg.query<{ id: string }>('SELECT id::text AS id FROM public.workout_sets')
      expect(sets.rows.map((r) => r.id)).toEqual([aSet.id])
      const workouts = await pg.query('SELECT * FROM public.workout_workouts')
      expect(workouts.rows).toEqual([])
      const ex = await pg.query<{ n: number }>(
        'SELECT count(*)::int AS n FROM public.workout_exercises WHERE user_id IS NULL',
      )
      expect(ex.rows[0]!.n).toBe(54)
    })
  })

  it('직접 INSERT/UPDATE/DELETE → 42501', async () => {
    const stmts = [
      `INSERT INTO public.workout_sets (id, workout_exercise_id, position)
         VALUES ('30000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002', 0)`,
      `UPDATE public.workout_sets SET reps = 1`,
      `DELETE FROM public.workout_sets`,
      `INSERT INTO public.workout_exercises (id, name, body_part, record_type)
         VALUES ('30000000-0000-4000-8000-000000000003', 'x', 'back', 'weight_reps')`,
      `UPDATE public.workout_exercises SET name = 'x'`,
      `DELETE FROM public.workout_workouts`,
      `SELECT nextval('public.workout_server_seq')`,
    ]
    for (const sql of stmts) {
      const err = await pgError(asUser(pg, a, () => pg.query(sql)))
      expect(err.code, sql).toBe('42501')
    }
  })

  it('schema_migrations SELECT → 42501', async () => {
    expect((await pgError(asUser(pg, a, () => pg.query('SELECT * FROM public.schema_migrations')))).code).toBe(
      '42501',
    )
  })

  it('workout_private.* 호출 → 42501', async () => {
    for (const sql of [
      `SELECT workout_private.is_uuid('"x"'::jsonb)`,
      `SELECT workout_private.check_row('sets', '{}'::jsonb, now())`,
    ]) {
      expect((await pgError(asUser(pg, a, () => pg.query(sql)))).code, sql).toBe('42501')
    }
  })

  it('마이그레이션 뒤 새로 만든 테이블 SELECT → 42501 (기본 권한 없음)', async () => {
    const table = `later_${variant.replace('-', '_')}`
    await pg.exec(`CREATE TABLE public.${table}(x int)`)
    expect((await pgError(asUser(pg, a, () => pg.query(`SELECT * FROM public.${table}`)))).code).toBe('42501')
    await pg.exec(`DROP TABLE public.${table}`)
  })

  it('anonymous: workout_ 테이블 SELECT와 RPC 3개 → 42501', async () => {
    for (const t of WORKOUT_TABLES) {
      const err = await pgError(asRole(pg, 'anonymous', null, () => pg.query(`SELECT * FROM public.${t}`)))
      expect(err.code, t).toBe('42501')
    }
    for (const sql of [
      `SELECT public.workout_sync_push('{}'::jsonb)`,
      `SELECT public.workout_sync_pull(0, 1)`,
      `SELECT public.delete_my_account()`,
    ]) {
      const err = await pgError(asRole(pg, 'anonymous', null, () => pg.query(sql)))
      expect(err.code, sql).toBe('42501')
    }
  })

  it('카탈로그: RLS 꺼진 public 테이블 0개', async () => {
    const { rows } = await pg.query(
      `SELECT relname FROM pg_class
       WHERE relnamespace = 'public'::regnamespace AND relkind = 'r' AND NOT relrowsecurity`,
    )
    expect(rows).toEqual([])
  })

  it('카탈로그: public의 모든 함수에 search_path 고정', async () => {
    const { rows } = await pg.query<{ fn: string; cfg: string[] | null }>(
      `SELECT p.oid::regprocedure::text AS fn, p.proconfig AS cfg FROM pg_proc p
       WHERE p.pronamespace = 'public'::regnamespace`,
    )
    expect(rows.length).toBeGreaterThanOrEqual(4)
    for (const r of rows) expect(r.cfg?.some((c) => c.startsWith('search_path=')), r.fn).toBe(true)
  })

  it('권한: anonymous는 어떤 public 함수도 실행 불가, authenticated는 RPC 3개만', async () => {
    const { rows } = await pg.query<{ fn: string; anon: boolean; authn: boolean }>(
      `SELECT p.oid::regprocedure::text AS fn,
              has_function_privilege('anonymous', p.oid, 'execute') AS anon,
              has_function_privilege('authenticated', p.oid, 'execute') AS authn
       FROM pg_proc p WHERE p.pronamespace = 'public'::regnamespace`,
    )
    expect(rows.filter((r) => r.anon)).toEqual([])
    expect(rows.filter((r) => r.authn).map((r) => r.fn.replace(/\s/g, '')).sort()).toEqual(
      RPCS.map((f) => f.replace(/^public\./, '')).sort(),
    )
    const trig = await pg.query<{ ok: boolean }>(
      `SELECT has_function_privilege('authenticated', 'public.workout_bump_server_seq()', 'execute') AS ok`,
    )
    expect(trig.rows[0]!.ok).toBe(false)
  })

  it('기본 권한(default ACL)에 authenticated/anonymous 항목 없음', async () => {
    const { rows } = await pg.query<{ acl: string }>(`SELECT defaclacl::text AS acl FROM pg_default_acl`)
    for (const r of rows) {
      expect(r.acl).not.toMatch(/(^|[{,"])authenticated=/)
      expect(r.acl).not.toMatch(/(^|[{,"])anonymous=/)
    }
  })
})
