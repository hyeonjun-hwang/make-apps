import { Hono } from 'hono'
import type { AppEnv } from '../env'
import { createAuthUserDeleter } from '../lib/auth-user-deleter'

export const me = new Hono<AppEnv>()

/** 로그인 확인용: 토큰의 사용자 ID를 돌려준다. */
me.get('/', (c) => c.json({ userId: c.get('userId') }))

/** 계정 삭제: 내 앱 데이터 + 인증 계정을 지운다. 이미 지워졌어도 200(멱등). */
me.delete('/', async (c) => {
  const deleter = createAuthUserDeleter(c.env, c.var.getDb())
  await deleter.deleteUserAndData(c.get('userId'))
  return c.json({ deleted: true })
})
