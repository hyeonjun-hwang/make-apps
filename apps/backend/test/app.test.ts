import { Hono } from 'hono'
import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from 'jose'
import { beforeAll, describe, expect, it } from 'vitest'
import app from '../src/index'
import type { AppEnv, Bindings } from '../src/env'
import { errorHandler } from '../src/lib/errors'
import { createAuthMiddleware } from '../src/middleware/auth'

const AUTH_URL = 'https://ep-test.neonauth.example.com/neondb/auth'
const env: Bindings = { APP_ENV: 'test', NEON_AUTH_URL: AUTH_URL }

describe('/health', () => {
  it('로그인 없이 상태를 돌려준다', async () => {
    const res = await app.request('/health', {}, env)
    expect(res.status).toBe(200)
    expect(await res.json()).toMatchObject({ status: 'ok', env: 'test' })
  })

  it('DB가 설정되지 않으면 /health/db는 503', async () => {
    const res = await app.request('/health/db', {}, env)
    expect(res.status).toBe(503)
    expect(await res.json()).toEqual({
      error: { code: 'db_not_configured', message: 'DB가 설정되지 않았어요' },
    })
  })
})

it('없는 주소는 404 JSON', async () => {
  const res = await app.request('/nope', {}, env)
  expect(res.status).toBe(404)
  expect(await res.json()).toMatchObject({ error: { code: 'not_found' } })
})

describe('인증 미들웨어', () => {
  let sign: (claims: { sub?: string; iss?: string; expiresIn?: string }) => Promise<string>
  let testApp: Hono<AppEnv>

  beforeAll(async () => {
    const { publicKey, privateKey } = await generateKeyPair('EdDSA', { crv: 'Ed25519' })
    const jwks = createLocalJWKSet({ keys: [{ ...(await exportJWK(publicKey)), alg: 'EdDSA' }] })
    sign = async ({ sub = 'user-1', iss = new URL(AUTH_URL).origin, expiresIn = '15m' }) =>
      new SignJWT({ email: 'me@example.com' })
        .setProtectedHeader({ alg: 'EdDSA' })
        .setSubject(sub)
        .setIssuer(iss)
        .setIssuedAt()
        .setExpirationTime(expiresIn)
        .sign(privateKey)

    testApp = new Hono<AppEnv>()
    testApp.use('/v1/*', createAuthMiddleware(() => jwks))
    testApp.get('/v1/me', (c) => c.json({ userId: c.get('userId') }))
    testApp.onError(errorHandler)
  })

  const call = (token?: string) =>
    testApp.request(
      '/v1/me',
      { headers: token ? { Authorization: `Bearer ${token}` } : {} },
      env,
    )

  it('올바른 토큰이면 userId를 채운다', async () => {
    const res = await call(await sign({}))
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ userId: 'user-1' })
  })

  it('토큰이 없으면 401', async () => {
    expect((await call()).status).toBe(401)
  })

  it('발급자가 다르거나 만료된 토큰은 401', async () => {
    expect((await call(await sign({ iss: 'https://evil.example.com' }))).status).toBe(401)
    expect((await call(await sign({ expiresIn: '-1m' }))).status).toBe(401)
  })

  it('실제 앱의 /v1/* 도 토큰 없이는 401', async () => {
    expect((await app.request('/v1/me', {}, env)).status).toBe(401)
  })
})
