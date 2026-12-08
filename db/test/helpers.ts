import { readdirSync, readFileSync } from 'node:fs'
import { PGlite } from '@electric-sql/pglite'

const migrationsDir = new URL('../migrations/', import.meta.url)

/** migrations/*.sql 전부 (migrate.mjs와 같은 이름순) */
export const MIGRATIONS = readdirSync(migrationsDir)
  .filter((f) => f.endsWith('.sql'))
  .sort()
  .map((name) => ({ name, sql: readFileSync(new URL(name, migrationsDir), 'utf8') }))

const migration = (prefix: string) => MIGRATIONS.find((m) => m.name.startsWith(prefix))!.sql
export const MIGRATION_0001 = migration('0001_')
export const MIGRATION_0002 = migration('0002_')

/**
 * Neon Data API를 켰을 때 생기는 것들의 스텁 (ARCHITECTURE §9.7):
 * - 역할 authenticated / anonymous
 * - auth.user_id(): request.jwt.claims GUC의 sub (pg_session_jwt 대신)
 *   실제 Neon과 같게 **auth 스키마 USAGE는 주지 않는다**(cloud_admin 소유, nspacl NULL). 함수 EXECUTE만 PUBLIC 기본값.
 *   → SECURITY INVOKER plpgsql 함수 안의 auth.user_id()는 실제처럼 "permission denied for schema auth"가 난다.
 * - neon_auth 스키마(실제와 같은 uuid id + ON DELETE CASCADE)
 * - schema_migrations (migrate.mjs와 같은 CREATE 문)
 */
export const DATA_API_STUB_SQL = `
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE anonymous NOLOGIN;

CREATE SCHEMA auth;
CREATE FUNCTION auth.user_id() RETURNS text LANGUAGE sql STABLE AS
  $$ SELECT NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub' $$;
GRANT EXECUTE ON FUNCTION auth.user_id() TO authenticated, anonymous;

CREATE SCHEMA neon_auth;
CREATE TABLE neon_auth."user" (id uuid PRIMARY KEY, email text);
CREATE TABLE neon_auth.session (id uuid, "userId" uuid REFERENCES neon_auth."user"(id) ON DELETE CASCADE);
CREATE TABLE neon_auth.account (id uuid, "userId" uuid REFERENCES neon_auth."user"(id) ON DELETE CASCADE);

CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now());
`

/** Neon 콘솔 "Grant public schema access" 체크박스가 실행하는 문장 (§9.0) */
export const CONSOLE_GRANTS_SQL = `
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, UPDATE, INSERT, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, UPDATE, INSERT, DELETE ON TABLES TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
`

export type DbVariant = 'clean' | 'console-grants'
export const VARIANTS: DbVariant[] = ['clean', 'console-grants']

/**
 * 빈 DB → 스텁 → 0001 → (체크박스 시뮬레이션) → 0002 → 나머지 마이그레이션 전부.
 * `upTo`를 주면 그 이름까지만 적용한다(회귀 테스트용).
 */
export const createDb = async (variant: DbVariant = 'clean', { upTo }: { upTo?: string } = {}) => {
  const pg = new PGlite()
  await pg.exec(DATA_API_STUB_SQL)
  for (const m of MIGRATIONS) {
    if (upTo !== undefined && m.name > upTo) break
    if (variant === 'console-grants' && m.name.startsWith('0002_')) await pg.exec(CONSOLE_GRANTS_SQL)
    await pg.exec(m.sql)
    await pg.query('INSERT INTO schema_migrations (name) VALUES ($1)', [m.name])
  }
  return pg
}

export type Role = 'authenticated' | 'anonymous'

/**
 * Data API 요청처럼 실행: SET ROLE <role> + request.jwt.claims(sub).
 * sub가 null이면 클레임 없음(토큰 없는 요청과 같음).
 */
export const asRole = async <T>(
  pg: PGlite,
  role: Role,
  sub: string | null,
  fn: () => Promise<T>,
): Promise<T> => {
  const claims = sub === null ? '' : JSON.stringify({ sub, role })
  await pg.query(`SELECT set_config('request.jwt.claims', $1, false)`, [claims])
  await pg.exec(`SET ROLE ${role}`)
  try {
    return await fn()
  } finally {
    await pg.exec('RESET ROLE')
    await pg.query(`SELECT set_config('request.jwt.claims', '', false)`)
  }
}

