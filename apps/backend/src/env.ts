import type { Db } from './lib/db'

/**
 * Worker 환경변수 타입.
 * - 로컬: apps/backend/.env 에서 읽힌다 (wrangler dev가 자동으로 로드).
 * - 배포: 비밀값은 `npx wrangler secret put <이름>`, 비밀이 아닌 값은 wrangler.jsonc의 vars.
 */
export type Bindings = {
  /** dev | prod. 배포 기본값은 wrangler.jsonc의 vars, 로컬은 .env 값이 우선한다. */
  APP_ENV: string
  /** Neon Postgres 연결 문자열 (비밀값) */
  DATABASE_URL?: string
  /** Neon 콘솔 Auth 화면의 Auth URL. JWT 검증에 쓴다. */
  NEON_AUTH_URL?: string
  /** 개인정보처리방침 문의 이메일 (비밀 아님, wrangler.jsonc vars). 비어 있으면 안내 문구 표시 */
  PRIVACY_CONTACT_EMAIL?: string
  /** 개인정보처리방침의 데이터 저장 국가/지역 (비밀 아님, wrangler.jsonc vars) */
  PRIVACY_DATA_REGION?: string
  /** (선택) Neon API 키. 아래 3개가 모두 있으면 계정 삭제 때 Neon API로 인증 사용자를 지운다 (비밀값) */
  NEON_API_KEY?: string
  /** (선택) Neon 프로젝트 ID */
  NEON_PROJECT_ID?: string
  /** (선택) Neon 브랜치 ID */
  NEON_BRANCH_ID?: string
}

/** 요청 처리 중 미들웨어가 채워 주는 값 */
export type Variables = {
  /** 로그인한 사용자 ID (= JWT의 sub = Neon Auth 사용자 ID) */
  userId: string
  /** 이 요청에서 쓸 DB. 처음 부를 때 만들어진다(DB 설정이 없으면 503). */
  getDb: () => Db
}

export type AppEnv = { Bindings: Bindings; Variables: Variables }
