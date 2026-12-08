import type { Bindings } from '../env'
import type { Db } from './db'
import { ApiError } from './errors'
import { deleteUserDataQueries } from './user-data'

/** 계정 삭제: 앱 데이터 + 인증 사용자(Neon Auth)를 지운다. 이미 없는 사용자여도 성공(멱등). */
export interface AuthUserDeleter {
  deleteUserAndData(userId: string): Promise<void>
}

/**
 * 기본 경로: 하나의 트랜잭션에서 앱 데이터와 `neon_auth` 행(session, account, user)을 SQL로 삭제.
 * 실패하면 전부 롤백된다(→ 500, 앱에서 재시도).
 */
export class SqlAuthUserDeleter implements AuthUserDeleter {
  constructor(private readonly db: Db) {}

  async deleteUserAndData(userId: string): Promise<void> {
    // 파라미터에 타입 캐스트를 붙이지 않는다: 컬럼이 uuid든 text든 Postgres가 추론.
    await this.db.transaction([
      ...deleteUserDataQueries(userId),
      { text: 'DELETE FROM neon_auth.session WHERE "userId" = $1', params: [userId] },
      { text: 'DELETE FROM neon_auth.account WHERE "userId" = $1', params: [userId] },
      { text: 'DELETE FROM neon_auth."user" WHERE id = $1', params: [userId] },
    ])
  }
}

export type NeonApiConfig = { apiKey: string; projectId: string; branchId: string }

const authDeleteFailed = () =>
  new ApiError(502, 'auth_delete_failed', '계정 삭제 중 문제가 생겼어요. 잠시 후 다시 시도해 주세요')

/**
 * Neon API 경로: 앱 데이터를 트랜잭션으로 지운 뒤, Neon API로 인증 사용자를 삭제한다.
 * 2xx 또는 404면 성공. 그 외/네트워크 오류는 502 `auth_delete_failed`(데이터는 이미 삭제됨, 재시도 시 멱등).
 * https://api-docs.neon.tech/reference/deletebranchneonauthuser
 */
export class NeonApiAuthUserDeleter implements AuthUserDeleter {
  constructor(
    private readonly db: Db,
    private readonly config: NeonApiConfig,
    private readonly fetchFn: typeof fetch = (input, init) => fetch(input, init),
  ) {}

  async deleteUserAndData(userId: string): Promise<void> {
    await this.db.transaction(deleteUserDataQueries(userId))

    const { apiKey, projectId, branchId } = this.config
    const url =
      `https://console.neon.tech/api/v2/projects/${encodeURIComponent(projectId)}` +
      `/branches/${encodeURIComponent(branchId)}/auth/users/${encodeURIComponent(userId)}`
    let res: Response
    try {
      res = await this.fetchFn(url, {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${apiKey}`, Accept: 'application/json' },
      })
    } catch {
      throw authDeleteFailed()
    }
    if (res.ok || res.status === 404) return
    console.error(`Neon API 사용자 삭제 실패: HTTP ${res.status}`)
    throw authDeleteFailed()
  }
}

/** env에 NEON_API_KEY·NEON_PROJECT_ID·NEON_BRANCH_ID가 모두 있으면 Neon API 경로, 아니면 SQL 경로 */
export const createAuthUserDeleter = (env: Bindings, db: Db): AuthUserDeleter => {
  const { NEON_API_KEY: apiKey, NEON_PROJECT_ID: projectId, NEON_BRANCH_ID: branchId } = env
  if (apiKey && projectId && branchId) {
    return new NeonApiAuthUserDeleter(db, { apiKey, projectId, branchId })
  }
  return new SqlAuthUserDeleter(db)
}
