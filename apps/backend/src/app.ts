import { Hono } from 'hono'
import { logger } from 'hono/logger'
import type { JWTVerifyGetKey } from 'jose'
import type { AppEnv } from './env'
import type { Db, DbFactory } from './lib/db'
import { errorHandler, notFoundHandler } from './lib/errors'
import { createAuthMiddleware } from './middleware/auth'
import { health } from './routes/health'
import { me } from './routes/me'
import { privacy } from './routes/privacy'
import { workout } from './routes/workout'

export type AppDeps = {
  /** 요청 env로 DB를 만든다. 실제: neonDb, 테스트: PGlite */
  dbFactory: DbFactory
  /** JWT 검증 키. 실제: remoteKeys(JWKS), 테스트: 로컬 키 */
  getKeys: (authUrl: string) => JWTVerifyGetKey
}

/**
 * 라우트 조립.
 * - `/health`        누구나 (상태 확인)
 * - `/privacy/*`     누구나 (개인정보처리방침)
 * - `/v1/*`          로그인 필요 (Neon Auth JWT)
 * - 앱 전용 API는 `/v1/<앱 이름>/...` 아래에 routes/<앱 이름> 으로 추가한다.
 */
export const createApp = ({ dbFactory, getKeys }: AppDeps) => {
  const app = new Hono<AppEnv>()

  app.use(logger())

  // DB는 실제로 필요한 라우트에서 처음 부를 때 만든다(/health 는 DB 없이도 동작).
  app.use(async (c, next) => {
    let db: Db | undefined
    c.set('getDb', () => (db ??= dbFactory(c.env)))
    await next()
  })

  app.route('/health', health)
  app.route('/privacy', privacy)

  app.use('/v1/*', createAuthMiddleware(getKeys))
  app.route('/v1/me', me)
  app.route('/v1/workout', workout)

  app.onError(errorHandler)
  app.notFound(notFoundHandler)

  return app
}