export const asUser = <T>(pg: PGlite, sub: string | null, fn: () => Promise<T>) =>
  asRole(pg, 'authenticated', sub, fn)

export type PushResult = {
  applied: string[]
  ignored: string[]
  rejected: { table: string; id: string | null; code: string; message: string }[]
}

export type Row = Record<string, unknown> & { id: string; server_seq: number }
export type PullResult = {
  changes: { exercises: Row[]; workouts: Row[]; workout_exercises: Row[]; sets: Row[] }
  next_cursor: number
  has_more: boolean
}

/** authenticated 사용자로 RPC 호출 (Data API의 POST /rpc/<fn>과 같음) */
export const rpc = async <T>(pg: PGlite, sub: string | null, sql: string, params: unknown[] = []) =>
  asUser(pg, sub, async () => (await pg.query<{ r: T }>(sql, params)).rows[0]!.r)

export const push = (pg: PGlite, sub: string | null, rows: unknown) =>
  rpc<PushResult>(pg, sub, 'SELECT public.workout_sync_push($1::jsonb) AS r', [JSON.stringify(rows)])

export const pull = (pg: PGlite, sub: string | null, since = 0, lim = 500) =>
  rpc<PullResult>(pg, sub, 'SELECT public.workout_sync_pull($1::bigint, $2::int) AS r', [since, lim])

export const deleteMyAccount = (pg: PGlite, sub: string | null) =>
  rpc<{ deleted: boolean }>(pg, sub, 'SELECT public.delete_my_account() AS r')

/** Postgres 오류의 SQLSTATE·detail을 꺼낸다 */
export const pgError = async (p: Promise<unknown>) => {
  try {
    await p
  } catch (e) {
    const err = e as { code?: string; detail?: string; message: string }
    return { code: err.code, detail: err.detail, message: err.message }
  }
  throw new Error('오류가 날 줄 알았는데 성공했어요')
}

let userCounter = 0
/** 테스트마다 다른 사용자 UUID (실제 JWT sub도 UUID) */
export const newUserId = () => {
  userCounter += 1
  return `00000000-0000-4000-a000-${String(userCounter).padStart(12, '0')}`
}

let idCounter = 0
export const newId = () => {
  idCounter += 1
  return `10000000-0000-4000-8000-${String(idCounter).padStart(12, '0')}`
}

export const T0 = Date.parse('2026-11-01T10:00:00.000Z')
export const at = (offsetMs = 0) => new Date(T0 + offsetMs).toISOString()

/** 서버 UTC 오늘 기준 날짜 'YYYY-MM-DD' */
export const utcDay = (offsetDays = 0) => {
  const now = new Date()
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + offsetDays))
    .toISOString()
    .slice(0, 10)
}

const times = (updatedOffset = 0) => ({
  created_at: at(0),
  updated_at: at(updatedOffset),
  deleted_at: null as string | null,
})

export const DEFAULT_EXERCISE_ID = 'e0000000-0000-4000-8000-000000000001'

export const exerciseRow = (over: Record<string, unknown> = {}) => ({
  id: newId(),
  name: '케이블 풀오버',
  body_part: 'back',
  record_type: 'weight_reps',
  is_hidden: false,
  ...times(),
  ...over,
})

let dayCounter = 0
/** 겹치지 않는 과거 날짜 */
export const pastDay = () => {
  dayCounter += 1
  return utcDay(-dayCounter - 1)
}

export const workoutRow = (over: Record<string, unknown> = {}) => ({
  id: newId(),
  workout_date: pastDay(),
  memo: null as string | null,
  ...times(),
  ...over,
})

export const workoutExerciseRow = (over: Record<string, unknown> = {}) => ({
  id: newId(),
  workout_id: newId(),
  exercise_id: DEFAULT_EXERCISE_ID,
  position: 0,
  ...times(),
  ...over,
})

export const setRow = (over: Record<string, unknown> = {}) => ({
  id: newId(),
  workout_exercise_id: newId(),
  position: 0,
  weight_kg: 42.5,
  reps: 10,
  is_completed: true,
  ...times(),
  ...over,
})
