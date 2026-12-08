# db — 앱 공장 공용 DB (Neon Postgres + Data API)

- 설치(처음 한 번): `npm --prefix db install` (또는 `melos run db:install`)
- 적용: `db/.env`에 `DATABASE_URL` 넣고 `npm --prefix db run migrate` (또는 `melos run db:migrate`) → Neon 콘솔 Data API에서 "Refresh schema cache"
- 테스트: `npm --prefix db run check` (PGlite로 migrations/*.sql을 실제로 적용해 검사)
