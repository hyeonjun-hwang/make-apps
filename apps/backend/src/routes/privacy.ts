import { Hono } from 'hono'
import type { AppEnv } from '../env'
import { renderWorkoutPrivacyHtml } from '../privacy/workout'

/** 개인정보처리방침 (로그인 불필요). 스토어 심사용 공개 URL. */
export const privacy = new Hono<AppEnv>()

privacy.get('/', (c) => c.redirect('/privacy/workout', 302))

privacy.get('/workout', (c) => {
  c.header('Cache-Control', 'public, max-age=3600')
  return c.html(
    renderWorkoutPrivacyHtml({
      contactEmail: c.env.PRIVACY_CONTACT_EMAIL,
      dataRegion: c.env.PRIVACY_DATA_REGION,
    }),
  )
})
