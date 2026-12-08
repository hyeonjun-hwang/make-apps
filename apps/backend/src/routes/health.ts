import { Hono } from 'hono'
import type { AppEnv } from '../env'

export const health = new Hono<AppEnv>()

/** 서버가 살아 있는지. 로그인·DB 없이 항상 응답한다. */
health.get('/', (c) =>
  c.json({ status: 'ok', env: c.env.APP_ENV ?? 'unknown', time: new Date().toISOString() }),
)

/** DB 연결까지 확인. */
health.get('/db', async (c) => {
  await c.var.getDb().query('SELECT 1')
  return c.json({ status: 'ok' })
})
