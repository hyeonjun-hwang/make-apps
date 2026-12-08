import type { Context } from 'hono'
import type { AppEnv } from '../../env'
import type { Db, DbQuery } from '../../lib/db'
import { ApiError } from '../../lib/errors'
import {
  MSG,
  type Rejection,
  type RowOf,
  SYNC_TABLES,
  type SyncTable,
  validateRow,
} from './validate'

/** 한 번의 push에 담을 수 있는 최대 행 수(4개 테이블 합계) */
export const MAX_PUSH_ROWS = 500

export type PushInput = Record<SyncTable, unknown[]>
export type PushResult = { applied: string[]; ignored: string[]; rejected: Rejection[] }

const DB_TABLE: Record<SyncTable, string> = {
  exercises: 'workout_exercises',
  workouts: 'workout_workouts',
  workout_exercises: 'workout_workout_exercises',
  sets: 'workout_sets',
}

/**
 * 테이블별 upsert (ARCHITECTURE §3.2). 서버 행보다 updated_at이 늦을 때만 덮어쓴다(LWW).
 * - `t.user_id = EXCLUDED.user_id`: 남의 행·기본 종목(user_id NULL)은 절대 수정되지 않는다.
 * - created_at은 갱신하지 않는다.
 * - workouts는 같은 사용자·같은 날짜에 다른 id 행이 있으면 넣지 않는다(UNIQUE 위반으로 트랜잭션이 깨지지 않게).
 */
const UPSERT_SQL: Record<SyncTable, string> = {
  exercises: `
INSERT INTO workout_exercises AS t (id, user_id, name, body_part, record_type, is_hidden, created_at, updated_at, deleted_at)
SELECT r.id, $1::text, r.name, r.body_part, r.record_type, r.is_hidden, r.created_at, r.updated_at, r.deleted_at
FROM jsonb_to_recordset($2::jsonb) AS r(id uuid, name text, body_part text, record_type text, is_hidden boolean,
     created_at timestamptz, updated_at timestamptz, deleted_at timestamptz)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, body_part = EXCLUDED.body_part, record_type = EXCLUDED.record_type,
  is_hidden = EXCLUDED.is_hidden, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
RETURNING t.id::text AS id`,

  workouts: `
INSERT INTO workout_workouts AS t (id, user_id, workout_date, memo, created_at, updated_at, deleted_at)
SELECT r.id, $1::text, r.workout_date, r.memo, r.created_at, r.updated_at, r.deleted_at
FROM jsonb_to_recordset($2::jsonb) AS r(id uuid, workout_date date, memo text,
     created_at timestamptz, updated_at timestamptz, deleted_at timestamptz)
WHERE NOT EXISTS (
  SELECT 1 FROM workout_workouts w
  WHERE w.user_id = $1::text AND w.workout_date = r.workout_date AND w.id <> r.id
)
ON CONFLICT (id) DO UPDATE SET
  workout_date = EXCLUDED.workout_date, memo = EXCLUDED.memo,
  updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
RETURNING t.id::text AS id`,

  workout_exercises: `
INSERT INTO workout_workout_exercises AS t (id, user_id, workout_id, exercise_id, position, created_at, updated_at, deleted_at)
SELECT r.id, $1::text, r.workout_id, r.exercise_id, r.position, r.created_at, r.updated_at, r.deleted_at
FROM jsonb_to_recordset($2::jsonb) AS r(id uuid, workout_id uuid, exercise_id uuid, position int,
     created_at timestamptz, updated_at timestamptz, deleted_at timestamptz)
ON CONFLICT (id) DO UPDATE SET
  workout_id = EXCLUDED.workout_id, exercise_id = EXCLUDED.exercise_id, position = EXCLUDED.position,
  updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
RETURNING t.id::text AS id`,

  sets: `
INSERT INTO workout_sets AS t (id, user_id, workout_exercise_id, position, weight_kg, reps, is_completed, created_at, updated_at, deleted_at)
SELECT r.id, $1::text, r.workout_exercise_id, r.position, r.weight_kg, r.reps, r.is_completed, r.created_at, r.updated_at, r.deleted_at
FROM jsonb_to_recordset($2::jsonb) AS r(id uuid, workout_exercise_id uuid, position int, weight_kg numeric, reps int,
     is_completed boolean, created_at timestamptz, updated_at timestamptz, deleted_at timestamptz)
ON CONFLICT (id) DO UPDATE SET
  workout_exercise_id = EXCLUDED.workout_exercise_id, position = EXCLUDED.position, weight_kg = EXCLUDED.weight_kg,
  reps = EXCLUDED.reps, is_completed = EXCLUDED.is_completed, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
RETURNING t.id::text AS id`,
}

const invalidBody = () => new ApiError(400, 'invalid_body', '요청 형식이 올바르지 않아요')

