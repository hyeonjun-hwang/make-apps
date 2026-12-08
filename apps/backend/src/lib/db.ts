import { neon } from '@neondatabase/serverless'
import type { Bindings } from '../env'
import { ApiError } from './errors'

/** 트랜잭션 안에서 실행할 쿼리 하나 (`$1`, `$2` 자리표시자 + 값) */
export type DbQuery = { text: string; params?: unknown[] }

/**
 * DB 접근 인터페이스. 라우트는 이것만 쓴다.
 * - 실제 서버: Neon HTTP 드라이버(`neonDb`)
 * - 테스트: PGlite(WASM Postgres) 구현을 주입한다(test/helpers.ts)
 */
export interface Db {
  /** 쿼리 하나를 실행하고 행 목록을 돌려준다. */
  query<T = Record<string, unknown>>(text: string, params?: unknown[]): Promise<T[]>
  /** 여러 쿼리를 하나의 (비대화형) 트랜잭션으로 실행한다. 하나라도 실패하면 전부 롤백. */
  transaction(queries: DbQuery[]): Promise<unknown[][]>
}

/** 요청의 env로 Db를 만드는 함수. createApp에 주입한다. */
export type DbFactory = (env: Bindings) => Db

/**
 * Neon Postgres. Workers에서는 요청마다 끝나는 HTTP 드라이버를 쓴다.
 * DATABASE_URL이 없으면 503 `db_not_configured`.
 */
export const neonDb: DbFactory = (env) => {
  if (!env.DATABASE_URL) {
    throw new ApiError(503, 'db_not_configured', 'DB가 설정되지 않았어요')
  }
  const sql = neon(env.DATABASE_URL)
  return {
    query: async <T>(text: string, params: unknown[] = []) =>
      (await sql.query(text, params)) as T[],
    transaction: async (queries) =>
      (await sql.transaction(queries.map((q) => sql.query(q.text, q.params ?? [])))) as unknown[][],
  }
}
