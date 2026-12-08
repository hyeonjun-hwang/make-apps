import { newId } from './helpers'

export const T0 = Date.parse('2026-11-01T10:00:00.000Z')
export const at = (offsetMs = 0) => new Date(T0 + offsetMs).toISOString()

/** 서버 UTC 오늘 기준 날짜 'YYYY-MM-DD' */
export const utcDay = (offsetDays = 0) => {
  const now = new Date()
  const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + offsetDays))
  return d.toISOString().slice(0, 10)
}

const times = (updatedOffset = 0) => ({
  created_at: at(0),
  updated_at: at(updatedOffset),
  deleted_at: null as string | null,
})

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
  exercise_id: 'e0000000-0000-4000-8000-000000000001',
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

export const DEFAULT_EXERCISE_ID = 'e0000000-0000-4000-8000-000000000001'
