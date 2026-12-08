import type { PGlite } from '@electric-sql/pglite'
import { beforeAll, describe, expect, it } from 'vitest'
import { createTestDb, migrationSql } from './helpers'

describe('0001_workout.sql', () => {
  let pg: PGlite

  beforeAll(async () => {
    ;({ pg } = await createTestDb())
  })

  it('적용에 성공하고 테이블 4개가 생긴다', async () => {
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
  })

  it('기본 종목 54개 (user_id NULL, 고정 UUID)', async () => {
    const { rows } = await pg.query<{ n: number; min: string; max: string }>(
      `SELECT count(*)::int AS n, min(id::text) AS min, max(id::text) AS max
       FROM workout_exercises WHERE user_id IS NULL`,
    )
    expect(rows[0]).toEqual({
      n: 54,
      min: 'e0000000-0000-4000-8000-000000000001',
      max: 'e0000000-0000-4000-8000-000000000054',
    })
  })

  it('시드 INSERT를 다시 실행해도 안전하다 (ON CONFLICT DO NOTHING)', async () => {
    const insert = migrationSql.slice(migrationSql.indexOf('INSERT INTO workout_exercises'))
    expect(insert).toContain('ON CONFLICT (id) DO NOTHING')
    await pg.exec(insert)
    const { rows } = await pg.query<{ n: number }>('SELECT count(*)::int AS n FROM workout_exercises')
    expect(rows[0]!.n).toBe(54)
  })

  it('server_seq가 INSERT·UPDATE마다 증가한다', async () => {
    const seq = async (id: string) =>
      Number(
        (await pg.query<{ s: string }>('SELECT server_seq::text AS s FROM workout_sets WHERE id = $1', [id]))
          .rows[0]!.s,
      )
    const a = '20000000-0000-4000-8000-000000000001'
    const b = '20000000-0000-4000-8000-000000000002'
    const insert = `INSERT INTO workout_sets (id, user_id, workout_exercise_id, position)
                    VALUES ($1, 'u', '20000000-0000-4000-8000-0000000000ff', 0)`
    await pg.query(insert, [a])
    const s1 = await seq(a)
    await pg.query(insert, [b])
    const s2 = await seq(b)
    await pg.query('UPDATE workout_sets SET position = 1 WHERE id = $1', [a])
    const s3 = await seq(a)
    expect(s1).toBeGreaterThan(0)
    expect(s2).toBeGreaterThan(s1)
    expect(s3).toBeGreaterThan(s2)
  })

  it('CHECK 제약: 0.25 단위가 아닌 무게는 DB도 거부한다', async () => {
    await expect(
      pg.query(
        `INSERT INTO workout_sets (id, user_id, workout_exercise_id, position, weight_kg)
         VALUES ('20000000-0000-4000-8000-000000000003', 'u', '20000000-0000-4000-8000-0000000000ff', 0, 42.3)`,
      ),
    ).rejects.toThrow()
  })
})
