import { describe, expect, it } from 'vitest'
import app from '../src/index'
import type { Bindings } from '../src/env'
import { baseEnv } from './helpers'

const get = (path: string, env: Partial<Bindings> = {}) => app.request(path, {}, { ...baseEnv, ...env })

describe('개인정보처리방침', () => {
  it('/privacy/workout: 인증 없이 200 text/html, 필수 항목 포함', async () => {
    const res = await get('/privacy/workout', {
      PRIVACY_CONTACT_EMAIL: 'owner@example.com',
      PRIVACY_DATA_REGION: '싱가포르 (AWS ap-southeast-1)',
    })
    expect(res.status).toBe(200)
    expect(res.headers.get('content-type')).toMatch(/^text\/html; charset=utf-8$/i)
    expect(res.headers.get('cache-control')).toBe('public, max-age=3600')
    const html = await res.text()
    for (const text of [
      '개인정보',
      '2026-11-02',
      '이메일',
      '해시',
      '운동 기록',
      '설정 &gt; 계정 삭제',
      '제3자',
      'Neon Inc.',
      'Cloudflare Inc.',
      '싱가포르 (AWS ap-southeast-1)',
      'mailto:owner@example.com',
      '변경',
    ]) {
      expect(html, text).toContain(text)
    }
    expect(html).not.toContain('(앱 주인이 입력해야 함)')
  })

  it('연락처·저장 국가가 비어 있으면 안내 문구를 보여 준다', async () => {
    const html = await (await get('/privacy/workout', { PRIVACY_CONTACT_EMAIL: '', PRIVACY_DATA_REGION: '' })).text()
    expect(html.match(/\(앱 주인이 입력해야 함\)/g)).toHaveLength(2)
    expect(html).not.toContain('mailto:')

    const unset = await (await get('/privacy/workout')).text()
    expect(unset).toContain('(앱 주인이 입력해야 함)')
  })

  it('env 값은 HTML 이스케이프된다', async () => {
    const html = await (
      await get('/privacy/workout', {
        PRIVACY_CONTACT_EMAIL: '<script>alert("x")</script>@a.com',
        PRIVACY_DATA_REGION: '<b>한국</b> & "미국"',
      })
    ).text()
    expect(html).not.toContain('<script>alert')
    expect(html).not.toContain('<b>한국</b>')
    expect(html).toContain('&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;@a.com')
    expect(html).toContain('&lt;b&gt;한국&lt;/b&gt; &amp; &quot;미국&quot;')
  })

  it('/privacy → 302 /privacy/workout', async () => {
    const res = await get('/privacy')
    expect(res.status).toBe(302)
    expect(res.headers.get('location')).toBe('/privacy/workout')
  })

  it('그 외 /privacy/<무엇>은 404 JSON', async () => {
    const res = await get('/privacy/other')
    expect(res.status).toBe(404)
    expect(await res.json()).toMatchObject({ error: { code: 'not_found' } })
  })
})
