import { createMiddleware } from 'hono/factory'
import { createRemoteJWKSet, jwtVerify, type JWTVerifyGetKey } from 'jose'
import type { AppEnv } from '../env'
import { ApiError } from '../lib/errors'

/**
 * Neon Auth가 발급한 JWT를 검증하고 `c.get('userId')`를 채운다.
 *
 * 근거: https://neon.com/docs/auth/guides/plugins/jwt
 * - 공개키(JWKS): `<NEON_AUTH_URL>/.well-known/jwks.json`
 * - 발급자(iss): NEON_AUTH_URL의 origin
 * - 알고리즘: EdDSA (Ed25519)
 */
export const createAuthMiddleware = (getKeys: (authUrl: string) => JWTVerifyGetKey) =>
  createMiddleware<AppEnv>(async (c, next) => {
    const authUrl = c.env.NEON_AUTH_URL
    if (!authUrl) {
      throw new ApiError(500, 'auth_not_configured', '인증이 설정되지 않았어요')
    }
    const token = c.req.header('Authorization')?.match(/^Bearer (.+)$/)?.[1]
    if (!token) throw new ApiError(401, 'unauthorized', '로그인이 필요해요')

    try {
      const { payload } = await jwtVerify(token, getKeys(authUrl), {
        issuer: new URL(authUrl).origin,
      })
      if (!payload.sub) throw new Error('sub 없음')
      c.set('userId', payload.sub)
    } catch {
      throw new ApiError(401, 'unauthorized', '로그인이 만료됐어요')
    }
    await next()
  })

// JWKS는 Worker 인스턴스 안에서 재사용한다(jose가 내부적으로 캐시).
const jwksCache = new Map<string, JWTVerifyGetKey>()

/** 실제 서버용: NEON_AUTH_URL의 JWKS를 원격으로 읽는다. */
export const remoteKeys = (authUrl: string): JWTVerifyGetKey => {
  let keys = jwksCache.get(authUrl)
  if (!keys) {
    keys = createRemoteJWKSet(new URL(`${authUrl.replace(/\/$/, '')}/.well-known/jwks.json`))
    jwksCache.set(authUrl, keys)
  }
  return keys
}

/** `/v1/*` 처럼 로그인이 필요한 경로에 붙인다. */
export const requireAuth = createAuthMiddleware(remoteKeys)
