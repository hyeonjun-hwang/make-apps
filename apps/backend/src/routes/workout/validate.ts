/**
 * push 행 검사 (ARCHITECTURE §3.2 "행 거부 규칙").
 * DB CHECK 제약과 같은 기준으로 미리 걸러서, CHECK 위반으로 트랜잭션 전체가 깨지는 일이 없게 한다.
 */

export const SYNC_TABLES = ['exercises', 'workouts', 'workout_exercises', 'sets'] as const
export type SyncTable = (typeof SYNC_TABLES)[number]

export const BODY_PARTS = ['chest', 'back', 'legs', 'shoulders', 'arms', 'abs', 'other'] as const
export const RECORD_TYPES = ['weight_reps', 'reps_only'] as const

export type Rejection = { table: SyncTable; id: string | null; code: string; message: string }

export const MSG = {
  generic: '저장할 수 없는 값이 있어요',
  exercise: '운동 이름·부위·기록 방식을 확인해 주세요',
  workout: '날짜나 메모를 확인해 주세요',
  futureDate: '미래 날짜는 기록할 수 없어요',
  position: '순서 값이 올바르지 않아요',
  set: '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요',
  forbidden: '수정할 수 없는 기록이에요',
  dateConflict: '같은 날짜의 기록이 이미 있어요',
} as const

type Common = {
  /** 소문자로 맞춘 UUID (DB 비교용) */
  id: string
  /** 앱이 보낸 id 그대로 (applied/ignored 응답용) */
  rawId: string
  created_at: string
  updated_at: string
  deleted_at: string | null
}
export type ExerciseRow = Common & {
  name: string
  body_part: string
  record_type: string
  is_hidden: boolean
}
export type WorkoutRow = Common & { workout_date: string; memo: string | null }
export type WorkoutExerciseRow = Common & {
  workout_id: string
  exercise_id: string
  position: number
}
export type SetRow = Common & {
  workout_exercise_id: string
  position: number
  weight_kg: number | null
  reps: number | null
  is_completed: boolean
}
export type RowOf = {
  exercises: ExerciseRow
  workouts: WorkoutRow
  workout_exercises: WorkoutExerciseRow
  sets: SetRow
}

export type ValidationResult<T> = { ok: true; row: T } | { ok: false; rejection: Rejection }

class Reject extends Error {
  constructor(readonly code: string, message: string) {
    super(message)
  }
}
const fail = (message: string, code = 'invalid_value'): never => {
  throw new Reject(code, message)
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export const isUuid = (v: unknown): v is string => typeof v === 'string' && UUID_RE.test(v)

const pad = (n: number, width = 2) => String(n).padStart(width, '0')

const daysInMonth = (year: number, month: number) => new Date(Date.UTC(year, month, 0)).getUTCDate()

/** 'YYYY-MM-DD'이고 실제로 있는 날짜인지 */
export const isValidDate = (v: unknown): v is string => {
  if (typeof v !== 'string') return false
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v)
  if (!m) return false
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])]
  return y >= 1 && mo >= 1 && mo <= 12 && d >= 1 && d <= daysInMonth(y, mo)
}

const TS_RE =
  /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d{1,9})?(Z|[+-](\d{2}):(\d{2}))$/

/** ISO-8601 시각을 검사해 `YYYY-MM-DDTHH:mm:ss.sssZ`(UTC, 밀리초)로 바꾼다. 틀리면 null. */
export const parseTimestamp = (v: unknown): string | null => {
  if (typeof v !== 'string') return null
  const m = TS_RE.exec(v)
  if (!m) return null
  if (!isValidDate(`${m[1]}-${m[2]}-${m[3]}`)) return null
  if (Number(m[4]) > 23 || Number(m[5]) > 59 || Number(m[6]) > 59) return null
  if (m[9] !== undefined && (Number(m[9]) > 23 || Number(m[10]) > 59)) return null
  const ms = Date.parse(v)
  if (Number.isNaN(ms)) return null
  const date = new Date(ms)
  const year = date.getUTCFullYear()
  if (year < 1 || year > 9999) return null
  return date.toISOString()
}

/** Postgres text/jsonb에 그대로 넣을 수 있는 문자열인지 (NUL·깨진 서로게이트 금지) */
const isStorableString = (v: string) => !v.includes('\u0000') && v.isWellFormed()

/** Postgres char_length와 같은 기준(코드 포인트 수) */
const charLength = (v: string) => [...v].length

const isIntIn = (v: unknown, min: number, max: number): v is number =>
  typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max

const optionalBool = (v: unknown, fallback: boolean): boolean => {
  if (v === undefined) return fallback
  if (typeof v !== 'boolean') fail(MSG.generic)
  return v as boolean
}

const uuidField = (v: unknown): string => {
  if (!isUuid(v)) fail(MSG.generic)
  return (v as string).toLowerCase()
}

