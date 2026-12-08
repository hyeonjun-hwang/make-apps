import type { Context } from 'hono'
import { HTTPException } from 'hono/http-exception'
import type { ContentfulStatusCode } from 'hono/utils/http-status'

/**
 * 모든 에러 응답 형식: `{ "error": { "code": "...", "message": "..." } }`
 * 앱(packages/data의 ApiClient)은 이 형식을 읽어 사용자에게 message를 보여 준다.
 */
export class ApiError extends Error {
  constructor(
    readonly status: ContentfulStatusCode,
    readonly code: string,
    message: string,
  ) {
    super(message)
  }
}

export const errorHandler = (err: Error, c: Context) => {
  if (err instanceof ApiError) {
    return c.json({ error: { code: err.code, message: err.message } }, err.status)
  }
  if (err instanceof HTTPException) {
    return c.json({ error: { code: 'http_error', message: err.message } }, err.status)
  }
  console.error(err)
  return c.json({ error: { code: 'internal', message: '서버 오류가 발생했어요' } }, 500)
}

export const notFoundHandler = (c: Context) =>
  c.json({ error: { code: 'not_found', message: '없는 주소예요' } }, 404)
