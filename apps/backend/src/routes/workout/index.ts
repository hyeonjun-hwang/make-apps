import { Hono } from 'hono'
import type { AppEnv } from '../../env'
import { syncPull } from './sync-pull'
import { syncPush } from './sync-push'

/** workout 앱 API: `/v1/workout/...` (로그인 필요) */
export const workout = new Hono<AppEnv>()

workout.post('/sync/push', syncPush)
workout.get('/sync/pull', syncPull)