/** 본문 형식 검사: 4개 키는 선택(없으면 []), 있으면 배열, 합계 500행 이하 */
export const parsePushBody = (body: unknown): PushInput => {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) throw invalidBody()
  const obj = body as Record<string, unknown>
  const input = {} as PushInput
  let total = 0
  for (const table of SYNC_TABLES) {
    const value = obj[table]
    if (value === undefined) {
      input[table] = []
    } else if (Array.isArray(value)) {
      input[table] = value
      total += value.length
    } else {
      throw invalidBody()
    }
  }
  if (total > MAX_PUSH_ROWS) {
    throw new ApiError(400, 'too_many_rows', `한 번에 보낼 수 있는 양(${MAX_PUSH_ROWS}행)을 넘었어요`)
  }
  return input
}

type Accepted = { [K in SyncTable]: RowOf[K][] }

/** 검사 → 사전 조회(소유자·날짜 충돌) → 하나의 트랜잭션으로 upsert */
export const applyPush = async (
  db: Db,
  userId: string,
  input: PushInput,
  now: Date,
): Promise<PushResult> => {
  const rejected: Rejection[] = []
  const ignored: string[] = []
  const accepted: Accepted = { exercises: [], workouts: [], workout_exercises: [], sets: [] }

  // 1. 행별 값 검사 + 같은 배치 안의 같은 id는 updated_at이 가장 늦은 것만 남김
  for (const table of SYNC_TABLES) {
    const byId = new Map<string, RowOf[typeof table]>()
    for (const raw of input[table]) {
      const result = validateRow(table, raw, now)
      if (!result.ok) {
        rejected.push(result.rejection)
        continue
      }
      const row = result.row
      const prev = byId.get(row.id)
      if (!prev) {
        byId.set(row.id, row)
      } else if (prev.updated_at < row.updated_at) {
        ignored.push(prev.rawId)
        byId.set(row.id, row)
      } else {
        ignored.push(row.rawId)
      }
    }
    ;(accepted[table] as RowOf[typeof table][]) = [...byId.values()]
  }

  // 2. 사전 조회: 같은 id가 이미 있는데 소유자가 다르면 forbidden (기본 종목 포함)
  const owners = await Promise.all(
    SYNC_TABLES.map((table) =>
      accepted[table].length === 0
        ? Promise.resolve([] as { id: string; user_id: string | null }[])
        : db.query<{ id: string; user_id: string | null }>(
            `SELECT id::text AS id, user_id FROM ${DB_TABLE[table]} WHERE id = ANY($1::uuid[])`,
            [accepted[table].map((r) => r.id)],
          ),
    ),
  )
  SYNC_TABLES.forEach((table, i) => {
    const ownerById = new Map(owners[i]!.map((r) => [r.id, r.user_id]))
    ;(accepted[table] as RowOf[typeof table][]) = accepted[table].filter((row) => {
      if (ownerById.has(row.id) && ownerById.get(row.id) !== userId) {
        rejected.push({ table, id: row.rawId, code: 'forbidden', message: MSG.forbidden })
        return false
      }
      return true
    })
  })

  // 2-1. workouts: 같은 사용자·같은 날짜에 다른 id가 있으면 workout_date_conflict (배치 안에서는 먼저 나온 것만)
  if (accepted.workouts.length > 0) {
    const existing = await db.query<{ id: string; workout_date: string }>(
      `SELECT id::text AS id, workout_date::text AS workout_date FROM workout_workouts
       WHERE user_id = $1 AND workout_date = ANY($2::date[])`,
      [userId, [...new Set(accepted.workouts.map((r) => r.workout_date))]],
    )
    const idByDate = new Map(existing.map((r) => [r.workout_date, r.id]))
    accepted.workouts = accepted.workouts.filter((row) => {
      const owner = idByDate.get(row.workout_date)
      if (owner !== undefined && owner !== row.id) {
        rejected.push({
          table: 'workouts',
          id: row.rawId,
          code: 'workout_date_conflict',
          message: MSG.dateConflict,
        })
        return false
      }
      idByDate.set(row.workout_date, row.id)
      return true
    })
  }

  // 3. 하나의 트랜잭션: 사용자별 advisory lock → exercises → workouts → workout_exercises → sets
  const tables = SYNC_TABLES.filter((t) => accepted[t].length > 0)
  const applied: string[] = []
  if (tables.length > 0) {
    const queries: DbQuery[] = [
      { text: 'SELECT pg_advisory_xact_lock(hashtextextended($1, 0))', params: [userId] },
      ...tables.map((table) => ({
        text: UPSERT_SQL[table],
        params: [userId, JSON.stringify(accepted[table].map(({ rawId: _, ...row }) => row))],
      })),
    ]
    const results = await db.transaction(queries)

    // 4. RETURNING된 id = applied, 나머지 = ignored
    tables.forEach((table, i) => {
      const returned = new Set((results[i + 1] as { id: string }[]).map((r) => r.id))
      for (const row of accepted[table]) {
        if (returned.has(row.id)) applied.push(row.rawId)
        else ignored.push(row.rawId)
      }
    })
  }

  return { applied, ignored, rejected }
}

/** POST /v1/workout/sync/push */
export const syncPush = async (c: Context<AppEnv>) => {
  let body: unknown
  try {
    body = await c.req.json()
  } catch {
    throw invalidBody()
  }
  const input = parsePushBody(body)
  const result = await applyPush(c.var.getDb(), c.get('userId'), input, new Date())
  return c.json(result)
}