/** 서버 UTC 오늘 + days 를 'YYYY-MM-DD'로 */
export const utcDatePlusDays = (now: Date, days: number) => {
  const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + days))
  return `${pad(d.getUTCFullYear(), 4)}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`
}

const MAX_CLOCK_SKEW_MS = 10 * 60 * 1000

const validateCommon = (raw: Record<string, unknown>, now: Date) => {
  const created_at = parseTimestamp(raw.created_at)
  const updated_at = parseTimestamp(raw.updated_at)
  if (!created_at || !updated_at) fail(MSG.generic)
  if (Date.parse(updated_at!) > now.getTime() + MAX_CLOCK_SKEW_MS) fail(MSG.generic)
  let deleted_at: string | null = null
  if (raw.deleted_at !== undefined && raw.deleted_at !== null) {
    deleted_at = parseTimestamp(raw.deleted_at)
    if (!deleted_at) fail(MSG.generic)
  }
  return { created_at: created_at!, updated_at: updated_at!, deleted_at }
}

const validators: {
  [K in SyncTable]: (raw: Record<string, unknown>, now: Date) => Omit<RowOf[K], keyof Common>
} = {
  exercises: (raw) => {
    const name = raw.name
    if (typeof name !== 'string' || !isStorableString(name)) fail(MSG.exercise)
    const trimmed = (name as string).trim()
    const len = charLength(trimmed)
    if (len < 1 || len > 30) fail(MSG.exercise)
    if (!(BODY_PARTS as readonly unknown[]).includes(raw.body_part)) fail(MSG.exercise)
    if (!(RECORD_TYPES as readonly unknown[]).includes(raw.record_type)) fail(MSG.exercise)
    return {
      name: trimmed,
      body_part: raw.body_part as string,
      record_type: raw.record_type as string,
      is_hidden: optionalBool(raw.is_hidden, false),
    }
  },

  workouts: (raw, now) => {
    if (!isValidDate(raw.workout_date)) fail(MSG.workout)
    const workout_date = raw.workout_date as string
    let memo: string | null = null
    if (raw.memo !== undefined && raw.memo !== null) {
      if (typeof raw.memo !== 'string' || !isStorableString(raw.memo)) fail(MSG.workout)
      if (charLength(raw.memo as string) > 1000) fail(MSG.workout)
      memo = raw.memo as string
    }
    // 'YYYY-MM-DD' 문자열은 사전순 = 날짜순
    if (workout_date > utcDatePlusDays(now, 1)) fail(MSG.futureDate)
    return { workout_date, memo }
  },

  workout_exercises: (raw) => {
    const workout_id = uuidField(raw.workout_id)
    const exercise_id = uuidField(raw.exercise_id)
    if (!isIntIn(raw.position, 0, 999)) fail(MSG.position)
    return { workout_id, exercise_id, position: raw.position as number }
  },

  sets: (raw) => {
    const workout_exercise_id = uuidField(raw.workout_exercise_id)
    if (!isIntIn(raw.position, 0, 999)) fail(MSG.position)

    const w = raw.weight_kg ?? null
    if (w !== null) {
      if (typeof w !== 'number' || !Number.isFinite(w) || w < 0 || w > 999.75) fail(MSG.set)
      if (!Number.isInteger((w as number) * 4)) fail(MSG.set)
    }
    const reps = raw.reps ?? null
    if (reps !== null && !isIntIn(reps, 1, 999)) fail(MSG.set)
    const is_completed = optionalBool(raw.is_completed, false)
    if (is_completed && reps === null) fail(MSG.set)
    return {
      workout_exercise_id,
      position: raw.position as number,
      weight_kg: w as number | null,
      reps: reps as number | null,
      is_completed,
    }
  },
}

/** push로 받은 행 하나를 검사한다. 통과하면 DB에 넣을 형태로 정리된 행을 돌려준다. */
export const validateRow = <K extends SyncTable>(
  table: K,
  raw: unknown,
  now: Date,
): ValidationResult<RowOf[K]> => {
  const obj =
    raw !== null && typeof raw === 'object' && !Array.isArray(raw)
      ? (raw as Record<string, unknown>)
      : undefined
  const rawIdValue = obj?.id
  const reportedId = typeof rawIdValue === 'string' ? rawIdValue : null
  try {
    if (!obj || !isUuid(rawIdValue)) fail(MSG.generic)
    const common = validateCommon(obj!, now)
    const specific = validators[table](obj!, now)
    const row = {
      id: (rawIdValue as string).toLowerCase(),
      rawId: rawIdValue as string,
      ...common,
      ...specific,
    } as RowOf[K]
    return { ok: true, row }
  } catch (e) {
    if (e instanceof Reject) {
      return { ok: false, rejection: { table, id: reportedId, code: e.code, message: e.message } }
    }
    throw e
  }
}
