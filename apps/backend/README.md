# backend — 공통 백엔드 (Hono + Cloudflare Workers)

모든 앱이 함께 쓰는 API 서버.

```bash
cp .env.example .env     # 처음 한 번, 값 채우기
npm install
npm run db:migrate       # DB 테이블 만들기/갱신 (migrations/*.sql 중 아직 안 한 것만, .env의 DATABASE_URL 사용)
npm run dev              # http://localhost:8787/health
npm run check            # 타입 검사 + 테스트
npm run deploy           # Cloudflare에 배포 (먼저 npx wrangler login, 비밀값은 npx wrangler secret put)
```

- `GET /health` — 상태 확인(로그인 불필요), `GET /health/db` — DB 연결 확인
- `GET /privacy/workout` — workout 앱 개인정보처리방침(로그인 불필요, 문의처·저장 국가는 `wrangler.jsonc`의 vars), `GET /privacy` → 302
- `/v1/*` — Neon Auth JWT 필요. 앱별 API는 `src/routes/<앱 이름>` → `/v1/<앱 이름>/...`
- `GET /v1/me` — 내 사용자 ID, `DELETE /v1/me` — 계정 삭제(내 앱 데이터 + 인증 계정, 멱등)
- `POST /v1/workout/sync/push` — 폰에서 바뀐 행 올리기(행 단위 LWW), `GET /v1/workout/sync/pull?since=&limit=` — 서버 변경분 받기
- DB 테이블은 `migrations/NNNN_<이름>.sql`로만 바꾼다(이미 적용된 파일은 고치지 말고 새 파일 추가). 테스트는 PGlite에 같은 SQL을 적용해 돌린다.
- `wrangler.jsonc`를 바꾸면 `npm run cf-typegen`으로 타입을 다시 만든다.
