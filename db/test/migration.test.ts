import { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  createDb,
  DATA_API_STUB_SQL,
  MIGRATION_0001,
  newUserId,
  pgError,
  pull,
  push,
  setRow,
  VARIANTS,
} from './helpers'

describe.each(VARIANTS)('마이그레이션 0001 → 0002 (%s)', (variant) => {
  let pg: PGlite

  beforeAll(async () => {
    pg = await createDb(variant)
  })

  it('빈 DB에 적용되고 테이블 4개 + 기본 종목 54개', async () => {
    const { rows } = await pg.query<{ table_name: string }>(
      `SELECT table_name FROM information_schema.tables
       WHERE table_schema = 'public' AND table_name LIKE 'workout_%' ORDER BY table_name`,
    )
    expect(rows.map((r) => r.table_name)).toEqual([
      'workout_exercises',
      'workout_sets',
      'workout_workout_exercises',
      'workout_workouts',
    ])
    const seed = await pg.query<{ n: number; min: string; max: string }>(
      `SELECT count(*)::int AS n, min(id::text) AS min, max(id::text) AS max
       FROM workout_exercises WHERE user_id IS NULL`,
    )
    expect(seed.rows[0]).toEqual({
      n: 54,
      min: 'e0000000-0000-4000-8000-000000000001',
      max: 'e0000000-0000-4000-8000-000000000054',
    })
  })

  it('0001의 시드 INSERT를 다시 실행해도 안전하다 (ON CONFLICT DO NOTHING)', async () => {
    await pg.exec(MIGRATION_0001.slice(MIGRATION_0001.indexOf('INSERT INTO workout_exercises')))
    const { rows } = await pg.query<{ n: number }>('SELECT count(*)::int AS n FROM workout_exercises')
    expect(rows[0]!.n).toBe(54)
  })

  it('E7 회귀: RPC(search_path = \'\') 안에서도 트리거가 server_seq를 올린다', async () => {
    const user = newUserId()
    const s = setRow()
    expect((await push(pg, user, { sets: [s] })).applied).toEqual([s.id])
    const first = (await pull(pg, user)).changes.sets[0]!.server_seq
    expect(first).toBeGreaterThan(0)

    await push(pg, user, { sets: [{ ...s, updated_at: '2026-11-01T11:00:00.000Z', reps: 3 }] })
    const second = (await pull(pg, user)).changes.sets[0]!
    expect(second.reps).toBe(3)
    expect(second.server_seq).toBeGreaterThan(first)

    const { rows } = await pg.query<{ cfg: string[] }>(
      `SELECT proconfig AS cfg FROM pg_proc WHERE oid = 'public.workout_bump_server_seq()'::regprocedure`,
    )
    expect(rows[0]!.cfg.some((c) => c.startsWith('search_path='))).toBe(true)
  })
})

describe('0003 회귀: authenticated에게 auth 스키마 USAGE가 없는 실제 Neon 환경', () => {
  it('스텁도 실제처럼 USAGE 없음 (RLS 정책 안의 auth.user_id()는 그래도 동작)', async () => {
    const pg = await createDb()
    const { rows } = await pg.query<{ usage: boolean; exec: boolean }>(
      `SELECT has_schema_privilege('authenticated', 'auth', 'USAGE') AS usage,
              has_function_privilege('authenticated', 'auth.user_id()', 'EXECUTE') AS exec`,
    )
    expect(rows[0]).toEqual({ usage: false, exec: true })
  })

  it('0002까지만 적용하면 INVOKER pull이 "permission denied for schema auth"(42501)로 실패한다', async () => {
    const pg = await createDb('clean', { upTo: '0002_data_api.sql' })
    const err = await pgError(pull(pg, newUserId()))
    expect(err.code).toBe('42501')
    expect(err.message).toBe('permission denied for schema auth')
  })

  it('0003 적용 후 pull은 DEFINER이고, 내 행 + 기본 종목만 돌려준다', async () => {
    const pg = await createDb()
    const me = newUserId()
    const s = setRow()
    await push(pg, me, { sets: [s] })
    await push(pg, newUserId(), { sets: [setRow()] })
    const res = await pull(pg, me)
    expect(res.changes.exercises).toHaveLength(54)
    expect(res.changes.sets.map((r) => r.id)).toEqual([s.id])
    const { rows } = await pg.query<{ definer: boolean }>(
      `SELECT prosecdef AS definer FROM pg_proc WHERE oid = 'public.workout_sync_pull(bigint,integer)'::regprocedure`,
    )
    expect(rows[0]!.definer).toBe(true)
  })
})

describe('E7 회귀의 원인 재현 (0001만 있을 때)', () => {
  it("0001의 트리거 함수는 search_path = '' 인 함수 안에서 workout_server_seq를 못 찾는다", async () => {
    const pg = new PGlite()
    await pg.exec(DATA_API_STUB_SQL)
    await pg.exec(MIGRATION_0001)
    await pg.exec(`
      CREATE FUNCTION public.insert_in_empty_path() RETURNS void
      LANGUAGE plpgsql SET search_path = '' AS $$
      BEGIN
        INSERT INTO public.workout_sets (id, user_id, workout_exercise_id, position)
        VALUES ('20000000-0000-4000-8000-000000000001', 'u', '20000000-0000-4000-8000-000000000002', 0);
      END;
      $$;`)
    const err = await pgError(pg.query('SELECT public.insert_in_empty_path()'))
    expect(err.code).toBe('42P01') // undefined_table
    expect(err.message).toContain('workout_server_seq')
  })
})
