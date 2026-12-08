import type { Context } from 'hono'
import type { AppEnv } from '../../env'
import type { Db } from '../../lib/db'
import { ApiError } from '../../lib/errors'
import { SYNC_TABLES, type SyncTable } from './validate'

export const DEFAULT_PULL_LIMIT = 500
export const MAX_PULL_LIMIT = 500

export type PullResult = {
  changes: Record<SyncTable, Record<string, unknown>[]>
  next_cursor: number
  has_more: boolean
}

/** 시각은 드라이버와 상관없이 항상 `YYYY-MM-DDTHH:mm:ss.sssZ`(UTC) 문자열로 꺼낸다. */
const ts = (col: string) =>
  `'${col}', to_char(${col} AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')`
const tsCols = `${ts('created_at')}, ${ts('updated_at')},
  'deleted_at', CASE WHEN deleted_at IS NULL THEN NULL
                ELSE to_char(deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') END`

/** 테이블별 §3.1 행 형식(JSON). weight_kg는 float8, workout_date는 text, server_seq는 숫자. */
const ROW_JSON: Record<SyncTable, string> = {
  exercises: `json_build_object('id', id, 'user_id', user_id, 'name', name, 'body_part', body_part,
    'record_type', record_type, 'is_hidden', is_hidden, ${tsCols}, 'server_seq', server_seq)`,
  workouts: `json_build_object('id', id, 'user_id', user_id, 'workout_date', workout_date::text, 'memo', memo,
    ${tsCols}, 'server_seq', server_seq)`,
  workout_exercises: `json_build_object('id', id, 'user_id', user_id, 'workout_id', workout_id,
    'exercise_id', exercise_id, 'position', position, ${tsCols}, 'server_seq', server_seq)`,
  sets: `json_build_object('id', id, 'user_id', user_id, 'workout_exercise_id', workout_exercise_id,
    'position', position, 'weight_kg', weight_kg::float8, 'reps', reps, 'is_completed', is_completed,
    ${tsCols}, 'server_seq', server_seq)`,
}

const FROM: Record<SyncTable, string> = {
  exercises: 'workout_exercises WHERE (user_id = $1 OR user_id IS NULL)',
  workouts: 'workout_workouts WHERE user_id = $1',
  workout_exercises: 'workout_workout_exercises WHERE user_id = $1',
  sets: 'workout_sets WHERE user_id = $1',
}

/**
 * 테이블마다 `server_seq > since ORDER BY server_seq LIMIT limit+1`을 구해 합치고 seq 순으로 limit+1개.
 * 한 문장(UNION ALL)으로 실행해 4개 테이블을 같은 스냅샷에서 읽는다
 * (테이블을 따로 읽으면 그 사이 커밋된 push 때문에 커서가 행을 건너뛸 수 있음).
 */
const PULL_SQL = `
SELECT tbl, seq, row FROM (
${SYNC_TABLES.map(
  (t) => `  (SELECT '${t}' AS tbl, server_seq AS seq, ${ROW_JSON[t]} AS row
   FROM ${FROM[t]} AND server_seq > $2::bigint ORDER BY server_seq LIMIT $3::int)`,
).join('\n  UNION ALL\n')}
) AS changes
ORDER BY seq
LIMIT $3::int`

export const pullChanges = async (
  db: Db,
  userId: string,
  since: number,
  limit: number,
): Promise<PullResult> => {
  const rows = await db.query<{ tbl: SyncTable; seq: unknown; row: unknown }>(PULL_SQL, [
    userId,
    String(since),
    limit + 1,
  ])
  const has_more = rows.length > limit
  const page = rows.slice(0, limit)

  const changes: PullResult['changes'] = { exercises: [], workouts: [], workout_exercises: [], sets: [] }
  for (const r of page) {
    // 드라이버에 따라 json이 문자열로 올 수도 있다.
    const row = (typeof r.row === 'string' ? JSON.parse(r.row) : r.row) as Record<string, unknown>
    row.server_seq = Number(row.server_seq)
    changes[r.tbl].push(row)
  }
  const last = page.at(-1)
  return { changes, next_cursor: last ? Number(last.seq) : since, has_more }
}

const invalidQuery = () => new ApiError(400, 'invalid_query', '요청 값이 올바르지 않아요')

/** `since`(0 이상 정수, 기본 0), `limit`(1~500, 기본 500) */
export const parsePullQuery = (since: string | undefined, limit: string | undefined) => {
  const parseInt = (v: string | undefined, fallback: number) => {
    if (v === undefined) return fallback
    if (!/^\d{1,16}$/.test(v)) throw invalidQuery()
    const n = Number(v)
    if (!Number.isSafeInteger(n)) throw invalidQuery()
    return n
  }
  const s = parseInt(since, 0)
  const l = parseInt(limit, DEFAULT_PULL_LIMIT)
  if (l < 1 || l > MAX_PULL_LIMIT) throw invalidQuery()
  return { since: s, limit: l }
}

/** GET /v1/workout/sync/pull?since=&limit= */
export const syncPull = async (c: Context<AppEnv>) => {
  const { since, limit } = parsePullQuery(c.req.query('since'), c.req.query('limit'))
  return c.json(await pullChanges(c.var.getDb(), c.get('userId'), since, limit))
}
