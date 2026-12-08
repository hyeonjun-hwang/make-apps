import { PGlite } from '@electric-sql/pglite'
import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT, type JWTVerifyGetKey } from 'jose'
import migrationSql from '../migrations/0001_workout.sql?raw'
import { createApp } from '../src/app'
import type { Bindings } from '../src/env'
import type { Db } from '../src/lib/db'

export { migrationSql }

export const AUTH_URL = 'https://ep-test.neonauth.example.com/neondb/auth'
export const baseEnv: Bindings = { APP_ENV: 'test', NEON_AUTH_URL: AUTH_URL }

/** 실제 Neon과 같은 모양의 neon_auth 스키마 스텁 (id는 uuid, 자식은 ON DELETE CASCADE) */
export const NEON_AUTH_STUB_SQL = `
CREATE SCHEMA neon_auth;
CREATE TABLE neon_auth."user" (id uuid PRIMARY KEY, email text);
CREATE TABLE neon_auth.session (id uuid, "userId" uuid REFERENCES neon_auth."user"(id) ON DELETE CASCADE);
CREATE TABLE neon_auth.account (id uuid, "userId" uuid REFERENCES neon_auth."user"(id) ON DELETE CASCADE);
`

/** PGlite를 Db 인터페이스로 감싼다. */
export const pgliteDb = (pg: PGlite): Db => ({
  query: async <T>(text: string, params: unknown[] = []) =>
    (await pg.query<T>(text, params)).rows,
  transaction: (queries) =>
    pg.transaction(async (tx) => {
      const results: unknown[][] = []
      for (const q of queries) results.push((await tx.query(q.text, q.params ?? [])).rows)
      return results
    }),
})

/** 새 메모리 DB: neon_auth 스텁 + 0001_workout.sql 적용 */
export const createTestDb = async () => {
  const pg = new PGlite()
  await pg.exec(NEON_AUTH_STUB_SQL)
  await pg.exec(migrationSql)
  return { pg, db: pgliteDb(pg) }
}

/** EdDSA 키 한 쌍으로 토큰 발급 + 검증 키 */
export const createKeys = async () => {
  const { publicKey, privateKey } = await generateKeyPair('EdDSA', { crv: 'Ed25519' })
  const jwks = createLocalJWKSet({ keys: [{ ...(await exportJWK(publicKey)), alg: 'EdDSA' }] })
  const sign = (sub: string) =>
    new SignJWT({ email: 'me@example.com' })
      .setProtectedHeader({ alg: 'EdDSA' })
      .setSubject(sub)
      .setIssuer(new URL(AUTH_URL).origin)
      .setAudience(new URL(AUTH_URL).origin)
      .setIssuedAt()
      .setExpirationTime('15m')
      .sign(privateKey)
  return { jwks, sign }
}

/** 테스트용 앱: PGlite DB + 로컬 키. 요청 헬퍼 포함. */
export const createTestApp = async (envOverrides: Partial<Bindings> = {}) => {
  const { pg, db } = await createTestDb()
  const { jwks, sign } = await createKeys()
  const app = createApp({ dbFactory: () => db, getKeys: (): JWTVerifyGetKey => jwks })
  const env: Bindings = { ...baseEnv, ...envOverrides }

  const request = async (
    method: string,
    path: string,
    { userId, body, envOverride }: { userId?: string; body?: unknown; envOverride?: Partial<Bindings> } = {},
  ) => {
    const headers: Record<string, string> = {}
    if (userId) headers.Authorization = `Bearer ${await sign(userId)}`
    if (body !== undefined) headers['Content-Type'] = 'application/json'
    return app.request(
      path,
      { method, headers, body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body) },
      { ...env, ...envOverride },
    )
  }

  return { app, pg, db, env, request, sign }
}

let counter = 0
/** 테스트마다 다른 사용자 UUID (실제 JWT sub도 UUID) */
export const newUserId = () => {
  counter += 1
  return `00000000-0000-4000-a000-${String(counter).padStart(12, '0')}`
}

let idCounter = 0
/** 행 id용 UUID */
export const newId = () => {
  idCounter += 1
  return `10000000-0000-4000-8000-${String(idCounter).padStart(12, '0')}`
}

export const iso = (ms: number) => new Date(ms).toISOString()
