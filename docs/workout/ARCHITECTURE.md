# workout 앱 MVP 설계 (ARCHITECTURE)

- 버전: v1.0 (2026-11-02)
- 근거: `docs/PRD.md` v1.0, `CLAUDE.md`(공장 규칙: 반드시 지킴)
- 독자: 동시에 작업하는 구현 에이전트 3명(BACKEND / APP-DATA / APP-SCREENS)
> **2026-11-02 변경: 별도 서버 없음 → §9 "Data API 전환"이 §2.1·§3·§6.1·§7.1과 D8·D11·D12보다 우선한다.** Hono 백엔드 전용 부분(§2.1, §3, §6.1, §7.1, §8, D8·D11·D12·D15)은 **[역사 기록]**이다.
- 이 문서는 **계약서**다. 여기 적힌 경로·이름·JSON·시그니처를 바꾸지 않는다. 바꿔야 하면 작업을 멈추고 리드에게 보고한다.

---

## 0. 공식 문서 확인 결과 (2026-11-02)

| 항목 | 확인한 내용 | 출처 |
|------|-------------|------|
| Neon Auth REST | 이메일 가입 `POST <AUTH_URL>/sign-up/email` `{email,password,name}`, 로그인 `POST <AUTH_URL>/sign-in/email` `{email,password}`. 응답 `{user:{id,email,...}}` + `set-cookie: __Secure-neonauth.session_token=<불투명 토큰>`(JWT 아님). `AUTH_URL` = 콘솔의 Auth URL 전체(예: `https://ep-xxx.neonauth.<region>.aws.neon.tech/neondb/auth`). 전체 엔드포인트 목록은 `<AUTH_URL>/reference`, OpenAPI JSON은 `<AUTH_URL>/open-api/generate-schema` | neon.com/docs/auth/authentication-flow, /guides/plugins/openapi |
| JWT | `GET <AUTH_URL>/get-session`(쿠키 필요) 응답 헤더 `set-auth-jwt`에 JWT. 대안: Better Auth JWT 플러그인의 `GET <AUTH_URL>/token` → `{"token":"..."}`. 알고리즘 EdDSA(Ed25519), 수명 **15분**, `iss` = `aud` = AUTH_URL의 origin, `sub` = `neon_auth.user.id`(UUID 문자열). 커스텀 클레임 없음 | /guides/plugins/jwt |
| JWKS | `<AUTH_URL>/.well-known/jwks.json` (현재 `middleware/auth.ts` 구현과 일치) | /guides/plugins/jwt |
| Origin/CSRF | Better Auth: 로그인·가입 요청에 **Origin/Referer도 없고 Fetch-Metadata(`Sec-Fetch-*`)도 없으면 허용**(네이티브·서버 클라이언트 용). Origin을 보내면 trusted domains에 있어야 함. **쿠키가 붙은 POST는 Origin 검사 대상**(→ 네이티브의 `sign-out`은 403일 수 있음). GET(`get-session`, `token`)은 CSRF 검사 대상 아님. trusted domains는 콘솔 Auth → Configuration → Domains, localhost는 "Allow Localhost"로 기본 허용 | better-auth.com/docs/reference/security, neon /guides/configure-domains, /production-checklist |
| 공식 지원 범위 | Neon 로드맵상 "Standalone frontend + backend"는 **아직 Coming soon**(쿠키 기반 설계 때문). 네이티브 앱 직접 REST는 공식 가이드 없음 → §8 위험 | /docs/auth/roadmap |
| 사용자 삭제 | 앱용 self-delete 엔드포인트 문서 없음. Admin 플러그인은 관리자 **쿠키 세션** 필요(백엔드에서 쓰기 부적합). 공식 방법: Neon API `DELETE https://console.neon.tech/api/v2/projects/{project_id}/branches/{branch_id}/auth/users/{auth_user_id}` (beta, `NEON_API_KEY` 필요). 인증 데이터는 같은 DB의 `neon_auth` 스키마(`neon_auth."user"`, `session`, `account`, 컬럼은 camelCase: `"userId"`, `"createdAt"`)에 있고 "SQL로 직접 조회 가능"이라고 문서화됨 | /reference/api (deleteBranchNeonAuthUser), /authentication-flow |
| drift | drift 2.35.3, drift_flutter 0.3.1, drift_dev 2.35.2, build_runner 2.17.1(실제로는 `^2.16.1`로 고정: `test ^1.31.1`이 analyzer <14를 요구). **코드 생성 필요**(`melos run gen:workout` = `dart run build_runner build`). sqlite3 3.x가 네이티브 에셋 훅으로 SQLite를 번들(sqlite3_flutter_libs는 EOL, 직접 추가하지 않음). Flutter 3.47.9에서 코드 생성 + `NativeDatabase.memory()` 테스트가 통과하는 것을 스파이크로 확인함 | pub.dev, drift README |
| Riverpod 3 | 코드 생성 없이 `StreamProvider.autoDispose.family`, `AsyncNotifierProvider(Notifier.new)`. **실패한 provider는 자동 재시도**(기본) → 로그인 등 사용자 동작용 provider는 `retry: (_, __) => null` | riverpod 3.0 docs |
| neon 드라이버 | `neon()` HTTP: 한 번에 쿼리 1개, `sql.transaction([...])`로 **비대화형** 트랜잭션. `sql.query(text, params)` 지원. 대화형 트랜잭션·여러 문장은 `Client`/`Pool`(WebSocket, Node 22+는 내장 WebSocket) | @neondatabase/serverless 1.2.0 README |

새 패키지 정확한 버전(pub.dev 2026-11-02):

| 패키지 | 버전 | 쓰는 곳 | 네이티브? |
|--------|------|---------|-----------|
| drift | ^2.35.3 | apps/workout | sqlite3 번들(네이티브 에셋) |
| drift_flutter | ^0.3.1 | apps/workout | 〃 |
| drift_dev (dev) | ^2.35.2 | apps/workout | - |
| build_runner (dev) | ^2.16.1 (2.17은 analyzer 충돌로 못 씀) | apps/workout | - |
| uuid | ^4.6.0 | apps/workout | - |
| go_router | ^18.1.2 | apps/workout | - |
| fl_chart | ^1.3.0 | apps/workout | - |
| url_launcher | ^6.3.3 | apps/workout | 예 |
| package_info_plus | ^10.2.2 | apps/workout | 예 |
| shorebird_code_push | ^2.0.7 | apps/workout | FFI(엔진 내장) |
| connectivity_plus | ^7.3.2 | packages/data | 예 |
| @electric-sql/pglite (npm dev) | `0.5.10` (정확히 고정) | `db/` 테스트 (처음엔 apps/backend) | - |

> 네이티브 패키지 추가 = Shorebird 패치 불가, 스토어 재배포 필요(첫 출시 전이라 문제없음).

---

## 1. 결정 사항

> **[역사 기록]** D8·D11·D12·D15는 Hono 백엔드 시절의 역사 기록이다(현재는 §9.1 E1~E12).

| # | 결정 | 이유 (한 줄) |
|---|------|-------------|
| D1 | 폰 DB = **drift**(SQLite), 생성 파일 `*.g.dart`는 **git에 커밋** | `watch()` 스트림으로 "화면은 폰 DB만 읽는다"를 Riverpod `StreamProvider`에 그대로 연결. 커밋하면 `melos analyze`가 코드 생성 없이 통과 |
| D2 | 동기화 = PRD 그대로 **행 단위 LWW(updated_at 늦은 쪽 승) + 소프트 삭제 + server_seq 커서 pull**. 큐 대신 행마다 `is_dirty` 플래그 | 단순하고 재시도에 안전(멱등). 큐 재생 순서 문제가 없음 |
| D3 | 서버 `server_seq`는 전역 시퀀스 + 트리거로 자동 부여, push는 **사용자별 advisory lock**으로 직렬화, pull 커서는 "반환된 마지막 행의 seq" | 같은 사용자의 커밋 순서 = seq 순서 → 커서가 행을 건너뛰지 않음 |
| D4 | 서버 테이블 간 **FK 없음**, 부모 존재 검사도 안 함. 소유권(`user_id = sub`)과 값 범위만 검사 | 오프라인 배치 순서·부분 거부 때 트랜잭션 전체가 깨지는 것을 막음. 고아 행은 화면에 안 보여 무해 |
| D5 | 자식 행(종목·세트)을 바꿀 때마다 부모 `workout` 행도 `updated_at=now, deleted_at=null`로 "터치" | 한 기기의 "그날 삭제"와 다른 기기의 "그날 추가"가 충돌하면 나중 동작이 이김 |
| D6 | workout id = **UUID v5(고정 네임스페이스, `"<userId>|<YYYY-MM-DD>"`)** | PRD 5.2. 두 기기가 같은 날짜를 따로 만들어도 같은 행으로 합쳐짐 |
| D7 | 기본 종목 54개는 **서버 시드 + 앱 내장 시드 둘 다**, 같은 고정 UUID(§2.3) | 첫 pull 전/오프라인에도 종목 선택 가능. 둘의 일치는 테스트로 강제(§7) |
| D8 | 인증 = 앱이 Neon Auth REST 직접 호출(쿠키 토큰은 키체인 저장) → `get-session` 헤더 또는 `/token`으로 JWT 획득 → 백엔드는 JWKS 검증. 앱은 **Origin 헤더를 보내지 않음** | 문서상 Origin 없는 로그인·가입은 허용. 백엔드는 이미 구현됨 |
| D9 | 오프라인 시작: 마지막 로그인 사용자(`AuthUser`)를 키체인에 함께 캐시, 네트워크 실패 시 캐시로 로그인 상태 유지 | PRD S0 "오프라인이어도 세션 있으면 S3" |
| D10 | 로그아웃 = 서버 `sign-out`은 **최선 노력**(실패 무시) + 폰 DB·세션 삭제. 세션 만료(401)는 폰 DB를 **지우지 않고** 로그인 화면으로 → 같은 사용자 재로그인 시 이어서 동기화, 다른 사용자면 삭제 | 미동기화 기록을 실수로 잃지 않기 |
| D11 | 계정 삭제 = 백엔드 `DELETE /v1/me` 한 번. **기본: 같은 DB 트랜잭션에서 앱 데이터 + `neon_auth` 행(session, account, user)을 SQL로 삭제**(원자적, 추가 비밀값 없음). `NEON_API_KEY`·`NEON_PROJECT_ID`·`NEON_BRANCH_ID`가 설정돼 있으면 데이터 삭제 후 **Neon API로 사용자 삭제**로 전환 | SQL은 원자적이지만 문서화된 방법은 아님 → 실제 Neon에서 권한이 막히면 env만 넣어 공식 API로 전환(§8) |
| D12 | 개인정보처리방침 = 백엔드 `GET /privacy/workout`(공개, 한국어 HTML, TS 문자열 모듈). `GET /privacy` → 302 `/privacy/workout`. 앱은 `.env`의 `PRIVACY_POLICY_URL`을 연다 | 별도 호스팅 없이 workers.dev 주소로 스토어 심사 URL 제공 |
| D13 | 화면 이동 = **go_router** `StatefulShellRoute.indexedStack`(탭 4개) + 탭 위로 쌓이는 화면은 루트 네비게이터 | 탭별 상태 유지 + 로그인 리다이렉트를 한 곳에서 |
| D14 | 워크아웃 전용 코드(모델·DB·동기화·통계)는 전부 `apps/workout`. 패키지로 올리는 것은 재사용 가능한 것만: `app_core`(Clock, 포맷/날짜 함수, Env 키), `app_data`(AuthController, 계정 삭제, 연결 상태, 토큰 갱신), `app_ui`(확인 창 등 범용 위젯) | CLAUDE.md "두 개 이상 앱이 쓸 코드만 packages/" |
| D15 | 백엔드 테스트는 **PGlite(WASM Postgres)**에 실제 마이그레이션 SQL을 적용해 실행. DB 접근은 주입 가능한 `Db` 인터페이스 | 진짜 SQL(upsert, 트리거, CHECK)을 CI에서 검증 |

### PRD와 다르게 한 것 (명시적 단순화/변경)

1. 경로: PRD `POST /v1/sync/push`, `GET /v1/sync/pull`, `DELETE /v1/account` → **`/v1/workout/sync/push`, `/v1/workout/sync/pull`, `DELETE /v1/me`** (공장 규칙 `/v1/<앱>/...`, 계정은 앱 공통).
2. push에서 일부 행이 거부돼도 **200** + `rejected` 목록(PRD는 400). 요청 형식 자체가 틀렸을 때만 400. ("나머지 행은 정상 반영" 요구와 일치시키기 위함)
3. 서버 FK 없음(D4). 종목 이름 중복은 서버에서 검사하지 않음(앱에서만, PRD도 "앱에서 검사").
4. PRD 7.2 폴더 제안(`apps/mobile`, `apps/api`, `packages/workout_core`)은 공장 구조로 대체. 통계 계산(5.4)은 `apps/workout/lib/domain/logic/`의 순수 Dart.
5. PRD 7.3의 dev/prod 두 환경(Neon 브랜치·Workers 환경 분리)은 이번 범위 밖. 지금은 환경 1개(.env의 `APP_ENV`만 구분).
6. 메모 충돌: workout 행 "터치"(D5) 때문에 두 기기가 동시에 오프라인 편집하면 다른 기기의 메모가 덮일 수 있음(1인 사용 앱이라 허용).

---

## 2. Postgres 스키마

### 2.1 마이그레이션 적용 방법 (BACKEND)

> **[역사 기록 — Hono 백엔드 시절]** `apps/backend`는 동결·사용 안 함. 지우지 않고 남겨 둔 기록이며 지금의 정답은 §9.

> **→ §9 우선:** 마이그레이션은 루트 `db/`로 옮기고 `0002_data_api.sql`을 추가한다(§9.2, §9.3).

- 파일: `apps/backend/migrations/NNNN_<이름>.sql` (파일 안에 `BEGIN/COMMIT` 쓰지 않음. 스크립트가 파일마다 트랜잭션으로 감싼다)
- 스크립트: `apps/backend/scripts/migrate.mjs` (순수 JS, 추가 패키지 없음)
  1. `DATABASE_URL` 없으면 한국어 오류 출력 후 exit 1
  2. `@neondatabase/serverless`의 `Client`(WebSocket, Node 24 내장 WebSocket 사용)로 연결
  3. `CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())`
  4. `migrations/*.sql`을 이름순으로, 아직 없는 것만 `BEGIN; <파일 전체(단순 쿼리 프로토콜, 파라미터 없음)>; INSERT INTO schema_migrations(name) VALUES ($1); COMMIT;` 실패 시 ROLLBACK + exit 1
  5. 적용/건너뜀 목록 출력
- `apps/backend/package.json` scripts: `"db:migrate": "node --env-file-if-exists=.env scripts/migrate.mjs"`
- 루트 melos 스크립트(APP-DATA가 추가): `backend:migrate` → `npm --prefix apps/backend run db:migrate`
- 앱 주인 실행: `melos run backend:migrate` (`apps/backend/.env`에 `DATABASE_URL` 필요)

### 2.2 `apps/backend/migrations/0001_workout.sql` (이 내용 그대로)

> 지금 위치: **`db/migrations/0001_workout.sql`**(바이트 그대로 같음, 아래 SQL은 유효).

```sql
-- 0001_workout: workout 앱 테이블 + 기본 종목 시드
-- 모든 행의 user_id = Neon Auth JWT의 sub (text). 기본 종목만 user_id IS NULL.
-- 서버 전용 server_seq는 트리거가 INSERT/UPDATE마다 새 번호를 넣는다(동기화 커서).

CREATE SEQUENCE IF NOT EXISTS workout_server_seq;

CREATE OR REPLACE FUNCTION workout_bump_server_seq() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.server_seq := nextval('workout_server_seq');
  RETURN NEW;
END;
$$;

-- 종목 (기본 + 내가 만든 것)
CREATE TABLE workout_exercises (
  id          uuid PRIMARY KEY,
  user_id     text,
  name        text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 30),
  body_part   text NOT NULL CHECK (body_part IN ('chest','back','legs','shoulders','arms','abs','other')),
  record_type text NOT NULL CHECK (record_type IN ('weight_reps','reps_only')),
  is_hidden   boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  server_seq  bigint NOT NULL DEFAULT 0
);
CREATE INDEX workout_exercises_user_seq_idx ON workout_exercises (user_id, server_seq);

-- 운동 기록 (사용자·날짜당 1개)
CREATE TABLE workout_workouts (
  id           uuid PRIMARY KEY,
  user_id      text NOT NULL,
  workout_date date NOT NULL,
  memo         text CHECK (memo IS NULL OR char_length(memo) <= 1000),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  deleted_at   timestamptz,
  server_seq   bigint NOT NULL DEFAULT 0,
  CONSTRAINT workout_workouts_user_date_key UNIQUE (user_id, workout_date)
);
CREATE INDEX workout_workouts_user_seq_idx ON workout_workouts (user_id, server_seq);

-- 운동 기록 속 종목
CREATE TABLE workout_workout_exercises (
  id          uuid PRIMARY KEY,
  user_id     text NOT NULL,
  workout_id  uuid NOT NULL,
  exercise_id uuid NOT NULL,
  position    integer NOT NULL CHECK (position BETWEEN 0 AND 999),
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  server_seq  bigint NOT NULL DEFAULT 0
);
CREATE INDEX workout_workout_exercises_user_seq_idx ON workout_workout_exercises (user_id, server_seq);

-- 세트
CREATE TABLE workout_sets (
  id                  uuid PRIMARY KEY,
  user_id             text NOT NULL,
  workout_exercise_id uuid NOT NULL,
  position            integer NOT NULL CHECK (position BETWEEN 0 AND 999),
  weight_kg           numeric(6,2) CHECK (
                        weight_kg IS NULL OR
                        (weight_kg >= 0 AND weight_kg <= 999.75 AND mod(weight_kg * 4, 1) = 0)
                      ),
  reps                integer CHECK (reps IS NULL OR reps BETWEEN 1 AND 999),
  is_completed        boolean NOT NULL DEFAULT false,
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  deleted_at          timestamptz,
  server_seq          bigint NOT NULL DEFAULT 0,
  CONSTRAINT workout_sets_completed_needs_reps CHECK (NOT is_completed OR reps IS NOT NULL)
);
CREATE INDEX workout_sets_user_seq_idx ON workout_sets (user_id, server_seq);

CREATE TRIGGER workout_exercises_seq BEFORE INSERT OR UPDATE ON workout_exercises
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_workouts_seq BEFORE INSERT OR UPDATE ON workout_workouts
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_workout_exercises_seq BEFORE INSERT OR UPDATE ON workout_workout_exercises
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_sets_seq BEFORE INSERT OR UPDATE ON workout_sets
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();

-- 기본 종목 54개 (고정 UUID, 앱 내장 시드와 반드시 같아야 함)
INSERT INTO workout_exercises (id, user_id, name, body_part, record_type, created_at, updated_at) VALUES
  ('e0000000-0000-4000-8000-000000000001', NULL, '벤치프레스',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000002', NULL, '인클라인 벤치프레스',        'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000003', NULL, '덤벨 벤치프레스',            'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000004', NULL, '인클라인 덤벨 프레스',       'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000005', NULL, '체스트 프레스 머신',         'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000006', NULL, '펙덱 플라이',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000007', NULL, '덤벨 플라이',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000008', NULL, '케이블 크로스오버',          'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000009', NULL, '딥스',                      'chest',     'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000010', NULL, '푸시업',                    'chest',     'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000011', NULL, '데드리프트',                'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000012', NULL, '랫풀다운',                  'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000013', NULL, '시티드 로우 머신',           'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000014', NULL, '케이블 시티드 로우',         'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000015', NULL, '바벨 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000016', NULL, '덤벨 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000017', NULL, '티바 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000018', NULL, '풀업',                      'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000019', NULL, '친업',                      'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000020', NULL, '백 익스텐션',               'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000021', NULL, '바벨 백스쿼트',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000022', NULL, '프론트 스쿼트',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000023', NULL, '레그 프레스',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000024', NULL, '핵 스쿼트',                 'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000025', NULL, '레그 익스텐션',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000026', NULL, '레그 컬',                   'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000027', NULL, '루마니안 데드리프트',        'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000028', NULL, '런지',                      'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000029', NULL, '불가리안 스플릿 스쿼트',     'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000030', NULL, '힙 쓰러스트',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000031', NULL, '힙 어브덕션',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000032', NULL, '카프 레이즈',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000033', NULL, '오버헤드 프레스',           'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000034', NULL, '덤벨 숄더 프레스',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000035', NULL, '숄더 프레스 머신',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000036', NULL, '사이드 레터럴 레이즈',      'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000037', NULL, '프론트 레이즈',             'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000038', NULL, '리어 델트 플라이',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000039', NULL, '페이스 풀',                 'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000040', NULL, '업라이트 로우',             'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000041', NULL, '바벨 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000042', NULL, '덤벨 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000043', NULL, '해머 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000044', NULL, '케이블 컬',                 'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000045', NULL, '트라이셉스 푸시다운',        'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000046', NULL, '오버헤드 트라이셉스 익스텐션', 'arms',    'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000047', NULL, '라잉 트라이셉스 익스텐션',   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000048', NULL, '벤치 딥스',                 'arms',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000049', NULL, '크런치',                    'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000050', NULL, '케이블 크런치',             'abs',       'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000051', NULL, '레그 레이즈',               'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000052', NULL, '행잉 레그 레이즈',          'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000053', NULL, '러시안 트위스트',           'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000054', NULL, '앱 롤아웃',                 'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z')
ON CONFLICT (id) DO NOTHING;
```

### 2.3 기본 종목 앱 내장 시드 (APP-DATA)

- `apps/workout/lib/data/local/default_exercises.dart`: 위 54행과 **id·name·body_part·record_type이 정확히 같은** const 목록. 로컬 DB 생성 시(`onCreate`) `is_custom=false, is_dirty=false`로 삽입. `created_at/updated_at` = `2026-11-02T00:00:00Z`.
- 일치 검사 테스트: §7 `default_exercises_test.dart`가 `../backend/migrations/0001_workout.sql`을 읽어 정규식으로 VALUES를 파싱해 비교한다.

### 2.4 Neon Auth 테이블 (우리가 만들지 않음, 삭제만)

`neon_auth."user"(id, email, ...)`, `neon_auth.session("userId", ...)`, `neon_auth.account("userId", ...)`. 계정 삭제 SQL(D11 기본 경로)은 §3.4.

---

## 3. REST API 계약

> **[역사 기록 — Hono 백엔드 시절]** `apps/backend`는 동결·사용 안 함. 지우지 않고 남겨 둔 기록이며 지금의 정답은 §9.

> **→ §9 우선:** Hono API는 사용하지 않는다. JSON 페이로드(§3.1~§3.3)는 유지하되 Data API RPC로 호출한다(§9.4). §3.4는 `delete_my_account` RPC, §3.5는 저장소 파일로 대체(§9.5).

공통:
- 기본 주소 `API_BASE_URL`. JSON은 **snake_case**. 본문 UTF-8.
- `/v1/*`는 `Authorization: Bearer <Neon Auth JWT>` 필수(기존 `requireAuth`). 없거나 틀리면 401 `{"error":{"code":"unauthorized","message":"로그인이 필요해요"|"로그인이 만료됐어요"}}`.
- 에러 형식은 항상 `{ "error": { "code": "...", "message": "<한국어 사용자 문구>" } }` (`ApiError` throw).
- 시각: ISO-8601 UTC, 밀리초, `Z` (예 `2026-11-02T01:23:45.678Z`). 날짜: `YYYY-MM-DD`.
- 숫자: `weight_kg`는 JSON number(최대 소수 2자리), `server_seq`·`next_cursor`는 JSON number(드라이버가 bigint를 문자열로 주면 `Number()`로 변환). `workout_date`는 SELECT에서 `workout_date::text`, `weight_kg`는 `weight_kg::float8`로 꺼낸다.

공통 에러 코드:

| HTTP | code | message |
|------|------|---------|
| 400 | `invalid_body` | 요청 형식이 올바르지 않아요 |
| 400 | `too_many_rows` | 한 번에 보낼 수 있는 양(500행)을 넘었어요 |
| 400 | `invalid_query` | 요청 값이 올바르지 않아요 |
| 401 | `unauthorized` | (기존) |
| 404 | `not_found` | 없는 주소예요 (기존) |
| 500 | `internal` | 서버 오류가 발생했어요 (기존) |
| 502 | `auth_delete_failed` | 계정 삭제 중 문제가 생겼어요. 잠시 후 다시 시도해 주세요 |
| 503 | `db_not_configured` | DB가 설정되지 않았어요 (기존) |

### 3.1 행(row) 형식

push(앱→서버)에 보내는 필드 = 아래에서 `user_id`, `server_seq` 제외. pull(서버→앱) 응답은 전부 포함. push의 `user_id`/`server_seq`는 와도 무시(서버는 항상 토큰의 `sub` 사용).

```jsonc
// exercises
{ "id": "6b1f0c2e-...", "user_id": "dc42fa70-...", "name": "케이블 풀오버", "body_part": "back",
  "record_type": "weight_reps", "is_hidden": false,
  "created_at": "2026-11-02T01:00:00.000Z", "updated_at": "2026-11-02T01:00:00.000Z", "deleted_at": null,
  "server_seq": 120 }
// workouts
{ "id": "…(UUID v5)", "user_id": "…", "workout_date": "2026-11-02", "memo": null,
  "created_at": "…", "updated_at": "…", "deleted_at": null, "server_seq": 121 }
// workout_exercises
{ "id": "…", "user_id": "…", "workout_id": "…", "exercise_id": "e0000000-0000-4000-8000-000000000001", "position": 0,
  "created_at": "…", "updated_at": "…", "deleted_at": null, "server_seq": 122 }
// sets
{ "id": "…", "user_id": "…", "workout_exercise_id": "…", "position": 0, "weight_kg": 42.5, "reps": 10, "is_completed": true,
  "created_at": "…", "updated_at": "…", "deleted_at": null, "server_seq": 123 }
```

### 3.2 `POST /v1/workout/sync/push`

요청:
```json
{
  "exercises": [ { "id": "...", "name": "...", "body_part": "back", "record_type": "weight_reps", "is_hidden": false, "created_at": "...", "updated_at": "...", "deleted_at": null } ],
  "workouts": [ ... ],
  "workout_exercises": [ ... ],
  "sets": [ ... ]
}
```
- 4개 키 모두 선택(없으면 `[]`). 키가 있는데 배열이 아니면 400 `invalid_body`. 4개 합계 > 500행이면 400 `too_many_rows`.

응답 200:
```json
{
  "applied": ["<id>", "..."],
  "ignored": ["<id>", "..."],
  "rejected": [ { "table": "sets", "id": "<id>", "code": "invalid_value", "message": "무게는 0~999.75kg, 0.25 단위로 입력해 주세요" } ]
}
```
- `applied`: 새로 들어갔거나 덮어쓴 행. `ignored`: 서버 행의 `updated_at`이 같거나 더 최신이라 무시(앱은 dirty만 해제, 최신 값은 pull로 받음). `rejected`: 아래 규칙 위반(앱은 그 행을 `sync_rejected=true`로 표시하고 더 보내지 않음).
- id가 UUID 형식이 아니라 행을 특정할 수 없으면 `rejected`에 `"id": "<받은 값 문자열 또는 null>"`.

행 거부 규칙(`rejected[].code`):

| code | 조건 | message |
|------|------|---------|
| `invalid_value` | id/참조 id가 UUID 아님, 타임스탬프 파싱 실패, `updated_at` > 서버 현재+10분, 필드 타입 틀림 | 저장할 수 없는 값이 있어요 |
| `invalid_value` | exercises: name trim 후 1~30자 아님 / body_part·record_type 목록 밖 | 운동 이름·부위·기록 방식을 확인해 주세요 |
| `invalid_value` | workouts: 날짜 형식/존재하지 않는 날짜, memo > 1000자 | 날짜나 메모를 확인해 주세요 |
| `invalid_value` | workout_date > (서버 UTC 오늘 + 1일) | 미래 날짜는 기록할 수 없어요 |
| `invalid_value` | position이 0~999 정수 아님 | 순서 값이 올바르지 않아요 |
| `invalid_value` | sets: weight_kg가 null 아니면서 0~999.75 밖 또는 0.25 배수 아님 / reps가 null 아니면서 1~999 정수 아님 / is_completed=true인데 reps=null | 무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요 |
| `forbidden` | 같은 id 행이 이미 있고 소유자가 다름(기본 종목 `user_id IS NULL` 포함) | 수정할 수 없는 기록이에요 |
| `workout_date_conflict` | 같은 사용자·같은 날짜에 **다른 id**의 workout이 이미 있음(배치 안 중복 포함: 먼저 나온 것만 처리) | 같은 날짜의 기록이 이미 있어요 |

서버 처리 순서(BACKEND 구현 지침):
1. 본문 형식 검사 → 행별 값 검사(위 표, CHECK 제약과 동일하게. DB CHECK 위반으로 트랜잭션이 깨지면 안 됨).
2. 사전 조회: 테이블별 `SELECT id, user_id FROM <table> WHERE id = ANY($1::uuid[])` → 소유자 다른 행 `forbidden`. workouts는 `SELECT id, workout_date::text FROM workout_workouts WHERE user_id=$1 AND workout_date = ANY($2::date[])` → id 다르면 `workout_date_conflict`.
3. 남은 행으로 **하나의 `sql.transaction([...])`**: 첫 쿼리 `SELECT pg_advisory_xact_lock(hashtextextended($1, 0))`($1=userId), 이어서 exercises → workouts → workout_exercises → sets 순서의 upsert. 각 upsert 패턴:
   ```sql
   INSERT INTO workout_sets AS t (id, user_id, workout_exercise_id, position, weight_kg, reps, is_completed, created_at, updated_at, deleted_at)
   SELECT r.id, $1, r.workout_exercise_id, r.position, r.weight_kg, r.reps, r.is_completed, r.created_at, r.updated_at, r.deleted_at
   FROM jsonb_to_recordset($2::jsonb) AS r(id uuid, workout_exercise_id uuid, position int, weight_kg numeric, reps int,
        is_completed boolean, created_at timestamptz, updated_at timestamptz, deleted_at timestamptz)
   ON CONFLICT (id) DO UPDATE SET
     workout_exercise_id = EXCLUDED.workout_exercise_id, position = EXCLUDED.position, weight_kg = EXCLUDED.weight_kg,
     reps = EXCLUDED.reps, is_completed = EXCLUDED.is_completed, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
   WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
   RETURNING t.id;
   ```
   (`created_at`은 갱신하지 않음. exercises는 `t.user_id = EXCLUDED.user_id`가 NULL 비교로 false가 되어 기본 종목은 절대 수정되지 않음.)
4. RETURNING된 id = `applied`, 검사 통과했지만 반환 안 된 id = `ignored`.

### 3.3 `GET /v1/workout/sync/pull?since=<int>&limit=<int>`

- `since`: 기본 0, 0 이상 정수. `limit`: 기본 500, 1~500. 위반 시 400 `invalid_query`.
- 대상: `server_seq > since` 이면서 `user_id = sub` 인 행(삭제 표시 포함). exercises는 `user_id = sub OR user_id IS NULL`(기본 종목 포함).
- 구현: 테이블마다 `... ORDER BY server_seq LIMIT limit+1`을 조회해 합치고 seq로 정렬 후 앞의 `limit`개만. `next_cursor` = 반환한 마지막 행의 seq(반환 0개면 `since` 그대로), `has_more` = 합친 개수 > limit.

응답 200:
```json
{
  "changes": { "exercises": [ ... ], "workouts": [ ... ], "workout_exercises": [ ... ], "sets": [ ... ] },
  "next_cursor": 1234,
  "has_more": false
}
```
(4개 키는 항상 존재, 빈 배열 가능. 행 형식 §3.1 전체 필드.)

### 3.4 `DELETE /v1/me`

- 인증 필요. 본문 없음. 응답 200 `{"deleted": true}`. 이미 지워진 사용자여도 200(멱등).
- 삭제 대상 테이블 목록은 `apps/backend/src/lib/user-data.ts`의 `USER_DATA_TABLES`(새 앱이 생기면 여기에 추가):
  ```ts
  export const USER_DATA_TABLES = ['workout_sets', 'workout_workout_exercises', 'workout_workouts', 'workout_exercises'] as const
  ```
- **기본 경로(SQL, 원자적)** — 하나의 `sql.transaction`:
  ```sql
  DELETE FROM workout_sets WHERE user_id = $1;
  DELETE FROM workout_workout_exercises WHERE user_id = $1;
  DELETE FROM workout_workouts WHERE user_id = $1;
  DELETE FROM workout_exercises WHERE user_id = $1;
  DELETE FROM neon_auth.session WHERE "userId" = $1;
  DELETE FROM neon_auth.account WHERE "userId" = $1;
  DELETE FROM neon_auth."user" WHERE id = $1;
  ```
  (파라미터에 타입 캐스트를 붙이지 않는다. 컬럼이 uuid든 text든 Postgres가 추론.) 실패하면 롤백 → 500 `internal`(데이터도 그대로 남음 → 앱에서 재시도).
- **Neon API 경로**: `NEON_API_KEY`, `NEON_PROJECT_ID`, `NEON_BRANCH_ID`가 모두 있으면 → 앱 데이터만 위 트랜잭션(앞 4줄)으로 삭제 → `DELETE https://console.neon.tech/api/v2/projects/{NEON_PROJECT_ID}/branches/{NEON_BRANCH_ID}/auth/users/{sub}` (`Authorization: Bearer ${NEON_API_KEY}`). 2xx 또는 404면 성공, 그 외/네트워크 오류면 502 `auth_delete_failed`(데이터는 이미 삭제됨, 재시도 시 멱등).
- 구현은 `apps/backend/src/lib/auth-user-deleter.ts`의 인터페이스 `AuthUserDeleter { deleteUserAndData(userId: string): Promise<void> }` + `SqlAuthUserDeleter` / `NeonApiAuthUserDeleter`, env로 선택.

### 3.5 `GET /privacy/workout` (공개, 인증 없음)

- `200 text/html; charset=utf-8`, `Cache-Control: public, max-age=3600`. 본문은 `apps/backend/src/privacy/workout.ts`가 export하는 HTML 문자열(`.html` 파일 import 안 씀: vitest 호환).
- `GET /privacy` → `302 Location: /privacy/workout`. 그 외 `/privacy/<무엇>`은 404 JSON.
- 내용(한국어, 개인정보 보호법 항목): 시행일 2026-11-02 / 수집 항목(이메일, 비밀번호는 해시로만 저장, 운동 기록: 종목·무게·횟수·날짜·메모) / 수집 목적(로그인, 기기 간 백업·동기화) / 보관 기간(계정 삭제 시 즉시 삭제, 앱 안 "설정 > 계정 삭제") / 제3자 제공 없음 / 처리 위탁·국외 이전(Neon Inc. — 데이터베이스·인증, Cloudflare Inc. — 서버 실행, 저장 국가는 `PRIVACY_DATA_REGION` 값) / 이용자 권리(열람·삭제) / 문의처(`PRIVACY_CONTACT_EMAIL`) / 변경 고지.
- `PRIVACY_CONTACT_EMAIL`, `PRIVACY_DATA_REGION`은 `wrangler.jsonc`의 `vars`(비밀 아님). 비어 있으면 페이지에 `(앱 주인이 입력해야 함)`을 표시. 모든 값은 HTML 이스케이프.

---

## 4. Dart 계층 계약

### 4.1 패키지별 위치

| 위치 | 담당 | 내용 |
|------|------|------|
| `packages/core` (app_core) | APP-DATA | `Env.privacyPolicyUrl`, `Clock`, `DateUtil`·`Formatters` 추가 함수 |
| `packages/data` (app_data) | APP-DATA | `AuthRepository` 보강, `AuthController`, `AccountRepository`, 연결 상태, `ApiClient` 401 재시도, 공통 provider |
| `packages/ui` (app_ui) | APP-SCREENS | 범용 위젯(§5.4) |
| `apps/workout/lib/domain/**` | APP-DATA (**맨 먼저 작성**) | 모델·리포지토리 인터페이스·순수 로직·provider 선언 — 화면이 의존하는 유일한 계약 |
| `apps/workout/lib/data/**` | APP-DATA | drift DB, 리포지토리 구현, 동기화 엔진 |
| `apps/workout/lib/features/**`, `app.dart`, `router.dart` | APP-SCREENS | 화면 |

규칙: `features/**`는 `domain/**`, `app_core`, `app_data`, `app_ui`만 import한다. **`data/**`를 import 금지.** `domain/**`는 drift·http를 import 금지.

### 4.2 packages/core 추가 (APP-DATA)

```dart
// lib/src/env.dart — 필드 추가 (기존 생성자 호환: 선택 파라미터)
class Env {
  const Env({required this.environment, required this.apiBaseUrl, required this.neonAuthUrl, this.privacyPolicyUrl = ''});
  // fromEnvironment(): privacyPolicyUrl: const String.fromEnvironment('PRIVACY_POLICY_URL')
  final String privacyPolicyUrl; // 비어 있으면 설정 화면에서 링크 숨김. missingKeys에는 넣지 않음
}

// lib/src/clock.dart (새 파일, export)
abstract interface class Clock { DateTime now(); }
class SystemClock implements Clock { const SystemClock(); @override DateTime now(); }
class FixedClock implements Clock { FixedClock(this.value); DateTime value; @override DateTime now(); } // 테스트용

// DateUtil 추가
static DateTime addDays(DateTime date, int days);      // 날짜만, DST 안전(DateTime(y,m,d+days))
static DateTime startOfMonth(DateTime value);
static int daysInMonth(DateTime value);
static bool isAfterDay(DateTime a, DateTime b);        // a의 날짜 > b의 날짜

// Formatters 추가 (모두 ko_KR)
static String yearMonth(DateTime v);       // '2026년 11월'
static String shortDate(DateTime v);       // '10/30'
static String reps(int v);                 // '20회'
static String signedKg(num v);             // '+1,200kg' / '-300kg' / '0kg'
static String setSummary(double? weightKg, int reps); // '40kg×20' / weightKg==null이면 '20회'
static String dateTime(DateTime v);        // '11월 2일 14:05'
```

### 4.3 packages/data 계약 (APP-DATA)

> **→ §9 우선:** `DataApiClient`·`DataApiAccountRepository`·Neon Auth Origin/쿠키 보정은 §9.4.

```dart
// auth/auth_repository.dart
abstract interface class AuthRepository {
  /// 저장된 세션의 사용자. 네트워크 실패(NetworkException/ServerException) 시 캐시된 사용자를 반환.
  /// 세션이 없거나 서버가 "세션 없음"이라고 하면 null.
  Future<AuthUser?> currentUser();
  /// 실패: ValidationException('이미 가입된 이메일이에요') — Better Auth code가 'USER_ALREADY_EXISTS'로 시작할 때
  ///       ValidationException('비밀번호는 8자 이상이어야 해요') — 'PASSWORD_TOO_SHORT'
  ///       NetworkException, ServerException
  Future<AuthUser> signUp({required String email, required String password});
  /// 실패: ValidationException('이메일 또는 비밀번호가 맞지 않아요') — 401 또는 'INVALID_EMAIL_OR_PASSWORD'
  Future<AuthUser> signIn({required String email, required String password});
  /// 서버 sign-out은 최선 노력(어떤 실패도 무시), 폰의 세션·사용자 캐시는 항상 삭제.
  Future<void> signOut();
  /// 백엔드용 JWT. forceRefresh면 캐시 무시하고 get-session 재호출.
  /// get-session에 `set-auth-jwt`가 없으면 `GET <AUTH_URL>/token`의 `token`을 사용.
  /// get-session 응답에 새 세션 쿠키(set-cookie)가 있으면 저장소 갱신.
  Future<String?> accessToken({bool forceRefresh = false});
}

// auth/session_store.dart — 사용자 캐시 추가
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String sessionToken);
  Future<String?> readUser();             // AuthUser JSON
  Future<void> writeUser(String userJson);
  Future<void> clear();                   // 토큰 + 사용자 모두 삭제
}

// api/api_client.dart — 생성자에 선택 파라미터 추가
//   this.refreshAccessToken  (Future<String?> Function()?)
// 401이면 refreshAccessToken이 있을 때 1번만 새 토큰으로 재시도, 그래도 401이면 UnauthorizedException.

// account/account_repository.dart (새 파일)
abstract interface class AccountRepository {
  /// DELETE /v1/me. 오프라인이면 NetworkException.
  Future<void> deleteAccount();
}
class ApiAccountRepository implements AccountRepository { ApiAccountRepository(ApiClient api); }

// auth/auth_controller.dart (새 파일)
class AuthController extends AsyncNotifier<AuthUser?> {
  @override Future<AuthUser?> build();               // authRepository.currentUser()
  /// 성공 시 state = AsyncData(user). 실패 시 AppException을 그대로 throw하고 state는 AsyncData(null) 유지
  /// (화면이 catch해서 e.message 표시. 라우터가 깜빡이지 않도록 AsyncError로 바꾸지 않음).
  Future<void> signIn({required String email, required String password});
  Future<void> signUp({required String email, required String password});
  /// signOutCleanupProvider 훅 실행(폰 데이터 삭제) → authRepository.signOut() → state = AsyncData(null)
  Future<void> signOut();
  /// accountRepository.deleteAccount() (실패 시 throw, 아무것도 지우지 않음) → 훅 → authRepository.signOut() → null
  Future<void> deleteAccount();
  /// 백엔드 401이 토큰 갱신 후에도 계속될 때(세션 만료). 폰 데이터는 지우지 않고 state = AsyncData(null).
  Future<void> sessionExpired();
}

// network/connectivity.dart (새 파일) — connectivity_plus 사용
// providers.dart 에 추가
final clockProvider = Provider<Clock>((ref) => const SystemClock());
final accountRepositoryProvider = Provider<AccountRepository>((ref) => ApiAccountRepository(ref.watch(apiClientProvider)));
/// 로그아웃·계정 삭제 때 앱이 폰 데이터를 지우는 훅. 앱이 override한다. 기본은 아무것도 안 함.
final signOutCleanupProvider = Provider<Future<void> Function()>((ref) => () async {});
final authControllerProvider = AsyncNotifierProvider<AuthController, AuthUser?>(AuthController.new, retry: (_, _) => null);
/// 네트워크 연결 여부(connectivity_plus: none이 아니면 true). 첫 값은 checkConnectivity() 결과.
final isOnlineProvider = StreamProvider<bool>(...);
// apiClientProvider는 refreshAccessToken: () => authRepository.accessToken(forceRefresh: true) 를 넘기도록 수정
```
`app_data.dart`는 위 새 파일을 모두 export.

### 4.4 apps/workout/lib/domain — 계약 파일 (APP-DATA가 Phase 0에 이대로 작성)

파일 목록(모두 `lib/domain/domain.dart`에서 export):

```
lib/domain/domain.dart
lib/domain/models/enums.dart
lib/domain/models/exercise.dart
lib/domain/models/workout.dart
lib/domain/models/stats.dart
lib/domain/models/sync_status.dart
lib/domain/repositories/exercise_repository.dart
lib/domain/repositories/workout_repository.dart
lib/domain/repositories/stats_repository.dart
lib/domain/repositories/sync_service.dart
lib/domain/logic/exercise_filter.dart
lib/domain/logic/set_rules.dart
lib/domain/logic/stats_calculator.dart
lib/domain/logic/workout_id.dart
lib/domain/providers.dart
```

모든 `DateTime`은 **날짜만(현지 자정, `DateUtil.dateOnly`)**. 모든 리스트는 수정 불가로 취급.

```dart
// ── models/enums.dart
enum BodyPart {
  chest('chest', '가슴'), back('back', '등'), legs('legs', '하체'), shoulders('shoulders', '어깨'),
  arms('arms', '팔'), abs('abs', '복근'), other('other', '기타');
  const BodyPart(this.wire, this.label);
  final String wire;   // 서버 값
  final String label;  // 화면 문구
  static BodyPart fromWire(String value); // 모르는 값은 other
}
enum RecordType {
  weightReps('weight_reps', '무게 × 횟수'), repsOnly('reps_only', '횟수만');
  const RecordType(this.wire, this.label);
  final String wire; final String label;
  static RecordType fromWire(String value); // 모르는 값은 weightReps
}

// ── models/exercise.dart
class Exercise {
  const Exercise({required this.id, required this.name, required this.bodyPart, required this.recordType,
                  required this.isCustom, this.isHidden = false});
  final String id;
  final String name;
  final BodyPart bodyPart;
  final RecordType recordType;
  final bool isCustom;  // 내가 만든 종목("내 종목" 표시)
  final bool isHidden;
}

// ── models/workout.dart
class WorkoutSet {
  const WorkoutSet({required this.id, required this.position, this.weightKg, this.reps, this.isCompleted = false});
  final String id;
  final int position;
  final double? weightKg;   // repsOnly 종목은 항상 null
  final int? reps;
  final bool isCompleted;
  /// 완료 세트의 weightKg × reps, 아니면 0 (repsOnly는 0)
  double get volumeKg;
}
class WorkoutExerciseEntry {
  const WorkoutExerciseEntry({required this.id, required this.position, required this.exercise, required this.sets});
  final String id;           // workout_exercises.id
  final int position;
  final Exercise exercise;
  final List<WorkoutSet> sets; // 삭제 안 된 세트, position 순
  int get completedSetCount;
  double get volumeKg;
}
class WorkoutDay {
  const WorkoutDay({required this.id, required this.date, this.memo, required this.entries});
  final String id;
  final DateTime date;
  final String? memo;
  final List<WorkoutExerciseEntry> entries; // 삭제 안 된 것, position 순
}
class WorkoutSummary {
  const WorkoutSummary({required this.date, required this.exerciseCount, required this.completedSetCount,
      required this.totalVolumeKg, required this.bodyParts, required this.exerciseNames});
  factory WorkoutSummary.fromDay(WorkoutDay day);
  final DateTime date;
  final int exerciseCount;
  final int completedSetCount;
  final double totalVolumeKg;
  final List<BodyPart> bodyParts;   // 종목 순서대로 첫 등장 순, 중복 없음
  final List<String> exerciseNames; // 종목 순서대로 전부(화면에서 4개 + "외 N개")
  bool get isWorkoutDay; // completedSetCount > 0
}
class PreviousExerciseRecord {
  const PreviousExerciseRecord({required this.date, required this.sets});
  final DateTime date;
  final List<WorkoutSet> sets; // 그날 그 종목의 완료 세트(같은 종목이 여러 번이면 종목 순→세트 순으로 이어붙임)
}

// ── models/stats.dart
class WeekStats {
  const WeekStats({required this.weekStart, required this.workoutDays, required this.totalVolumeKg, required this.previousWeekVolumeKg});
  final DateTime weekStart;     // 월요일
  final int workoutDays;
  final double totalVolumeKg;
  final double previousWeekVolumeKg;
  double get volumeDeltaKg;     // totalVolumeKg - previousWeekVolumeKg
}
class WeeklyCount {
  const WeeklyCount({required this.weekStart, required this.workoutDays});
  final DateTime weekStart;
  final int workoutDays;
  DateTime get weekEnd;         // 일요일
}
class ExerciseStatsItem {
  const ExerciseStatsItem({required this.exercise, required this.lastDate, this.bestWeightKg, this.bestReps});
  final Exercise exercise;
  final DateTime lastDate;      // 완료 세트가 있는 마지막 날
  final double? bestWeightKg;   // weightReps 종목: 전체 기간 최고 무게
  final int? bestReps;          // repsOnly 종목: 전체 기간 최고 횟수
}
enum StatsPeriod {
  oneMonth('1개월'), threeMonths('3개월'), oneYear('1년'), all('전체');
  const StatsPeriod(this.label); final String label;
  /// 포함 시작일(오늘 기준 n개월 전 같은 날, all이면 null)
  DateTime? startFrom(DateTime today);
}
enum ExerciseMetric {
  maxWeight('최고 무게'), totalVolume('총 볼륨'), maxReps('최고 횟수'), totalReps('총 횟수');
  const ExerciseMetric(this.label); final String label;
  static List<ExerciseMetric> forType(RecordType t);  // weightReps: [maxWeight, totalVolume], repsOnly: [maxReps, totalReps]
  static ExerciseMetric defaultFor(RecordType t);     // maxWeight / maxReps
}
class ProgressPoint { const ProgressPoint({required this.date, required this.value}); final DateTime date; final double value; }
class PersonalRecord {
  const PersonalRecord({required this.date, required this.reps, this.weightKg});
  final DateTime date; final int reps; final double? weightKg; // repsOnly면 weightKg null
}
class ExerciseHistoryItem {
  const ExerciseHistoryItem({required this.date, required this.sets});
  final DateTime date; final List<WorkoutSet> sets; // 완료 세트만
}
class ExerciseProgress {
  const ExerciseProgress({required this.exercise, required this.points, required this.history, this.best});
  final Exercise exercise;
  final List<ProgressPoint> points;          // 기간 안, 날짜 오름차순, 운동한 날마다 1개
  final List<ExerciseHistoryItem> history;   // 기간 안, 최신순
  final PersonalRecord? best;                // 전체 기간 (PRD 5.4: 무게 동률→횟수 많은 쪽→최근 날짜)
}

// ── models/sync_status.dart
enum SyncPhase { idle, syncing, offline, authRequired, error }
class SyncStatus {
  const SyncStatus({required this.phase, required this.pendingCount, this.lastSyncedAt});
  static const initial = SyncStatus(phase: SyncPhase.idle, pendingCount: 0);
  final SyncPhase phase;
  final int pendingCount;       // is_dirty 행 수(거부된 행 제외)
  final DateTime? lastSyncedAt; // 시각 포함(현지)
}
```

화면 문구 매핑(APP-SCREENS가 구현): `offline`→`오프라인`, `authRequired`→`다시 로그인해 주세요`, `pendingCount>0`→`동기화 대기 중 (N)`(설정: `동기화 대기 N건`), 그 외→`저장됨`(설정: `모두 저장됨`). `syncing`이면 작은 진행 표시.

```dart
// ── repositories/exercise_repository.dart
abstract interface class ExerciseRepository {
  /// S6용: 숨기지 않은 종목(기본+내 종목). 정렬: 최근에 한 종목(가장 최근 workout_date 내림차순) → 나머지 이름 가나다순.
  Stream<List<Exercise>> watchPickerExercises();
  /// S11용: 내가 만든 종목 전부(숨긴 것 포함), 이름순.
  Stream<List<Exercise>> watchCustomExercises();
  /// 이름 정규화(normalizeExerciseName) 기준으로 기본+내 종목(숨김 포함) 중 같은 이름이 있는지.
  Future<bool> isNameTaken(String name, {String? excludeId});
  /// 실패: ValidationException('이미 있는 운동이에요'), ValidationException('이름은 1~30자로 입력해 주세요')
  Future<Exercise> createCustom({required String name, required BodyPart bodyPart, required RecordType recordType});
  /// recordType이 바뀌는데 기록이 있으면 ValidationException('이미 기록이 있어서 기록 방식을 바꿀 수 없어요')
  Future<void> updateCustom({required String id, required String name, required BodyPart bodyPart, required RecordType recordType});
  Future<void> setHidden(String id, {required bool hidden});
  /// 삭제 안 된 workout_exercises에서 한 번이라도 쓰였는지
  Future<bool> hasRecords(String exerciseId);
}

// ── repositories/workout_repository.dart
abstract interface class WorkoutRepository {
  // 읽기 (모두 폰 DB, 스트림은 변경 시 자동으로 새 값)
  Stream<WorkoutDay?> watchDay(DateTime date);              // 없거나 삭제됐으면 null
  Stream<WorkoutSummary?> watchSummary(DateTime date);      // 종목 0개면 null
  /// [from, to] 포함 범위에서 "운동한 날"(완료 세트 ≥1)
  Stream<Set<DateTime>> watchWorkoutDates({required DateTime from, required DateTime to});
  /// 그 달의 종목 ≥1 기록 요약, 최신순
  Stream<List<WorkoutSummary>> watchMonthSummaries(DateTime anyDayInMonth);
  Stream<PreviousExerciseRecord?> watchPreviousRecord({required String exerciseId, required DateTime before});
  /// S7: before 이전(미포함) 종목 ≥1 기록, 최신순, 최대 limit개. 다음 페이지는 before = 마지막 항목 date.
  Future<List<WorkoutSummary>> pastWorkouts({required DateTime before, int limit = 20});
  Future<WorkoutDay?> getDay(DateTime date);

  // 쓰기 — 모두 즉시 폰 DB 저장 + 부모 workout 터치(D5) + 동기화 예약(3초 디바운스).
  // date가 오늘보다 미래면 ValidationException('미래 날짜는 기록할 수 없어요').
  /// 선택 순서대로 기존 종목 뒤에 추가. 그날 workout이 없으면 UUID v5 id로 생성.
  Future<void> addExercises(DateTime date, List<String> exerciseIds);
  /// 종목과 그 세트 모두 소프트 삭제
  Future<void> removeExercise(String workoutExerciseId);
  /// delta -1 = 위로, +1 = 아래로. 범위 밖이면 무시.
  Future<void> moveExercise(String workoutExerciseId, int delta);
  /// 마지막 세트의 weightKg·reps 복사(첫 세트면 빈 칸), isCompleted=false
  Future<WorkoutSet> addSet(String workoutExerciseId);
  /// 두 값을 항상 함께 넘긴다(null = 비움). 범위 밖이면 ValidationException(set_rules 문구).
  /// 값이 비면서 완료 상태였다면 완료도 해제.
  Future<void> updateSet(String setId, {required double? weightKg, required int? reps});
  /// 완료로 바꿀 때 canComplete가 false면 ValidationException('무게와 횟수를 먼저 입력해 주세요')
  Future<void> setCompleted(String setId, {required bool completed});
  /// 마지막 세트 소프트 삭제, 삭제한 세트 반환(없으면 null) — "실행 취소"용
  Future<WorkoutSet?> removeLastSet(String workoutExerciseId);
  /// 실행 취소: deleted_at 해제
  Future<void> restoreSet(String setId);
  /// 이 종목의 지난 기록(이 workout 날짜 이전) 완료 세트를 무게·횟수만 복사해 뒤에 덧붙임(완료 꺼짐). 지난 기록 없으면 아무것도 안 함.
  Future<void> appendPreviousSets(String workoutExerciseId);
  /// sourceDate의 종목·세트를 targetDate 기존 종목 뒤에 복사. 세트 완료 꺼짐, 메모 복사 안 함, 원본 불변.
  Future<void> importWorkout({required DateTime sourceDate, required DateTime targetDate});
  /// 최대 1000자(넘으면 ValidationException('메모는 1,000자까지 쓸 수 있어요')). 빈 문자열은 null로 저장.
  Future<void> updateMemo(DateTime date, String memo);
  /// 그날 workout과 모든 자식 소프트 삭제
  Future<void> deleteDay(DateTime date);
  /// S5를 나갈 때 호출: 종목이 0개면 그날 workout 소프트 삭제(메모만 있어도 삭제)
  Future<void> discardIfEmpty(DateTime date);
}

// ── repositories/stats_repository.dart  (계산은 stats_calculator.dart, 완료 세트만 반영)
abstract interface class StatsRepository {
  Stream<WeekStats> watchWeekStats(DateTime anyDayInWeek);
  /// endingWeekOf가 속한 주까지 최근 weeks주, 오래된 주→최근 주, 기록 없는 주는 0
  Stream<List<WeeklyCount>> watchWeeklyCounts({required DateTime endingWeekOf, int weeks = 8});
  /// 완료 세트가 있는 종목만, lastDate 내림차순
  Stream<List<ExerciseStatsItem>> watchExerciseStatsList();
  Stream<ExerciseProgress> watchExerciseProgress({required String exerciseId, required StatsPeriod period,
                                                  required ExerciseMetric metric, required DateTime today});
}

// ── repositories/sync_service.dart
abstract interface class SyncService {
  Stream<SyncStatus> watchStatus();
  /// push → pull(has_more가 false가 될 때까지). 절대 throw하지 않는다(결과는 상태로). 이미 실행 중이면 끝난 뒤 한 번 더.
  Future<void> syncNow();
}

// ── logic/exercise_filter.dart
String normalizeExerciseName(String name);  // 공백 전부 제거 + 소문자
/// query 정규화 부분 일치(공백 무시) + bodyPart(null=전체) 필터. 입력 순서 유지.
List<Exercise> filterExercises(List<Exercise> all, {String query = '', BodyPart? bodyPart});

// ── logic/set_rules.dart
abstract final class SetRules {
  static const double maxWeightKg = 999.75;
  static const int maxReps = 999;
  static bool isValidWeight(double kg);   // 0 ≤ kg ≤ 999.75 && kg*4 정수
  static bool isValidReps(int reps);      // 1~999
  static bool canComplete(RecordType type, {double? weightKg, int? reps}); // weightReps: 둘 다 있음, repsOnly: reps 있음
  static const weightErrorMessage = '무게는 0~999.75kg, 0.25 단위로 입력해 주세요';
  static const repsErrorMessage = '횟수는 1~999 사이로 입력해 주세요';
}

// ── logic/stats_calculator.dart  (순수 함수, PRD 5.4 그대로. StatsRepository 구현이 사용)
abstract final class StatsCalculator {
  static WeekStats weekStats(List<WorkoutDay> days, DateTime anyDayInWeek);
  static List<WeeklyCount> weeklyCounts(List<WorkoutDay> days, {required DateTime endingWeekOf, int weeks = 8});
  static List<ExerciseStatsItem> exerciseStatsList(List<WorkoutDay> days);
  static ExerciseProgress exerciseProgress(List<WorkoutDay> days, Exercise exercise,
      {required StatsPeriod period, required ExerciseMetric metric, required DateTime today});
}

// ── logic/workout_id.dart
const workoutIdNamespace = 'a3c1e6f0-7d2b-4e59-8b1a-0c9d4e2f6a71';
/// const Uuid().v5(workoutIdNamespace, '$userId|${DateUtil.toDateKey(date)}')
String workoutIdFor(String userId, DateTime date);
```

```dart
// ── providers.dart  (기본 구현은 throw. 실제 구현은 lib/bootstrap.dart가 override, 테스트는 가짜로 override)
final exerciseRepositoryProvider = Provider<ExerciseRepository>((ref) => throw UnimplementedError('bootstrap에서 override'));
final workoutRepositoryProvider  = Provider<WorkoutRepository>((ref) => throw UnimplementedError('bootstrap에서 override'));
final statsRepositoryProvider    = Provider<StatsRepository>((ref) => throw UnimplementedError('bootstrap에서 override'));
final syncServiceProvider        = Provider<SyncService>((ref) => throw UnimplementedError('bootstrap에서 override'));

/// 오늘(날짜만). clockProvider(app_data) 기반. 앱이 다시 앞으로 나오면 invalidate된다.
final todayProvider = Provider<DateTime>((ref) => DateUtil.dateOnly(ref.watch(clockProvider).now()));

typedef DateRange = ({DateTime from, DateTime to});
typedef PreviousRecordQuery = ({String exerciseId, DateTime before});
typedef ExerciseProgressQuery = ({String exerciseId, StatsPeriod period, ExerciseMetric metric});

final workoutDayProvider       = StreamProvider.autoDispose.family<WorkoutDay?, DateTime>((ref, date) => ...watchDay(date));
final workoutSummaryProvider   = StreamProvider.autoDispose.family<WorkoutSummary?, DateTime>((ref, date) => ...watchSummary(date));
final workoutDatesProvider     = StreamProvider.autoDispose.family<Set<DateTime>, DateRange>((ref, r) => ...watchWorkoutDates(from: r.from, to: r.to));
final monthSummariesProvider   = StreamProvider.autoDispose.family<List<WorkoutSummary>, DateTime>((ref, month) => ...watchMonthSummaries(month));
final previousRecordProvider   = StreamProvider.autoDispose.family<PreviousExerciseRecord?, PreviousRecordQuery>(...);
final pickerExercisesProvider  = StreamProvider.autoDispose<List<Exercise>>(...);
final customExercisesProvider  = StreamProvider.autoDispose<List<Exercise>>(...);
final weekStatsProvider        = StreamProvider.autoDispose<WeekStats>((ref) => ...watchWeekStats(ref.watch(todayProvider)));
final weeklyCountsProvider     = StreamProvider.autoDispose<List<WeeklyCount>>((ref) => ...watchWeeklyCounts(endingWeekOf: ref.watch(todayProvider)));
final exerciseStatsListProvider = StreamProvider.autoDispose<List<ExerciseStatsItem>>(...);
final exerciseProgressProvider = StreamProvider.autoDispose.family<ExerciseProgress, ExerciseProgressQuery>(
    (ref, q) => ...watchExerciseProgress(exerciseId: q.exerciseId, period: q.period, metric: q.metric, today: ref.watch(todayProvider)));
final syncStatusProvider       = StreamProvider<SyncStatus>((ref) => ref.watch(syncServiceProvider).watchStatus());
```
화면의 일회성 동작(쓰기, `pastWorkouts`, `getDay`, `isNameTaken`, `hasRecords`, `syncNow`)은 `ref.read(xxxRepositoryProvider).method(...)`로 직접 호출. 화면 전용 상태(S7 페이지네이션, 선택 칩 등)는 `features/**` 안에서 APP-SCREENS가 만든다.

### 4.5 apps/workout/lib/data — 구현 (APP-DATA, 화면은 모름)

```
lib/bootstrap.dart                         Future<List<Override>> createAppOverrides()  // DB 열기 + 아래 구현을 domain provider와 signOutCleanupProvider에 연결
lib/data/local/workout_database.dart       @DriftDatabase, schemaVersion 1, driftDatabase(name: 'workout')
lib/data/local/workout_database.g.dart     생성 파일(커밋)
lib/data/local/tables.dart                 drift 테이블
lib/data/local/default_exercises.dart      §2.3
lib/data/repositories/drift_exercise_repository.dart
lib/data/repositories/drift_workout_repository.dart
lib/data/repositories/drift_stats_repository.dart
lib/data/sync/sync_api.dart                interface WorkoutSyncApi { Future<PushResult> push(PushPayload); Future<PullResult> pull({required int since, int limit = 500}); } + ApiClient 구현
lib/data/sync/sync_models.dart             PushPayload/PushResult/PullResult (JSON ↔ §3)
lib/data/sync/sync_engine.dart             implements SyncService
lib/data/sync/sync_lifecycle.dart          SyncLifecycle 위젯: 시작·resume·연결 회복 때 syncNow, resume 때 todayProvider invalidate, 로그인 사용자 변경 감지
```
로컬 테이블 규칙:
- 서버와 같은 컬럼(+ `exercises.is_custom`, 로컬엔 `user_id` 불필요). 타임스탬프는 **UTC epoch 밀리초 int**(`created_at_ms`, `updated_at_ms`, `deleted_at_ms`), 날짜는 `'YYYY-MM-DD'` text. 행마다 `is_dirty`(bool), `sync_rejected`(bool).
- `sync_state`(1행): `owner_user_id`, `pull_cursor`(int, 0), `last_synced_at_ms`.
- 쓰기 때 `updated_at = max(now, 이전 updated_at + 1)`, `is_dirty = true`, `sync_rejected = false`.
- push: dirty·미거부 행을 exercises(is_custom만)→workouts→workout_exercises→sets 순으로 최대 500행씩, 보낸 `(id, updated_at)` 스냅샷을 기억. 응답 후 `applied+ignored` 중 **updated_at이 스냅샷과 같은 행만** dirty 해제, `rejected`는 `sync_rejected=true, is_dirty=false`(debugPrint로 이유 기록). 남은 dirty가 없거나 20회 반복하면 종료.
- pull: `since = pull_cursor`. 행마다 로컬 없음→삽입 / 로컬 not dirty→덮어쓰기 / 로컬 dirty→`incoming.updated_at > local.updated_at`일 때만 덮어쓰고 dirty 해제. 페이지마다 같은 트랜잭션에서 `pull_cursor` 저장.
- 트리거: SyncLifecycle 시작(로그인 상태일 때), resume, 오프라인→온라인, 로컬 쓰기 3초 디바운스, `syncNow()`. 실패 시 백오프 5s→10s→20s… 최대 5분. `NetworkException`→`offline`, 401(갱신 재시도 후)→`authRequired` + `authController.sessionExpired()`, 기타→`error`.
- `signOutCleanupProvider` override: 기본 종목 외 모든 행 삭제 + `sync_state` 초기화. 로그인 시 `owner_user_id`가 다르면 같은 정리 후 `owner_user_id` 저장.
- workout id는 `workoutIdFor(currentUserId, date)`; currentUserId는 `authControllerProvider`의 사용자.

### 4.6 main.dart (APP-DATA)

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final overrides = await createAppOverrides();
  runApp(ProviderScope(overrides: overrides, child: const SyncLifecycle(child: WorkoutApp())));
}
```
`WorkoutApp`(app.dart)은 APP-SCREENS 소유. 이름·생성자(`const WorkoutApp({super.key})`) 유지.

---

## 5. 화면 → 파일 지도 (APP-SCREENS)

### 5.1 라우팅 (go_router, `lib/router.dart`)

`final routerProvider = Provider<GoRouter>(...)` — `authControllerProvider`를 듣고 `refreshListenable`로 리다이렉트:
- 상태 loading → `/splash`, 사용자 null → `/login`·`/signup`만 허용, 사용자 있음 → `/login`·`/signup`·`/splash`에서 `/home`으로.

| 경로 | 화면 | 네비게이터 | 비고 |
|------|------|-----------|------|
| `/splash` | S0 | 루트 | |
| `/login` | S1 | 루트 | |
| `/signup` | S2 | 루트 | |
| `/home` | S3 | 탭 0 | StatefulShellRoute.indexedStack |
| `/history` | S4 | 탭 1 | |
| `/stats` | S8 | 탭 2 | |
| `/settings` | S10 | 탭 3 | |
| `/workout/:date` | S5 | 루트(탭 위) | `date`=`YYYY-MM-DD`, 미래면 `/home`으로. `?pick=1`이면 열자마자 S6 push |
| `/workout/:date/pick` | S6 (+S6-1 시트) | 루트 | 추가 시 `addExercises` 후 pop |
| `/workout/:date/import` | S7 | 루트 | 불러오기 후 `/workout/:date`로 교체(pushReplacement) |
| `/stats/exercise/:exerciseId` | S9 | 루트 | |
| `/settings/exercises` | S11 | 루트 | |

### 5.2 파일

```
lib/app.dart                                   MaterialApp.router(theme: AppTheme.light(seedColor: workoutBrandColor), routerConfig: ref.watch(routerProvider)); workoutBrandColor 유지
lib/router.dart
lib/features/splash/splash_screen.dart         S0
lib/features/auth/login_screen.dart            S1
lib/features/auth/signup_screen.dart           S2
lib/features/auth/auth_validators.dart         이메일 형식, 8자 이상, 확인 일치
lib/features/shell/main_shell.dart             하단 탭(홈·기록·통계·설정)
lib/features/shell/sync_status_badge.dart      syncStatusProvider + isOnlineProvider → 문구(§4.4 매핑)
lib/features/common/workout_summary_card.dart  S3·S4 공용 카드
lib/features/home/home_screen.dart             S3
lib/features/home/week_strip.dart              주간 날짜 줄(스와이프, 미래 흐림, 점=workoutDatesProvider)
lib/features/history/history_screen.dart       S4
lib/features/history/month_calendar.dart
lib/features/workout/workout_screen.dart       S5 (나갈 때 discardIfEmpty)
lib/features/workout/exercise_entry_card.dart
lib/features/workout/set_row.dart              0.5초 디바운스 후 updateSet
lib/features/workout/number_input_formatters.dart  kg: 소수점 2자리·0~999.75 / 회: 정수 1~999 (SetRules 사용)
lib/features/exercise_picker/exercise_picker_screen.dart  S6 (filterExercises 사용)
lib/features/exercise_picker/exercise_form_sheet.dart     S6-1 생성 + S11 수정 겸용
lib/features/import/import_workout_screen.dart S7 (20개씩 무한 스크롤)
lib/features/stats/stats_screen.dart           S8
lib/features/stats/weekly_bar_chart.dart       fl_chart BarChart
lib/features/stats/exercise_progress_screen.dart S9
lib/features/stats/progress_line_chart.dart    fl_chart LineChart
lib/features/settings/settings_screen.dart     S10 (이메일, 동기화 상태·마지막 시각·[지금 동기화], 내 종목, 개인정보처리방침 링크, 로그아웃, 계정 삭제, 버전)
lib/features/settings/delete_account_flow.dart 2단계 확인(경고 → 이메일 입력 일치) → authController.deleteAccount()
lib/features/settings/app_version_provider.dart package_info_plus + ShorebirdUpdater().readCurrentPatch() → '0.1.0 (패치 3)'
lib/features/settings/url_launcher_provider.dart Provider<Future<bool> Function(Uri)> (테스트에서 override)
lib/features/settings/my_exercises_screen.dart S11
```
삭제: `lib/home_screen.dart`(기존 공장 확인용).

### 5.3 앱 `.env` 키 (APP-DATA가 `.env.example`·`.env`·`Env`에 추가)

> **→ §9 우선:** `DATA_API_URL` 추가, `API_BASE_URL`은 사용 안 함(§9.4).

| 키 | 예 | 출처 |
|----|-----|------|
| `APP_ENV` | `dev` | 기존 |
| `API_BASE_URL` | `http://localhost:8787` / `https://app-factory-backend.<계정>.workers.dev` | 기존 |
| `NEON_AUTH_URL` | `https://ep-xxx.neonauth.<region>.aws.neon.tech/neondb/auth` | 기존 |
| `PRIVACY_POLICY_URL` | `http://localhost:8787/privacy/workout` / `https://app-factory-backend.<계정>.workers.dev/privacy/workout` | **신규** |

### 5.4 packages/ui에 추가할 범용 위젯 (APP-SCREENS, app_core/app_data import 금지)

```dart
Future<bool> showConfirmDialog(BuildContext context, {required String title, String? message,
    String confirmLabel = '확인', String cancelLabel = '취소', bool destructive = false});
void showUndoSnackBar(BuildContext context, {required String message, required VoidCallback onUndo,
    Duration duration = const Duration(seconds: 5)}); // 액션 '실행 취소'
class LoadingView extends StatelessWidget { const LoadingView({super.key}); }
class ErrorView extends StatelessWidget { const ErrorView({super.key, required this.message, this.onRetry}); } // 버튼 '다시 시도'
class SectionHeader extends StatelessWidget { const SectionHeader({super.key, required this.title, this.trailing}); }
```
`app_ui.dart`에 export. 색·간격은 `AppSpacing`/`AppRadius`/`colorScheme`만.

### 5.5 화면 공통 규칙

- 모든 에러: `on AppException catch (e)` → `e.message`를 스낵바/인라인으로. 그 외 예외는 `const UnknownException().message`.
- 비동기 값: `AsyncValue.when` → `LoadingView` / `ErrorView` / 내용. 빈 상태는 `EmptyState`(PRD 문구 그대로).
- 터치 영역 ≥ 44pt(`AppSize.buttonHeight` 등), 숫자 키패드(`TextInputType.numberWithOptions(decimal: true)` / `TextInputType.number`).
- 날짜를 provider family 키로 넘길 때 항상 `DateUtil.dateOnly`.

---

## 6. 작업 분담 (파일 소유권 — 한 파일은 한 에이전트만)

### 6.0 공통 진행 규칙

- **APP-DATA Phase 0 (가장 먼저, 다른 일보다 우선)**: ① 모든 pubspec 수정(§6.2) ② 루트에서 `melos bootstrap` ③ `apps/workout/lib/domain/**` 전체를 §4.4대로 작성(로직 함수 본문은 `throw UnimplementedError()`여도 됨 — 시그니처가 먼저) ④ `packages/core`의 §4.2 시그니처, `packages/data`의 §4.3 시그니처 추가. 끝나면 `apps/workout/lib/domain/domain.dart`가 존재하는 것이 신호다.
- APP-SCREENS는 바로 코드를 쓰기 시작해도 되지만, **`flutter analyze`/`flutter test`는 `apps/workout/lib/domain/domain.dart`가 생긴 뒤에** 돌린다.
- `melos bootstrap`은 **APP-DATA만** 실행한다(pubspec.lock 충돌 방지). 나머지는 `flutter test <경로>`, `flutter analyze <경로>`, `dart test`만 쓴다.
- 작업 중 분석은 자기 범위만: APP-DATA `flutter analyze packages/core packages/data apps/workout/lib/domain apps/workout/lib/data apps/workout/test/domain apps/workout/test/data`, APP-SCREENS `flutter analyze apps/workout/lib/features apps/workout/lib/app.dart apps/workout/lib/router.dart apps/workout/test/features packages/ui`. 최종 게이트는 각자 `melos analyze && melos test`(+BACKEND `npm --prefix apps/backend run check`).
- 계약(§3, §4.4)을 바꿔야 할 것 같으면 바꾸지 말고 최종 보고에 적는다.
- `CLAUDE.md`, `docs/**`는 아무도 수정하지 않는다(리드가 통합 후 갱신).

### 6.1 BACKEND — `apps/backend/**`만

> **[역사 기록 — Hono 백엔드 시절]** `apps/backend`는 동결·사용 안 함. 지우지 않고 남겨 둔 기록이며 지금의 정답은 §9.

> **→ §9 우선:** BACKEND는 DB 에이전트가 되어 `db/**`만 맡는다. `apps/backend/**`는 수정 금지(§9.6).

| 파일 | 작업 |
|------|------|
| `migrations/0001_workout.sql` | 생성(§2.2 그대로) |
| `scripts/migrate.mjs` | 생성(§2.1) |
| `package.json`, `package-lock.json` | `db:migrate` 스크립트, devDependency `"@electric-sql/pglite": "0.5.10"` |
| `src/env.ts` | Bindings에 `PRIVACY_CONTACT_EMAIL?`, `PRIVACY_DATA_REGION?`, `NEON_API_KEY?`, `NEON_PROJECT_ID?`, `NEON_BRANCH_ID?` 추가 |
| `src/lib/db.ts` | `Db` 인터페이스 `{ query<T>(text, params?): Promise<T[]>; transaction(qs: {text: string; params?: unknown[]}[]): Promise<unknown[][]> }` + neon 구현. 테스트가 PGlite 구현을 주입할 수 있게 |
| `src/app.ts` (새) | `createApp({ dbFactory, getKeys })` — 라우트 조립. `src/index.ts`는 `export default createApp({ dbFactory: neonDb, getKeys: remoteKeys })` |
| `src/index.ts` | 위처럼 수정. `/privacy`는 인증 미들웨어 **앞**에 |
| `src/middleware/auth.ts` | 필요 시 `remoteKeys` export만(검증 로직 유지) |
| `src/routes/workout/index.ts`, `src/routes/workout/sync-push.ts`, `src/routes/workout/sync-pull.ts`, `src/routes/workout/validate.ts` | §3.2, §3.3. `app.route('/v1/workout', workout)` |
| `src/routes/me.ts` | `DELETE /` 추가(§3.4) |
| `src/routes/privacy.ts`, `src/privacy/workout.ts` | §3.5 |
| `src/lib/user-data.ts`, `src/lib/auth-user-deleter.ts` | §3.4 |
| `wrangler.jsonc` | `vars`에 `"PRIVACY_CONTACT_EMAIL": ""`, `"PRIVACY_DATA_REGION": ""` 추가 후 `npm run cf-typegen` |
| `worker-configuration.d.ts` | cf-typegen 결과 |
| `.env.example` | `NEON_API_KEY`, `NEON_PROJECT_ID`, `NEON_BRANCH_ID`, `PRIVACY_CONTACT_EMAIL`, `PRIVACY_DATA_REGION` 키+설명(값 없음). `.env`에도 같은 키를 빈 값으로 |
| `README.md` | 새 엔드포인트·`npm run db:migrate` 한 줄씩 |
| `test/**` | §7.1 |

### 6.2 APP-DATA — pubspec 전부 + `packages/core`, `packages/data`, `apps/workout`의 domain/data/부트스트랩

> **→ §9 우선:** 추가 변경 목록은 §9.6.

| 파일 | 작업 |
|------|------|
| `pubspec.yaml`(루트) | `melos.command.bootstrap.dependencies`에 `drift: ^2.35.3`, `drift_flutter: ^0.3.1`, `uuid: ^4.6.0`, `go_router: ^18.1.2`, `fl_chart: ^1.3.0`, `url_launcher: ^6.3.3`, `package_info_plus: ^10.2.2`, `shorebird_code_push: ^2.0.7`, `connectivity_plus: ^7.3.2` / `dev_dependencies`에 `drift_dev: ^2.35.2`, `build_runner: ^2.17.1`. scripts에 `gen:workout`(`cd apps/workout && dart run build_runner build --delete-conflicting-outputs`), `backend:migrate`(`npm --prefix apps/backend run db:migrate`). **실제 결과:** `build_runner: ^2.16.1`(analyzer 충돌), `gen:workout`은 `--delete-conflicting-outputs` 없이, `backend:migrate`는 없음(§9.3), 대신 `db:install`·`db:migrate`·`db:test` |
| `pubspec.lock` | bootstrap 결과 |
| `apps/workout/pubspec.yaml` | dependencies: 위 앱용 9개 중 connectivity_plus 제외 전부(+기존). dev: `drift_dev`, `build_runner`. `flutter.assets`의 `shorebird.yaml` 유지 |
| `packages/data/pubspec.yaml` | `connectivity_plus` 추가 |
| `packages/ui/pubspec.yaml`, `packages/core/pubspec.yaml` | 변경 없음(필요 시 APP-DATA만 수정) |
| `apps/workout/analysis_options.yaml` | `analyzer.exclude`에 `lib/**/*.g.dart` 추가 |
| `apps/workout/.env.example`, `apps/workout/.env` | `PRIVACY_POLICY_URL` 추가(설명 포함, .env는 로컬 값) |
| `packages/core/lib/**`, `packages/core/test/**` | §4.2 |
| `packages/data/lib/**`, `packages/data/test/**` | §4.3 |
| `apps/workout/lib/main.dart` | §4.6 |
| `apps/workout/lib/bootstrap.dart` | §4.5 |
| `apps/workout/lib/domain/**` | §4.4 (Phase 0) |
| `apps/workout/lib/data/**` | §4.5 (생성 파일 포함, 커밋) |
| `apps/workout/test/domain/**`, `apps/workout/test/data/**` | §7.2 |

### 6.3 APP-SCREENS — 화면과 범용 위젯

| 파일 | 작업 |
|------|------|
| `apps/workout/lib/app.dart` | 다시 작성(§5.2) |
| `apps/workout/lib/router.dart` | 생성(§5.1) |
| `apps/workout/lib/home_screen.dart` | 삭제 |
| `apps/workout/lib/features/**` | 생성(§5.2) |
| `apps/workout/test/app_test.dart` | 다시 작성 |
| `apps/workout/test/features/**`, `apps/workout/test/fakes/**` | §7.3 (가짜 리포지토리·SyncService·AuthRepository) |
| `packages/ui/lib/src/widgets/**`(새 파일), `packages/ui/lib/app_ui.dart`, `packages/ui/test/**` | §5.4 |

APP-SCREENS가 쓰는 의존성(APP-DATA가 Phase 0에 추가): `go_router`, `fl_chart`, `url_launcher`, `package_info_plus`, `shorebird_code_push` (+ 기존 `flutter_riverpod`, `app_*`). 다른 패키지가 필요하면 추가하지 말고 최종 보고에 적는다.

플랫폼 파일(`ios/**`, `android/**`)은 이번에 아무도 수정하지 않는다(INTERNET 권한·로컬 네트워크 설정은 이미 있음).

---

## 7. 테스트 계획 (각자 작성하고 통과해야 끝)

> **→ §9 우선:** DB 에이전트 테스트는 §9.7(PGlite + RPC + 권한 검사).

### 7.1 BACKEND (vitest, PGlite에 `0001_workout.sql` 적용; 테스트 셋업에서 `neon_auth` 스키마 스텁 생성: `"user"(id text primary key, email text)`, `session(id text, "userId" text)`, `account(id text, "userId" text)`)

> **[역사 기록 — Hono 백엔드 시절]** `apps/backend`는 동결·사용 안 함. 지우지 않고 남겨 둔 기록이며 지금의 정답은 §9.

- 마이그레이션: 적용 성공, 기본 종목 54개, 같은 파일 재적용(ON CONFLICT) 안전, `server_seq`가 INSERT/UPDATE마다 증가.
- push: 새 행 applied / 오래된 updated_at ignored / 더 새 updated_at applied로 덮어씀 / 같은 updated_at ignored / 다른 사용자 행 id → forbidden / 기본 종목 id 수정 → forbidden / 값 범위 위반(무게 1000, 42.3, reps 0, 완료인데 reps null, 이름 31자, memo 1001자, 미래 날짜) → rejected, **나머지 행은 applied** / 같은 날짜 다른 id → workout_date_conflict / 501행 → 400 too_many_rows / 배열 아님 → 400 invalid_body / 토큰 없음 → 401.
- pull: since=0이면 기본 종목 + 내 행, 다른 사용자 행 없음 / limit·has_more·next_cursor 페이지 넘김으로 전체를 빠짐·중복 없이 받음 / 삭제 표시 행 포함 / `weight_kg` number, `workout_date` 'YYYY-MM-DD', `server_seq` number / 잘못된 since → 400 invalid_query.
- DELETE /v1/me: SQL 경로에서 내 4개 테이블 행 0개 + neon_auth 스텁 행 삭제, 다른 사용자 행 유지, 두 번 호출해도 200 / Neon API 경로(env 설정 + fetch 가짜): 데이터 삭제 후 올바른 URL·헤더로 DELETE 호출, API 500이면 502 auth_delete_failed.
- privacy: `/privacy/workout` 200 text/html, '개인정보' 포함, 인증 없이 접근 / `/privacy` 302 / 연락처 env가 HTML 이스케이프됨.
- 기존 테스트 유지.

### 7.2 APP-DATA (`flutter test`; drift는 `NativeDatabase.memory()`)

- core: 새 Formatters/DateUtil 함수, Env `PRIVACY_POLICY_URL`.
- data: NeonAuthRepository — 오프라인에서 currentUser가 캐시 사용자 반환 / `set-auth-jwt` 없을 때 `/token` 사용 / 422 `USER_ALREADY_EXISTS…` → '이미 가입된 이메일이에요' / sign-out 403이어도 로컬 삭제 / get-session의 새 쿠키 저장. ApiClient 401→갱신 재시도 1회. ApiAccountRepository가 `DELETE /v1/me` 호출. AuthController: 로그인 실패 시 state가 AsyncData(null) 유지, signOut이 정리 훅 호출, deleteAccount 실패 시 훅 미호출, sessionExpired는 훅 미호출.
- domain 로직: `normalizeExerciseName`/`filterExercises`('벤치' → 벤치프레스·인클라인 벤치프레스·덤벨 벤치프레스, '벤치 프레스' 중복 판정, 부위 필터) / `SetRules`(42.5 OK, 42.3·1000·-1 NG) / `workoutIdFor` 결정성 / `StatsCalculator`: PRD F3 완료 기준 전부(월·수·금 → 3회, 일 23:59 vs 월 00:00 주 경계, 미완료만인 날 제외, 8주 0 채움, 볼륨·지난주 대비, 50→55→60 그래프·PR 60, 총 볼륨 지표, 1개월 기간, repsOnly 지표, PR 동률 규칙), `WorkoutSummary.fromDay`(40kg×10 완료 2 + 미완료 1 → 2세트·800kg).
- drift 리포지토리: `default_exercises_test.dart`(54개, SQL 파일과 일치) / addExercises 순서·UUID v5 / addSet 복사 / updateSet·setCompleted 검증 / removeLastSet+restoreSet / moveExercise 영속 / importWorkout(뒤에 덧붙임, 완료 꺼짐, 원본 불변, 메모 미복사) / appendPreviousSets / watchPreviousRecord("이 날짜 이전") / discardIfEmpty → watchWorkoutDates에 점 없음 / deleteDay 자식까지 소프트 삭제 / 미래 날짜 거부 / 이름 중복 거부 / 기록 있으면 recordType 변경 거부 / 숨김 종목은 picker에서 제외 / 정렬(최근 사용 먼저) / 쓰기마다 is_dirty / 1년치(250일×6종목×4세트) 시드 후 `watchMonthSummaries`·통계 1초 이내.
- 동기화(가짜 `WorkoutSyncApi` = 메모리 LWW 서버): push 페이로드 형식(§3.2) / applied·ignored 후 dirty 해제, 전송 중 수정된 행은 dirty 유지 / rejected 행은 대기 건수에서 빠지고 나머지 정상 / pull 페이지 반복·커서 저장 / pull LWW 3가지 경우 / **두 기기 시나리오**(DB 2개 + 서버 1개): A 기록→B 보임, 둘 다 오프라인 같은 날 다른 종목 → 둘 다 보임(같은 workout id), 같은 세트 다르게 수정 → 나중 값, 삭제 전파 / push 도중 네트워크 오류 → 중복·유실 없음, 다음 sync에 완료 / 상태: 오프라인·대기 N·authRequired / 로그아웃 정리 훅이 기본 종목만 남김 / 다른 사용자 로그인 시 정리.

### 7.3 APP-SCREENS (`flutter test`, 위젯 테스트, `test/fakes/`의 가짜로 domain provider·`authRepositoryProvider`·`clockProvider` override)

- 라우팅: 세션 없음 → S1, 있음 → S3, 로그인 성공 → S3, 로그아웃 → S1.
- S1/S2: 버튼 활성 조건, 오류 문구('이메일 또는 비밀번호가 맞지 않아요', '이미 가입된 이메일이에요', '인터넷 연결을 확인해 주세요'), 비밀번호 보기 토글, 8자·확인 검사.
- S3: '이번 주 N회', 오늘 선택, 점은 workoutDates에만, 미래 날짜 탭 무시, 카드 내용(종목 수·완료 세트·볼륨·부위·이름 4개+"외 N개"), 빈 상태 두 버튼 이동.
- S4: 월 이동, 이번 달에서 다음 달 비활성, 목록 최신순, 빈 문구.
- S5: 종목 카드 번호·부위·이름, 지난 기록 줄/'첫 기록이에요', 세트 추가/삭제+실행 취소 스낵바, kg 입력 42.5 허용·1000 거부, repsOnly는 kg 열 없음, 빈 세트 완료 버튼 비활성, ⋮ 위/아래 이동 호출, 전체 삭제 확인 창, 나갈 때 discardIfEmpty 호출, 메모 1000자 제한.
- S6/S6-1: 검색 '벤치', 부위 '등' 필터, 다중 선택 순서대로 `addExercises` 호출, "'검색어' 새로 만들기", 중복 이름 '이미 있는 운동이에요', 만들면 선택됨.
- S7: 목록·미리보기·불러오기 호출 후 S5, 빈 문구, 스크롤 시 다음 20개 요청.
- S8/S9: 이번 주 카드·증감 문구, 막대 8개, 종목 목록·빈 상태, S9 기간/지표 전환 시 provider 인자 변경, 점 1개면 '기록이 2번 이상 쌓이면 그래프가 보여요', PR 카드.
- S10/S11: 동기화 문구 3종, [지금 동기화] → syncNow, 대기 N건일 때 로그아웃 경고 문구, 계정 삭제 2단계(이메일 불일치 시 버튼 비활성) → deleteAccount, 오프라인 오류 문구 표시, 개인정보처리방침 탭 → `PRIVACY_POLICY_URL`로 launcher 호출, 내 종목 목록·숨기기·수정 시트.
- packages/ui: 새 위젯 각각 1개 이상.

---

## 8. 실제 Neon 계정으로 확인해야 할 위험

> **[역사 기록 — Hono 백엔드 시절]** `apps/backend`는 동결·사용 안 함. 지우지 않고 남겨 둔 기록이며 지금의 정답은 §9.

> **→ §9 우선:** R1·R3·R4·R5·R8은 NEON-CHECK로 확인 완료/대체. 새 위험은 §9.8.

| # | 위험 | 확인 방법 | 막히면 |
|---|------|----------|--------|
| R1 | 네이티브 앱(Origin 없음)의 `sign-up/email`·`sign-in/email`이 Neon 관리형 프록시에서 거부될 수 있음(로드맵상 standalone 미지원) | `curl -i -X POST "$NEON_AUTH_URL/sign-in/email" -H 'content-type: application/json' -d '{"email":"…","password":"…"}'` → 200 + `set-cookie` 확인 | 콘솔 Domains에 백엔드 주소(예 `https://app-factory-backend.<계정>.workers.dev`)를 trusted domain으로 추가하고, 앱이 그 값을 `Origin` 헤더로 보내도록 `NeonAuthRepository`만 수정 |
| R2 | 경로 접두사: 문서 일부가 `{NEON_AUTH_URL}/auth/sign-in/email`로 표기 | `$NEON_AUTH_URL/reference` 또는 `/open-api/generate-schema`에서 실제 경로 확인 | `NeonAuthRepository`의 경로 상수만 수정 |
| R3 | `get-session`이 `set-auth-jwt` 헤더를 주는지 / `/token`이 동작하는지 | `curl -i "$NEON_AUTH_URL/get-session" -H "Cookie: __Secure-neonauth.session_token=<값>"`, `curl "$NEON_AUTH_URL/token" -H "Cookie: …"` | 동작하는 쪽만 사용 |
| R4 | 실제 JWT로 백엔드 검증(iss=origin, EdDSA, JWKS 경로) | 받은 JWT로 `curl -H "Authorization: Bearer $JWT" $API/v1/me` → `{userId}` | `middleware/auth.ts`의 issuer/JWKS URL 조정 |
| R5 | SQL로 `neon_auth` 행 삭제 권한(`neondb_owner`가 `neon_auth` 스키마에 DELETE 가능한지) + 삭제 후 같은 이메일 로그인 불가 | 테스트 계정으로 앱에서 계정 삭제 → 콘솔 Auth → Users에서 사라졌는지, 같은 이메일 로그인 실패 확인 | Neon API 경로로 전환: `NEON_API_KEY`(프로젝트 범위 키), `NEON_PROJECT_ID`, `NEON_BRANCH_ID` 등록(D11) |
| R6 | 이메일 인증이 켜져 있으면 가입 응답에 세션 쿠키가 없음 → "가입 즉시 로그인" 실패 | 콘솔 Auth 설정에서 이메일 인증 OFF 확인 | PRD 범위 밖(이메일 인증 안 함)이므로 OFF 유지 |
| R7 | 세션 만료 기간(Better Auth 기본 7일, 사용 시 연장) — 오래 안 열면 재로그인 필요 | 콘솔 설정 확인 | 만료 시에도 폰 기록은 남음(D10). 필요하면 콘솔에서 연장 가능한지 확인 |
| R8 | `sign-out`(쿠키 POST)이 Origin 없음으로 403 | curl로 확인 | 이미 무시하도록 설계(D10). 서버 세션은 만료까지 남지만 토큰은 폰에서 삭제됨 |
| R9 | Better Auth 에러 코드 문자열(`USER_ALREADY_EXISTS…`, `INVALID_EMAIL_OR_PASSWORD`)이 버전마다 다를 수 있음 | 중복 가입·틀린 비밀번호 curl 응답 확인 | 매핑 표만 수정 |
| R10 | 계정 삭제 직후 15분간 기존 JWT가 유효 | - | 앱이 즉시 폰 데이터·세션을 지우므로 실사용 영향 없음 |

---

## 9. Data API 전환 (이 섹션이 §3, §6.1, §7.1, §2.1보다 우선)

> 결정(2026-11-02, 앱 주인): **별도 서버 없음.** 앱은 Hono/Workers 대신 **Neon Data API**(PostgREST 호환 REST)에 직접 붙는다. 인증은 Neon Auth JWT(`Authorization: Bearer`), 보호는 GRANT + RLS(`auth.user_id()`, pg_session_jwt). Neon 프로젝트는 **새로 만든다**(빈 DB, URL 전부 바뀜, env 키 이름은 그대로).
> 이 섹션과 앞 섹션이 다르면 **이 섹션이 이긴다.** 앞 섹션 중 §2.2(0001 SQL), §2.3, §4.4(domain 계약), §5(화면)는 그대로 유효하다.

### 9.0 공식 문서·실제 인스턴스 확인 (2026-11-02)

| 항목 | 내용 | 출처 |
|------|------|------|
| Data API URL | `https://<ep>.apirest.c-3.ap-southeast-1.aws.neon.tech/neondb/rest/v1` (앱 `.env`의 `DATA_API_URL`) | 콘솔, data-api/get-started |
| 역할 | 요청마다 JWT의 `role` 클레임으로 `SET ROLE`. `role: "authenticated"` → `authenticated`, 클레임 없음 → `anonymous`(기본 권한 없음). Neon Auth JWT는 `role: "authenticated"`를 넣는다(NEON-CHECK 확인) | data-api/access-control |
| 콘솔 "Grant public schema access" | 켜면 `GRANT USAGE ON SCHEMA public TO authenticated; GRANT SELECT, UPDATE, INSERT, DELETE ON ALL TABLES IN SCHEMA public TO authenticated; ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, UPDATE, INSERT, DELETE ON TABLES TO authenticated; GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;`. **새 프로젝트에서는 끈다.** 0002는 이 문장들을 되돌리는 REVOKE를 넣어 켜져 있어도 안전하게 만든다 | data-api/get-started |
| `auth.user_id()` | JWT `sub`를 text로(`auth.uid()`는 uuid). Data API를 켜면 pg_session_jwt가 **자동 설치**됨(직접 설치 금지) | extensions/pg_session_jwt |
| RPC | PostgREST 규칙: `POST <DATA_API_URL>/rpc/<함수>`, 본문 JSON 키 = 인자 이름, 스칼라 jsonb 반환값이 응답 본문 그대로 | data-api/get-started, PostgREST |
| 스키마 캐시 | 함수·테이블을 바꾼 뒤 **반드시 새로고침**: 콘솔 Data API → "Refresh schema cache", 또는 `neon data-api refresh-schema --database neondb`, 또는 Neon API `PATCH /projects/{p}/branches/{b}/data-api/neondb` 본문 `{}` | data-api/get-started, manage |
| 노출 스키마 | 기본 `public`만. 그래서 내부 함수는 `workout_private` 스키마에 둔다 | data-api/manage |
| Advisor | "Function search path mutable"(WARN) → 모든 함수에 `SET search_path = ''`. SECURITY DEFINER 뷰 금지 | data-api/database-advisor |
| 게이트웨이 인증 오류 | 토큰 없음·만료·위조 등 **전부 HTTP 400 + `code: null`**(401 아님, 키는 `detail`). 예: `missing authentication credentials: required authorization bearer token in JWT format`, `JWT token has expired…`, `signature error`, `Provided authentication token is not a valid JWT encoding` | 실제 인스턴스 |
| 막 발급된 JWT | 받은 직후 첫 호출이 **가끔** 우리 함수의 42501 "로그인이 필요해요"(HTTP 403)를 받는다. 같은 토큰으로 다시 보내면 통과 → §9.4 재시도 정책 | 실제 인스턴스 |
| `auth` 스키마 권한 | `auth`(pg_session_jwt)는 cloud_admin 소유이고 `authenticated`에 **USAGE가 없다.** RLS 정책 안의 `auth.user_id()`는 정책 생성 때 이름이 풀려 동작하지만, **SECURITY INVOKER plpgsql 함수** 안에서는 "permission denied for schema auth"(42501, HTTP 403). `neondb_owner`는 이 권한을 줄 수 없음 → `auth.user_id()`를 부르는 함수는 전부 SECURITY DEFINER + `SET search_path = ''`(→ `0003_pull_security_definer.sql`) | 실제 인스턴스 |
| Neon Auth (D8 보정) | 쿠키 이름 **`__Secure-neon-auth.session_token`**, 값은 `set-cookie`에 온 그대로(URL 인코딩 상태) 저장·전송. 인증 서버로 가는 **모든 POST에 `Origin: <NEON_AUTH_URL의 origin>`** 필요(없으면 sign-up 400 `MISSING_ORIGIN`, sign-out 403). JWT는 `GET /get-session`의 `set-auth-jwt` 헤더(대안 `GET /token`): EdDSA, 15분, `sub` = 사용자 UUID, `iss` = `aud` = auth origin. 이메일 인증 OFF, 세션 7일, `/delete-user`는 꺼져 있음. `neon_auth` id는 uuid, `neondb_owner`가 `neon_auth."user"` DELETE 가능(session·account CASCADE) → 계정 삭제는 SQL. 리전 ap-southeast-1(싱가포르) | NEON-CHECK |

### 9.1 결정 (앞 섹션 대체)

| # | 결정 | 이유 |
|---|------|------|
| E1 | DB 코드는 루트 **`db/`** (npm 패키지, Dart 워크스페이스 밖). 마이그레이션 = `0001_workout.sql`(§2.2 그대로, 변경 없음) + **`0002_data_api.sql`**(§9.2) + **`0003_pull_security_definer.sql`**(E5, 실제 인스턴스에서 추가) | 백엔드 앱이 없으므로 앱 공장 공용 DB 폴더. 0001은 이미 검증됨, Data API 계층만 분리 |
| E2 | **최소 권한**: `authenticated`에는 `USAGE ON SCHEMA public`, workout_ 테이블 `SELECT`(RLS 적용), RPC 3개 `EXECUTE`만. `anonymous`는 아무것도 없음. 테이블 직접 INSERT/UPDATE/DELETE **불가** → 쓰기는 RPC만(LWW·검증 우회 불가) | 콘솔 체크박스와 무관하게 안전 |
| E3 | **모든 public 테이블 RLS ON**(`schema_migrations` 포함, 정책 없음 = 전부 차단). workout_ 테이블은 SELECT 정책: 내 행 + (exercises만) 기본 종목 | 다층 방어 |
| E4 | `workout_sync_push` = **SECURITY DEFINER** | 남의 행 id를 `forbidden`으로 판정하려면 RLS 밖에서 봐야 하고(RLS 안이면 충돌 시 ON CONFLICT가 RLS 오류로 배치 전체를 깨뜨림), 테이블 쓰기 권한을 `authenticated`에 주지 않기 위해. 모든 문장이 `v_uid = auth.user_id()`로 직접 제한 |
| E5 | `workout_sync_pull` = **SECURITY DEFINER**(STABLE). 0002에서는 INVOKER로 만들었고 **`0003_pull_security_definer.sql`이 `ALTER FUNCTION ... SECURITY DEFINER`로 바꾼다**(API 계약은 그대로) | 원래 계획(INVOKER: RLS + `user_id` 조건 이중 보호)은 실제 Neon에서 실패: `authenticated`에 `auth` 스키마 USAGE가 없어 INVOKER 함수의 `auth.user_id()`가 42501(§9.0). 함수 본문의 모든 SELECT가 이미 `user_id = v_uid`(exercises는 `OR user_id IS NULL`)로 직접 제한하므로 DEFINER로도 안전 |
| E6 | `delete_my_account` = **SECURITY DEFINER** | `neon_auth."user"`는 `neondb_owner`만 지울 수 있음 |
| E7 | 세 함수 모두 `SET search_path = ''` + 모든 객체를 스키마까지 적음. 0001의 트리거 함수도 0002에서 같은 방식으로 다시 정의 | PGlite 검증 중 발견: `search_path=''`인 RPC 안에서 트리거의 `nextval('workout_server_seq')`가 실패함 |
| E8 | 앱 sync 페이로드는 §3.1~§3.3 JSON **그대로**(push 결과 `applied/ignored/rejected`, pull `changes/next_cursor/has_more`). 바뀌는 것은 URL·감싸는 키(`rows`, `since`, `lim`)·에러 형식뿐 | APP-DATA sync 엔진 변경 최소화 |
| E9 | 계정 삭제 = RPC 한 번으로 앱 데이터 + `neon_auth."user"` 원자적 삭제. §3.4의 Neon API 경로·`NEON_API_KEY` 등은 **폐기** | 서버 비밀값 불필요 |
| E10 | 개인정보처리방침 = 저장소 파일 `docs/workout/privacy-policy.md`, 호스팅은 나중(§9.5) | 서버 없음 |
| E11 | `apps/backend`는 **그대로 두되 사용 안 함**(삭제는 앱 주인이 나중에 결정). 어떤 에이전트도 수정하지 않음 | |
| E12 | **CLAUDE.md 규칙(리드가 추가)**: "새 테이블은 반드시 마이그레이션 안에서 `ENABLE ROW LEVEL SECURITY` + 정책 + 명시적 GRANT. 새 함수는 `SET search_path = ''` + `REVOKE ALL ... FROM PUBLIC` + 필요한 역할에만 GRANT. `auth.user_id()`를 부르는 함수는 SECURITY DEFINER + 모든 문장을 `v_uid`로 제한. 적용한 마이그레이션은 고치지 않고 다음 번호로. 마이그레이션 후 스키마 캐시 새로고침" (CLAUDE.md "DB 규칙"에 반영됨) | 기본 권한에 기대지 않음 |

push 행 거부 메시지는 아래 SQL의 `check_row` 문구가 정본이다(§3.2 표의 sets 문구 불일치 해소: **`무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요`**). NUL(`\u0000`)은 Postgres jsonb가 받지 않아 **요청 전체가 400**이 되므로, APP-DATA는 이름·메모를 폰 DB에 저장할 때 U+0000을 제거한다.

### 9.2 `db/migrations/0002_data_api.sql` (이 내용 그대로, PGlite로 검증함)

전제: Data API가 켜진 DB(역할 `authenticated`/`anonymous`, `auth.user_id()` 존재)에서 0001 다음에 적용.

> **주의:** 아래 SQL의 `workout_sync_pull`은 `SECURITY INVOKER`로 만들어지지만, 이어서 적용되는 **`db/migrations/0003_pull_security_definer.sql`**이 SECURITY DEFINER로 바꾼다(E5). 0002 파일은 이미 적용됐으므로 고치지 않는다. 0003 전문:
>
> ```sql
> ALTER FUNCTION public.workout_sync_pull(bigint, int) SECURITY DEFINER;
> REVOKE ALL ON FUNCTION public.workout_sync_pull(bigint, int) FROM PUBLIC, anonymous;
> GRANT EXECUTE ON FUNCTION public.workout_sync_pull(bigint, int) TO authenticated;
> ```

```sql
-- 0002_data_api: 앱이 Neon Data API(PostgREST 호환)로 직접 접근하기 위한 권한·RLS·RPC
-- 전제: Neon 콘솔에서 Data API(Use Neon Auth)를 먼저 켠다 → 역할 authenticated/anonymous/authenticator,
--       pg_session_jwt 확장(auth.user_id())이 생긴다. 이 파일은 0001_workout.sql 위에 적용한다.
-- 원칙: 테이블은 SELECT만 노출(RLS로 내 행 + 기본 종목). 쓰기는 RPC(workout_sync_push, delete_my_account)로만.

-- 0. 콘솔 "Grant public schema access" 기본 권한이 있었더라도 모두 걷어낸다
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM authenticated, anonymous;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM authenticated, anonymous;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, authenticated, anonymous;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM authenticated, anonymous;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM authenticated, anonymous;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO authenticated;

-- 마이그레이션 기록 테이블은 API로 절대 안 보이게
ALTER TABLE IF EXISTS public.schema_migrations ENABLE ROW LEVEL SECURITY;

-- 0-1. 0001의 트리거 함수: search_path 고정 + 시퀀스 이름을 스키마까지 적는다
--      (search_path = '' 인 RPC 안에서 트리거가 돌 때 'workout_server_seq'를 못 찾는 문제 방지)
CREATE OR REPLACE FUNCTION public.workout_bump_server_seq() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.server_seq := nextval('public.workout_server_seq');
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.workout_bump_server_seq() FROM PUBLIC;

-- 1. user_id 기본값 = 토큰의 sub (RPC는 항상 명시적으로 넣지만, 안전망)
ALTER TABLE public.workout_exercises         ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_workouts          ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_workout_exercises ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_sets              ALTER COLUMN user_id SET DEFAULT auth.user_id();

-- 2. RLS + 읽기 정책 (쓰기 정책·쓰기 GRANT 없음 → 직접 INSERT/UPDATE/DELETE 불가)
ALTER TABLE public.workout_exercises         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_workouts          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_workout_exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_sets              ENABLE ROW LEVEL SECURITY;

CREATE POLICY workout_exercises_read ON public.workout_exercises
  FOR SELECT TO authenticated
  USING (user_id IS NULL OR user_id = (SELECT auth.user_id()));
CREATE POLICY workout_workouts_read ON public.workout_workouts
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));
CREATE POLICY workout_workout_exercises_read ON public.workout_workout_exercises
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));
CREATE POLICY workout_sets_read ON public.workout_sets
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));

GRANT SELECT ON public.workout_exercises, public.workout_workouts,
                public.workout_workout_exercises, public.workout_sets TO authenticated;

-- 3. 내부 함수 전용 스키마 (Data API에 노출하지 않음: 노출 스키마는 public만)
CREATE SCHEMA IF NOT EXISTS workout_private;
REVOKE ALL ON SCHEMA workout_private FROM PUBLIC;

CREATE FUNCTION workout_private.is_uuid(v jsonb) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT COALESCE(jsonb_typeof(v) = 'string'
    AND (v #>> '{}') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', false)
$$;

-- ISO-8601(오프셋 필수) → 밀리초로 자른 timestamptz. 틀리면 NULL
CREATE FUNCTION workout_private.parse_ts(v jsonb) RETURNS timestamptz
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
  IF v IS NULL OR jsonb_typeof(v) <> 'string'
     OR (v #>> '{}') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$' THEN
    RETURN NULL;
  END IF;
  RETURN date_trunc('milliseconds', (v #>> '{}')::timestamptz);
EXCEPTION WHEN others THEN
  RETURN NULL;
END;
$$;

-- 0 이상 정수인지(JSON number)
CREATE FUNCTION workout_private.is_int_in(v jsonb, lo int, hi int) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT COALESCE(jsonb_typeof(v) = 'number'
    AND (v #>> '{}')::numeric = trunc((v #>> '{}')::numeric)
    AND (v #>> '{}')::numeric BETWEEN lo AND hi, false)
$$;

-- 행 하나 검사. 통과하면 NULL, 아니면 {"code","message"} (ARCHITECTURE §3.2 + §9.2 규칙)
CREATE FUNCTION workout_private.check_row(tbl text, r jsonb, now_ts timestamptz) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
DECLARE
  m_generic  constant text := '저장할 수 없는 값이 있어요';
  m_exercise constant text := '운동 이름·부위·기록 방식을 확인해 주세요';
  m_workout  constant text := '날짜나 메모를 확인해 주세요';
  m_future   constant text := '미래 날짜는 기록할 수 없어요';
  m_position constant text := '순서 값이 올바르지 않아요';
  m_set      constant text := '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요';
  v_name text;
  v_date date;
  v_w numeric;
BEGIN
  IF jsonb_typeof(r) IS DISTINCT FROM 'object' OR NOT workout_private.is_uuid(r -> 'id') THEN
    RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
  END IF;
  IF workout_private.parse_ts(r -> 'created_at') IS NULL
     OR workout_private.parse_ts(r -> 'updated_at') IS NULL
     OR workout_private.parse_ts(r -> 'updated_at') > now_ts + interval '10 minutes'
     OR (COALESCE(jsonb_typeof(r -> 'deleted_at'), 'null') <> 'null'
         AND workout_private.parse_ts(r -> 'deleted_at') IS NULL) THEN
    RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
  END IF;

  IF tbl = 'exercises' THEN
    IF jsonb_typeof(r -> 'name') IS DISTINCT FROM 'string' THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_exercise);
    END IF;
    v_name := regexp_replace(r ->> 'name', '^\s+|\s+$', '', 'g');
    IF char_length(v_name) NOT BETWEEN 1 AND 30
       OR COALESCE(r ->> 'body_part', '') NOT IN ('chest','back','legs','shoulders','arms','abs','other')
       OR COALESCE(r ->> 'record_type', '') NOT IN ('weight_reps','reps_only')
       OR COALESCE(jsonb_typeof(r -> 'is_hidden'), 'null') NOT IN ('boolean', 'null') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_exercise);
    END IF;

  ELSIF tbl = 'workouts' THEN
    IF jsonb_typeof(r -> 'workout_date') IS DISTINCT FROM 'string'
       OR (r ->> 'workout_date') !~ '^\d{4}-\d{2}-\d{2}$' THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END IF;
    BEGIN
      v_date := (r ->> 'workout_date')::date;
    EXCEPTION WHEN others THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END;
    IF to_char(v_date, 'YYYY-MM-DD') <> (r ->> 'workout_date')
       OR COALESCE(jsonb_typeof(r -> 'memo'), 'null') NOT IN ('string', 'null')
       OR char_length(COALESCE(r ->> 'memo', '')) > 1000 THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END IF;
    IF v_date > (now_ts AT TIME ZONE 'UTC')::date + 1 THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_future);
    END IF;

  ELSIF tbl = 'workout_exercises' THEN
    IF NOT workout_private.is_uuid(r -> 'workout_id') OR NOT workout_private.is_uuid(r -> 'exercise_id') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
    END IF;
    IF NOT workout_private.is_int_in(r -> 'position', 0, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_position);
    END IF;

  ELSIF tbl = 'sets' THEN
    IF NOT workout_private.is_uuid(r -> 'workout_exercise_id') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
    END IF;
    IF NOT workout_private.is_int_in(r -> 'position', 0, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_position);
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'weight_kg'), 'null') <> 'null' THEN
      IF jsonb_typeof(r -> 'weight_kg') <> 'number' THEN
        RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
      END IF;
      v_w := (r ->> 'weight_kg')::numeric;
      IF v_w < 0 OR v_w > 999.75 OR mod(v_w * 4, 1) <> 0 THEN
        RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
      END IF;
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'reps'), 'null') <> 'null'
       AND NOT workout_private.is_int_in(r -> 'reps', 1, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'is_completed'), 'null') NOT IN ('boolean', 'null')
       OR (COALESCE((r ->> 'is_completed')::boolean, false)
           AND COALESCE(jsonb_typeof(r -> 'reps'), 'null') = 'null') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
    END IF;
  END IF;
  RETURN NULL;
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA workout_private FROM PUBLIC;

-- 4. RPC: push (SECURITY DEFINER — 남의 행 id를 'forbidden'으로 판정하려면 RLS 밖에서 봐야 하고,
--    테이블 쓰기 권한을 authenticated에 주지 않기 위해. 모든 문장이 v_uid로 직접 제한한다.)
CREATE FUNCTION public.workout_sync_push(rows jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
  v_now timestamptz := now();
  v_t text;
  v_total int := 0;
  v_applied jsonb;
  v_ignored jsonb;
  v_rejected jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  IF rows IS NULL OR jsonb_typeof(rows) <> 'object' THEN
    RAISE EXCEPTION '요청 형식이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_body';
  END IF;
  FOREACH v_t IN ARRAY ARRAY['exercises', 'workouts', 'workout_exercises', 'sets'] LOOP
    IF rows ? v_t THEN
      IF jsonb_typeof(rows -> v_t) <> 'array' THEN
        RAISE EXCEPTION '요청 형식이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_body';
      END IF;
      v_total := v_total + jsonb_array_length(rows -> v_t);
    END IF;
  END LOOP;
  IF v_total > 500 THEN
    RAISE EXCEPTION '한 번에 보낼 수 있는 양(500행)을 넘었어요' USING ERRCODE = '22023', DETAIL = 'too_many_rows';
  END IF;

  -- 같은 사용자의 push·계정 삭제를 직렬화 (커밋 순서 = server_seq 순서)
  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid, 0));

  DROP TABLE IF EXISTS pg_temp.workout_push;
  CREATE TEMP TABLE workout_push ON COMMIT DROP AS
  SELECT t.tbl, t.tord, e.ord, e.r,
         CASE WHEN jsonb_typeof(e.r -> 'id') = 'string' THEN e.r ->> 'id' END AS raw_id,
         workout_private.check_row(t.tbl, e.r, v_now) AS err,
         NULL::uuid AS id, NULL::timestamptz AS updated_at, NULL::text AS status
  FROM unnest(ARRAY['exercises', 'workouts', 'workout_exercises', 'sets']) WITH ORDINALITY AS t(tbl, tord)
  CROSS JOIN LATERAL jsonb_array_elements(COALESCE(rows -> t.tbl, '[]'::jsonb)) WITH ORDINALITY AS e(r, ord);

  UPDATE pg_temp.workout_push SET status = 'rejected' WHERE err IS NOT NULL;
  UPDATE pg_temp.workout_push
     SET status = 'candidate', id = lower(raw_id)::uuid, updated_at = workout_private.parse_ts(r -> 'updated_at')
   WHERE err IS NULL;

  -- 같은 배치 안 같은 id: updated_at이 가장 늦은 것(동률이면 먼저 나온 것)만, 나머지는 ignored
  UPDATE pg_temp.workout_push p SET status = 'ignored'
    FROM (SELECT tbl, ord, row_number() OVER (PARTITION BY tbl, id ORDER BY updated_at DESC, ord) AS rn
            FROM pg_temp.workout_push WHERE status = 'candidate') d
   WHERE p.tbl = d.tbl AND p.ord = d.ord AND d.rn > 1;

  -- 이미 있는 id인데 소유자가 다름(기본 종목 포함) → forbidden
  UPDATE pg_temp.workout_push p
     SET status = 'rejected', err = jsonb_build_object('code', 'forbidden', 'message', '수정할 수 없는 기록이에요')
   WHERE p.status = 'candidate' AND (
        (p.tbl = 'exercises' AND EXISTS (SELECT 1 FROM public.workout_exercises x
                                          WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'workouts' AND EXISTS (SELECT 1 FROM public.workout_workouts x
                                         WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'workout_exercises' AND EXISTS (SELECT 1 FROM public.workout_workout_exercises x
                                                  WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'sets' AND EXISTS (SELECT 1 FROM public.workout_sets x
                                     WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid)));

  -- workouts: 같은 날짜에 다른 id가 서버에 있거나, 배치 안에서 앞서 나온 다른 id가 있으면 workout_date_conflict
  UPDATE pg_temp.workout_push p
     SET status = 'rejected',
         err = jsonb_build_object('code', 'workout_date_conflict', 'message', '같은 날짜의 기록이 이미 있어요')
   WHERE p.tbl = 'workouts' AND p.status = 'candidate' AND (
        EXISTS (SELECT 1 FROM public.workout_workouts w
                 WHERE w.user_id = v_uid AND w.workout_date = (p.r ->> 'workout_date')::date AND w.id <> p.id)
     OR EXISTS (SELECT 1 FROM pg_temp.workout_push q
                 WHERE q.tbl = 'workouts' AND q.status = 'candidate' AND q.ord < p.ord AND q.id <> p.id
                   AND (q.r ->> 'workout_date') = (p.r ->> 'workout_date')
                   AND NOT EXISTS (SELECT 1 FROM public.workout_workouts w2
                                    WHERE w2.user_id = v_uid AND w2.workout_date = (q.r ->> 'workout_date')::date
                                      AND w2.id <> q.id)));

  -- upsert (LWW: 서버 행보다 updated_at이 늦을 때만). created_at은 갱신하지 않음.
  WITH up AS (
    INSERT INTO public.workout_exercises AS t
           (id, user_id, name, body_part, record_type, is_hidden, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, regexp_replace(p.r ->> 'name', '^\s+|\s+$', '', 'g'), p.r ->> 'body_part', p.r ->> 'record_type',
           COALESCE((p.r ->> 'is_hidden')::boolean, false),
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'exercises' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      name = EXCLUDED.name, body_part = EXCLUDED.body_part, record_type = EXCLUDED.record_type,
      is_hidden = EXCLUDED.is_hidden, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'exercises' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_workouts AS t
           (id, user_id, workout_date, memo, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, (p.r ->> 'workout_date')::date, p.r ->> 'memo',
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p
     WHERE p.tbl = 'workouts' AND p.status = 'candidate'
       AND NOT EXISTS (SELECT 1 FROM public.workout_workouts w
                        WHERE w.user_id = v_uid AND w.workout_date = (p.r ->> 'workout_date')::date AND w.id <> p.id)
    ON CONFLICT (id) DO UPDATE SET
      workout_date = EXCLUDED.workout_date, memo = EXCLUDED.memo,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'workouts' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_workout_exercises AS t
           (id, user_id, workout_id, exercise_id, position, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, lower(p.r ->> 'workout_id')::uuid, lower(p.r ->> 'exercise_id')::uuid,
           (p.r ->> 'position')::numeric::int,
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'workout_exercises' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      workout_id = EXCLUDED.workout_id, exercise_id = EXCLUDED.exercise_id, position = EXCLUDED.position,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'workout_exercises' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_sets AS t
           (id, user_id, workout_exercise_id, position, weight_kg, reps, is_completed, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, lower(p.r ->> 'workout_exercise_id')::uuid, (p.r ->> 'position')::numeric::int,
           (p.r ->> 'weight_kg')::numeric, (p.r ->> 'reps')::numeric::int,
           COALESCE((p.r ->> 'is_completed')::boolean, false),
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'sets' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      workout_exercise_id = EXCLUDED.workout_exercise_id, position = EXCLUDED.position,
      weight_kg = EXCLUDED.weight_kg, reps = EXCLUDED.reps, is_completed = EXCLUDED.is_completed,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'sets' AND p.status = 'candidate' AND p.id = up.id;

  SELECT COALESCE(jsonb_agg(raw_id ORDER BY tord, ord) FILTER (WHERE status = 'applied'), '[]'::jsonb),
         COALESCE(jsonb_agg(raw_id ORDER BY tord, ord) FILTER (WHERE status IN ('ignored', 'candidate')), '[]'::jsonb),
         COALESCE(jsonb_agg(jsonb_build_object('table', tbl, 'id', raw_id, 'code', err ->> 'code', 'message', err ->> 'message')
                            ORDER BY tord, ord) FILTER (WHERE status = 'rejected'), '[]'::jsonb)
    INTO v_applied, v_ignored, v_rejected
    FROM pg_temp.workout_push;

  DROP TABLE IF EXISTS pg_temp.workout_push;
  RETURN jsonb_build_object('applied', v_applied, 'ignored', v_ignored, 'rejected', v_rejected);
END;
$$;

-- 5. RPC: pull (SECURITY INVOKER — 읽기만 하므로 RLS를 그대로 받는다. 한 문장 = 한 스냅샷)
CREATE FUNCTION public.workout_sync_pull(since bigint DEFAULT 0, lim int DEFAULT 500) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  IF since IS NULL OR since < 0 OR lim IS NULL OR lim < 1 OR lim > 500 THEN
    RAISE EXCEPTION '요청 값이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_query';
  END IF;

  WITH c AS (
    (SELECT 'exercises' AS tbl, x.server_seq AS seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'name', x.name, 'body_part', x.body_part,
              'record_type', x.record_type, 'is_hidden', x.is_hidden,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq) AS row
       FROM public.workout_exercises x
      WHERE (x.user_id = v_uid OR x.user_id IS NULL) AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'workouts', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_date', x.workout_date::text, 'memo', x.memo,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_workouts x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'workout_exercises', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_id', x.workout_id,
              'exercise_id', x.exercise_id, 'position', x.position,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_workout_exercises x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'sets', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_exercise_id', x.workout_exercise_id,
              'position', x.position, 'weight_kg', x.weight_kg::float8, 'reps', x.reps, 'is_completed', x.is_completed,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_sets x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
  ),
  page AS (SELECT tbl, seq, row, row_number() OVER (ORDER BY seq) AS rn FROM c),
  kept AS (SELECT tbl, seq, row FROM page WHERE rn <= lim)
  SELECT jsonb_build_object(
           'changes', jsonb_build_object(
             'exercises',         COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'exercises'), '[]'::jsonb),
             'workouts',          COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'workouts'), '[]'::jsonb),
             'workout_exercises', COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'workout_exercises'), '[]'::jsonb),
             'sets',              COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'sets'), '[]'::jsonb)),
           'next_cursor', COALESCE((SELECT max(seq) FROM kept), since),
           'has_more', (SELECT count(*) FROM page) > lim)
    INTO v_result;
  RETURN v_result;
END;
$$;

-- 6. RPC: 계정 삭제 (SECURITY DEFINER — neon_auth 스키마는 neondb_owner만 지울 수 있다)
--    새 앱이 생기면 그 앱의 마이그레이션에서 CREATE OR REPLACE로 그 앱 테이블 DELETE를 추가한다.
CREATE FUNCTION public.delete_my_account() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid, 0));
  DELETE FROM public.workout_sets              WHERE user_id = v_uid;
  DELETE FROM public.workout_workout_exercises WHERE user_id = v_uid;
  DELETE FROM public.workout_workouts          WHERE user_id = v_uid;
  DELETE FROM public.workout_exercises         WHERE user_id = v_uid;
  DELETE FROM neon_auth."user" WHERE id = v_uid::uuid;  -- session·account는 CASCADE
  RETURN jsonb_build_object('deleted', true);
END;
$$;

REVOKE ALL ON FUNCTION public.workout_sync_push(jsonb)     FROM PUBLIC, anonymous;
REVOKE ALL ON FUNCTION public.workout_sync_pull(bigint, int) FROM PUBLIC, anonymous;
REVOKE ALL ON FUNCTION public.delete_my_account()          FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION public.workout_sync_push(jsonb)     TO authenticated;
GRANT EXECUTE ON FUNCTION public.workout_sync_pull(bigint, int) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_my_account()          TO authenticated;
```

### 9.3 DB 코드 위치: 루트 `db/`

```
db/
├─ package.json          name "app-factory-db", private, "type": "module"
│                        scripts: "migrate": "node --env-file-if-exists=.env scripts/migrate.mjs",
│                                 "test": "vitest run", "check": "npm test"
│                        dependencies: "@neondatabase/serverless": "^1.2.0"
│                        devDependencies: "vitest": "^5.0.5", "@electric-sql/pglite": "0.5.10"
├─ package-lock.json
├─ .env.example          DATABASE_URL= (설명: Neon 콘솔 > Connect > neondb_owner 연결 문자열, 비밀값)
├─ .env                  (git 제외 — 루트 .gitignore의 `.env` 규칙이 이미 적용됨)
├─ migrations/0001_workout.sql   apps/backend/migrations/0001_workout.sql을 **바이트 그대로** 복사
├─ migrations/0002_data_api.sql  §9.2
├─ migrations/0003_pull_security_definer.sql  pull을 SECURITY DEFINER로(E5)
├─ scripts/migrate.mjs   apps/backend/scripts/migrate.mjs를 옮겨 옴. 변경: 안내 문구의 경로를 db/.env로,
│                        모든 파일 적용 후 `NOTIFY pgrst, 'reload schema'`(실패 무시) 실행,
│                        마지막에 "Neon 콘솔 Data API에서 'Refresh schema cache'를 누르세요" 출력
├─ test/helpers.ts       apps/backend/test/helpers.ts의 PGlite 부분 재사용(§9.7 스텁 추가), HTTP/jose 부분은 버림
├─ test/*.test.ts        §9.7
└─ README.md             3줄: 설치·적용·테스트 명령
```

- 적용: `melos run db:install`(처음 한 번) → `melos run db:migrate`. 전제: **Data API를 먼저 켠다**(0002가 `authenticated` 역할과 `auth.user_id()`를 참조). 적용 기록은 `public.schema_migrations`(0002가 RLS ON + 권한 회수).
- melos 스크립트(루트 `pubspec.yaml`, APP-DATA가 추가): `db:install` = `npm --prefix db install`, `db:migrate` = `npm --prefix db run migrate`, `db:test` = `npm --prefix db run check`. §2.1의 `backend:migrate`는 추가하지 않는다(이미 있으면 삭제). 기존 `backend:*` 스크립트는 그대로 둔다.
- `DATABASE_URL`: 새 프로젝트라 기존 값은 쓸모없다. **앱 주인이 새 연결 문자열을 `db/.env`에 직접 붙여 넣는다**(§9.9). 에이전트는 값을 절대 출력하지 않는다. 확인은 `grep -c '^DATABASE_URL=postgres' db/.env`(숫자만 출력)로 한다. `apps/backend/.env`는 건드리지 않는다.
- BACKEND 작업 중 재사용: `0001_workout.sql`(그대로), `scripts/migrate.mjs`(이동), `test/helpers.ts`의 PGlite·neon_auth 스텁(이동), `test/sync-push|sync-pull|me-delete|migration.test.ts`의 **시나리오와 기대값**(RPC 호출로 이식), `src/routes/workout/validate.ts`의 규칙(→ `check_row`로 이식 완료), `sync-pull.ts`의 UNION ALL 한 문장·시각 포맷(→ `workout_sync_pull`로 이식 완료), `src/privacy/workout.ts`의 문구(→ `docs/workout/privacy-policy.md`). 나머지(`src/**` Hono 라우트, jose 미들웨어, wrangler)는 사용 안 함.

### 9.4 APP-DATA HTTP 계약 (Data API RPC)

공통 요청 헤더: `Authorization: Bearer <Neon Auth JWT>`, `Content-Type: application/json`, `Accept: application/json`. 메서드는 모두 **POST**. URL = `DATA_API_URL` + `/rpc/<함수>`.

| 동작 | URL | 본문 | 200 응답 본문 |
|------|-----|------|---------------|
| push | `<DATA_API_URL>/rpc/workout_sync_push` | `{"rows": <§3.2 요청 객체: exercises/workouts/workout_exercises/sets>}` | §3.2 응답 그대로 `{"applied":[...],"ignored":[...],"rejected":[{"table","id","code","message"}]}` |
| pull | `<DATA_API_URL>/rpc/workout_sync_pull` | `{"since": <int ≥ 0>, "lim": <1~500>}` | §3.3 응답 그대로 `{"changes":{...4개 키...},"next_cursor":<int>,"has_more":<bool>}` |
| 계정 삭제 | `<DATA_API_URL>/rpc/delete_my_account` | `{}` | `{"deleted": true}` |

에러 본문(PostgREST 형식): `{"code": string|null, "message": string, "details": string|null, "hint": string|null}`. **영어 `message`는 화면에 절대 보여 주지 않는다.** `AppException` 매핑(`DataApiClient` 안에서):

| 조건 | 처리 |
|------|------|
| 연결 실패·타임아웃(15초) | `NetworkException` |
| 토큰 없음(`accessToken()`이 null) | HTTP 호출 없이 `UnauthorizedException` |
| **인증 문제**: 401 / 400이면서 `code == null`(게이트웨이 인증 오류는 전부 이 형태, §9.0) / 400이면서 `code`가 `PGRST3`으로 시작 / 400이면서 `code`가 `PGRST`로 시작하고 `message`에 `JWT`·`authorization`·`bearer`·`token`(대소문자 무시) / 상태와 무관하게 `code == '42501'`이면서 `message == '로그인이 필요해요'`(실제는 403). DB 에러(SQLSTATE 코드, 예: 22P02)는 문구에 token이 있어도 인증 문제가 아니다 | **재시도 정책**: ① **같은 토큰으로 한 번 더**(막 발급된 JWT가 가끔 첫 호출에서 거부됨, §9.0) ② 또 인증 문제면 `accessToken(forceRefresh: true)`로 새 토큰을 받아 한 번 더(새 토큰이 null이면 바로 `UnauthorizedException`) ③ 그래도 실패하면 `UnauthorizedException`. RPC는 모두 멱등이라 재전송해도 안전 |
| 400 + `code == '22023'`(우리 함수의 RAISE, `details`=`invalid_body`/`too_many_rows`/`invalid_query`) | `ValidationException(message)` (한국어 문구) |
| 그 외 4xx(400·403·404·406 등, 예: `22P05` NUL, `42501` 권한 설정 문제, `PGRST202` 함수 없음=스키마 캐시 미갱신) | 400은 `ValidationException('요청을 처리할 수 없어요')`, 403·404 등은 `ServerException(statusCode: s)` |
| 5xx | `ServerException(statusCode: s)` |

Dart 변경:

```dart
// packages/core/lib/src/env.dart — 최종 형태
class Env {
  const Env({required this.environment, required this.neonAuthUrl, this.dataApiUrl = '',
             this.apiBaseUrl = '', this.privacyPolicyUrl = ''});
  // fromEnvironment(): dataApiUrl: const String.fromEnvironment('DATA_API_URL') 추가
  final String dataApiUrl;     // 예: https://<ep>.apirest.c-3.ap-southeast-1.aws.neon.tech/neondb/rest/v1
  final String apiBaseUrl;     // 사용 안 함(공용 백엔드 보류). 선택값으로 남김
  /// missingKeys: ['DATA_API_URL' (비었을 때), 'NEON_AUTH_URL' (비었을 때)] — API_BASE_URL은 빠짐
}

// packages/data/lib/src/api/data_api_client.dart (새 파일, 앱 공용 PostgREST RPC 클라이언트)
class DataApiClient {
  DataApiClient({required String baseUrl, required http.Client httpClient,
                 required AccessTokenProvider accessToken,
                 required Future<String?> Function() refreshAccessToken,
                 Duration timeout = const Duration(seconds: 15)});
  /// POST <baseUrl>/rpc/<function>, 본문 = params(JSON). 2xx면 디코드한 JSON 반환. 위 표대로 예외.
  Future<Object?> rpc(String function, {Map<String, Object?> params = const {}});
}

// packages/data/lib/src/account/account_repository.dart — 구현 교체
class DataApiAccountRepository implements AccountRepository { DataApiAccountRepository(DataApiClient client); } // rpc('delete_my_account')
// (ApiAccountRepository는 삭제)

// packages/data/lib/src/providers.dart
final dataApiClientProvider = Provider<DataApiClient>((ref) => DataApiClient(
  baseUrl: ref.watch(envProvider).dataApiUrl, httpClient: ref.watch(httpClientProvider),
  accessToken: () => ref.read(authRepositoryProvider).accessToken(),
  refreshAccessToken: () => ref.read(authRepositoryProvider).accessToken(forceRefresh: true)));
final accountRepositoryProvider = Provider<AccountRepository>((ref) => DataApiAccountRepository(ref.watch(dataApiClientProvider)));
// apiClientProvider·ApiClient·healthProvider: 코드는 남기되(공용 백엔드 보류) workout 앱에서 쓰지 않는다. 새 사용처 금지.

// apps/workout/lib/data/sync/sync_api.dart — WorkoutSyncApi 인터페이스 유지, 구현만 교체
class DataApiWorkoutSyncApi implements WorkoutSyncApi {
  DataApiWorkoutSyncApi(DataApiClient client);
  // push: client.rpc('workout_sync_push', params: {'rows': payload.toJson()}) → PushResult.fromJson
  // pull: client.rpc('workout_sync_pull', params: {'since': since, 'lim': limit}) → PullResult.fromJson
}
```

`NeonAuthRepository` 보정(NEON-CHECK): `sessionCookieName = '__Secure-neon-auth.session_token'`(값은 `set-cookie`에 온 URL 인코딩 상태 그대로 저장·전송), 모든 POST(`sign-up/email`, `sign-in/email`, `sign-out`)에 `Origin: Uri.parse(authUrl).origin` 헤더. `sign-out`은 `Content-Type: application/json` + 본문 `{}`(없으면 415). GET(`get-session`, `token`)은 Origin 불필요(넣어도 무방). §0·D8의 "Origin을 보내지 않음"은 폐기.

앱 `.env` 키(최종): `APP_ENV`, `NEON_AUTH_URL`, **`DATA_API_URL`**, `PRIVACY_POLICY_URL`(호스팅 전까지 비워 둠 → 설정 화면에서 링크 숨김), `API_BASE_URL`(사용 안 함, 비워도 됨). `.env.example`에 같은 순서로 설명과 함께.

### 9.5 개인정보처리방침 (서버 없음)

- 파일: **`docs/workout/privacy-policy.md`** (한국어 Markdown, DB 에이전트가 `apps/backend/src/privacy/workout.ts` 문구를 옮겨 작성).
  - 시행일 2026-11-02, 문의처 **hwanga555@gmail.com**, 저장 국가 **싱가포르(AWS ap-southeast-1)**.
  - 처리 위탁·국외 이전: **Neon Inc.(데이터베이스·로그인)만**. Cloudflare 항목은 삭제(서버 없음).
  - 나머지 항목은 §3.5 목록 그대로.
- 앱은 `.env`의 `PRIVACY_POLICY_URL`을 연다(§5.2 설정 화면, 변경 없음).
- 호스팅(나중에, 서버 없이 둘 중 하나):
  1. **Notion 공개 페이지**: 새 페이지에 Markdown 붙여 넣기 → Share → Publish to web → 공개 URL을 `PRIVACY_POLICY_URL`에.
  2. **GitHub Pages**: 저장소 Settings → Pages → 브랜치의 `/docs` 폴더 공개 → `https://<계정>.github.io/<저장소>/workout/privacy-policy` (비공개 저장소는 유료 플랜 필요, 공개 저장소면 무료).

### 9.6 파일 소유권 (재개되는 두 에이전트)

**DB 에이전트(이전 BACKEND)** — 오직 아래만:

| 파일 | 작업 |
|------|------|
| `db/**` 전부 | §9.3 생성 |
| `docs/workout/privacy-policy.md` | §9.5 생성 (`docs/**` 수정 금지 규칙의 유일한 예외) |
| `apps/backend/**` | **수정 금지**(사용 안 함, 그대로 둠) |

**APP-DATA** — §6.2 소유 범위 유지 + 아래 변경:

| 파일 | 작업 |
|------|------|
| `pubspec.yaml`(루트) | melos `db:install`, `db:migrate`, `db:test` 추가, `backend:migrate` 있으면 제거 |
| `packages/core/lib/src/env.dart`, `packages/core/test/**` | `DATA_API_URL`, missingKeys 변경 |
| `packages/data/lib/src/api/data_api_client.dart`(새), `account/account_repository.dart`, `providers.dart`, `auth/neon_auth_repository.dart`, `app_data.dart`, `packages/data/test/**` | §9.4 |
| `apps/workout/lib/data/sync/sync_api.dart`, `apps/workout/lib/bootstrap.dart`, `apps/workout/test/data/**` | DataApiWorkoutSyncApi로 교체 |
| `apps/workout/.env.example` | `DATA_API_URL` 설명 추가(`.env`에는 앱 주인이 이미 값을 넣음 — **값을 출력하지 말 것**) |

**APP-SCREENS**: **영향 없음.** domain 계약(§4.4)·`authControllerProvider`·`Env.privacyPolicyUrl`이 그대로다. `Env` 생성자에서 `apiBaseUrl`이 선택값이 되었을 뿐이라 기존 테스트 코드도 그대로 컴파일된다.

### 9.7 테스트 (갱신)

**DB 에이전트** (`db/test`, vitest + PGlite). `helpers.ts`는 마이그레이션(0001·0002·0003…, `migrations/*.sql` 전부 이름순) 적용 전에 아래를 실행한다:
- 역할: `CREATE ROLE authenticated NOLOGIN; CREATE ROLE anonymous NOLOGIN;`
- `auth.user_id()` 스텁(GUC로 sub 주입). **실제 Neon과 같게 `auth` 스키마 USAGE는 주지 않는다**(처음 계획의 `GRANT USAGE ON SCHEMA auth ...`는 삭제). 그래서 SECURITY INVOKER 함수 안의 `auth.user_id()`는 테스트에서도 "permission denied for schema auth"가 나서 E5 같은 실수가 잡힌다:
  ```sql
  CREATE SCHEMA auth;
  CREATE FUNCTION auth.user_id() RETURNS text LANGUAGE sql STABLE AS
    $$ SELECT NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub' $$;
  GRANT EXECUTE ON FUNCTION auth.user_id() TO authenticated, anonymous;
  ```
- `neon_auth` 스텁: 기존 `NEON_AUTH_STUB_SQL`(uuid + CASCADE) 그대로.
- `schema_migrations`: migrate.mjs와 같은 CREATE 문.
- 별도 케이스로 "콘솔 체크박스가 켜진 상태"도 시뮬레이션: 0001 적용 후 §9.0의 콘솔 GRANT 4문장을 실행한 다음 0002 적용.
- 사용자 A로 호출: `SET ROLE authenticated; SELECT set_config('request.jwt.claims', '{"sub":"<A>","role":"authenticated"}', false);` → `SELECT public.workout_sync_push($1::jsonb)` 등 → `RESET ROLE`.

검사 항목:
- 마이그레이션: 빈 DB에 0001 → 0002 → 0003이 적용됨, 기본 종목 54개, 체크박스 시뮬레이션 상태에서도 아래 권한 테스트가 전부 통과.
- 0003 회귀(`migration.test.ts`): 스텁에 `auth` USAGE 없음 확인 / 0002까지만 적용하면 INVOKER pull이 `permission denied for schema auth`(42501) / 0003 적용 후 pull은 DEFINER이고 내 행 + 기본 종목만 돌려준다.
- push: §7.1 push 항목 전부를 RPC로 이식.
  - applied / ignored(오래됨·같음) / 덮어쓰기
  - 같은 배치 같은 id → 최신만, 나머지 ignored
  - 기본 종목 id·남의 행 id → forbidden
  - 값 위반 각각(무게 1000·42.3, reps 0, 완료+reps null, 이름 31자, memo 1001자, 미래 날짜, 잘못된 UUID) → rejected, 나머지 정상
  - 같은 날짜 다른 id(서버에 있음 / 배치 안 중복) → workout_date_conflict
  - 501행 → SQLSTATE 22023 + detail `too_many_rows`; 배열 아님 → 22023 `invalid_body`; JWT 없음 → 42501
  - **트리거가 RPC 안에서 server_seq를 올림**(E7 회귀 방지)
- pull: §7.1 pull 항목 전부.
  - since=0이면 기본 종목 + 내 행만
  - 페이지 넘김으로 빠짐·중복 없음
  - 삭제 표시 포함
  - 형식: 시각 `YYYY-MM-DDTHH:mm:ss.sssZ`, `weight_kg` number, `workout_date` 'YYYY-MM-DD', `server_seq`·`next_cursor` number
  - lim 0·501, since -1 → 22023 `invalid_query`
- delete_my_account: 내 4개 테이블 0행, `neon_auth."user"`·session·account 삭제, 다른 사용자·기본 종목 유지, 두 번 호출해도 `{"deleted":true}`.
- **권한/보안**:
  - `authenticated` A가 직접 `SELECT` 할 때 B의 행이 안 보이고 기본 종목은 보임
  - 직접 `INSERT`/`UPDATE`/`DELETE` → 42501
  - `schema_migrations` SELECT → 42501
  - `workout_private.*` 호출 → 42501
  - 마이그레이션 뒤 새로 만든 테이블(`CREATE TABLE public.later_t(x int)`) SELECT → 42501
  - `anonymous`: 모든 workout_ 테이블 SELECT와 RPC 3개 → 42501
  - 카탈로그 검사: `SELECT relname FROM pg_class WHERE relnamespace = 'public'::regnamespace AND relkind = 'r' AND NOT relrowsecurity` → 0행
  - public의 모든 함수 `proconfig`에 `search_path=` 포함
  - `has_function_privilege('anonymous', …)` → 전부 false
  - `has_function_privilege('authenticated', 'public.workout_bump_server_seq()', 'execute')` → false

**APP-DATA** (`flutter test`, `http/testing.dart`의 MockClient):
- `DataApiClient`:
  - URL `<DATA_API_URL>/rpc/<fn>`, POST, Bearer, JSON 본문
  - 토큰 null → 호출 없이 UnauthorizedException
  - 인증 문제 1회 → 같은 토큰으로 재전송해 성공(갱신 호출 없음)
  - 인증 문제 2회 → 갱신 1회 후 성공
  - 400 `code: null` "missing authentication credentials…" 계속 → 같은 토큰 1회 + 갱신 1회 후 UnauthorizedException
  - 400 DB 에러(예: 22P02, 문구에 token 포함) → 재시도 없이 ValidationException
  - 400 `22023` → ValidationException(한국어 message)
  - 400 기타 코드 → ValidationException('요청을 처리할 수 없어요')(영어 노출 안 됨)
  - 404 `PGRST202` → ServerException
  - 403 `42501` '로그인이 필요해요' → Unauthorized, 그 외 403 → ServerException
  - 5xx → ServerException; 연결 실패·타임아웃 → NetworkException
- `DataApiWorkoutSyncApi`: push 본문이 `{"rows":{...}}`이고 §3.2 응답을 파싱, pull 본문이 `{"since":N,"lim":500}`이고 §3.3 응답을 파싱.
- `DataApiAccountRepository`: `/rpc/delete_my_account` 본문 `{}`.
- `NeonAuthRepository`: POST 3종에 `Origin` = auth origin, 새 쿠키 이름으로 저장·전송.
- `Env`: `DATA_API_URL`, missingKeys.
- 기존 sync 엔진 테스트(가짜 `WorkoutSyncApi`)는 그대로 통과해야 함.

### 9.8 실제 인스턴스로 확인할 새 위험

> 상태(2026-11-02): **N1 확인**(인증 오류 = 400 + `code: null`, 첫 호출 42501 간헐 → §9.0·§9.4에 반영). **N2 확인**(DEFINER 안의 `auth.user_id()`는 요청 sub를 돌려줌. 반대로 INVOKER가 막혀서 0003 추가). **N3 확인**(role 클레임 → `authenticated`). **N4**는 migrate 스크립트의 `NOTIFY pgrst, 'reload schema'` + 콘솔 새로고침으로 대응. N5~N9는 실제 인스턴스 확인 기록 없음(N5·N6은 PGlite `security.test.ts`로만 검사).

| # | 위험 | 확인 방법 | 막히면 |
|---|------|----------|--------|
| N1 | Data API는 "PostgREST 호환"일 뿐 PostgREST 자체가 아님. 상태 코드·에러 `code`가 다를 수 있음(토큰 없음이 이미 400). 문서상 beta 표시는 없지만 동작 차이 가능 | 토큰 없음 / 만료 토큰 / 위조 토큰 / 22023 RAISE / 없는 함수를 각각 curl로 호출해 상태·본문 기록 | §9.4 매핑 표만 수정 |
| N2 | `auth.user_id()`가 **SECURITY DEFINER 함수 안**(neondb_owner로 실행)에서도 요청 JWT의 sub를 돌려주는지, `neondb_owner`에게 `auth.user_id()` EXECUTE가 있는지 | 테스트 계정 JWT로 `/rpc/workout_sync_push` `{"rows":{}}` → `{"applied":[],...}`(42501이면 실패) | `auth.session() ->> 'sub'` 시도, 안 되면 push만 INVOKER로 바꾸고 테이블 INSERT/UPDATE GRANT + 쓰기 정책 추가(검토 필요) |
| N3 | JWT `role` 클레임 → `authenticated` 전환 | `/rpc/workout_sync_pull` `{"since":0,"lim":1}`이 기본 종목 1개를 돌려주는지 | Data API 설정 "JWT role claim key"가 `.role`인지 확인 |
| N4 | 스키마 캐시: 마이그레이션 직후 RPC가 404 `PGRST202` | 적용 후 새로고침 전·후 호출 | 콘솔 "Refresh schema cache" 또는 `neon data-api refresh-schema --database neondb` |
| N5 | RPC 노출 범위: public에 우리 함수 외에 PUBLIC 실행 권한이 남은 함수(확장 함수 등)가 노출될 수 있음 | `SELECT p.oid::regprocedure FROM pg_proc p WHERE p.pronamespace = 'public'::regnamespace AND has_function_privilege('authenticated', p.oid, 'execute')` → 우리 3개만 나와야 함 | 추가로 나오면 다음 마이그레이션에서 REVOKE |
| N6 | 기본 권한(default ACL)이 다른 역할 명의로 남아 있을 가능성 | `SELECT pg_get_userbyid(defaclrole), defaclnamespace::regnamespace, defaclobjtype, defaclacl FROM pg_default_acl;` → `authenticated`/`anonymous` 항목이 없어야 함 | 해당 역할 명의로 `ALTER DEFAULT PRIVILEGES FOR ROLE <역할> IN SCHEMA public REVOKE ...` |
| N7 | push 안의 `CREATE TEMP TABLE ... ON COMMIT DROP`이 Data API 연결(풀링)에서 허용되는지 | 실제 push 1회 | `pg_temp` 대신 CTE 한 문장 방식으로 함수 재작성 |
| N8 | 요청 본문 크기 제한(500행 ≈ 150KB) | 500행 push 1회 | 앱 배치 크기를 200으로 낮춤(APP-DATA 상수) |
| N9 | Neon Auth POST의 `Origin` = auth origin이 운영(Allow Localhost OFF)에서도 허용되는지 | 콘솔 Allow Localhost를 꺼 보고 로그인 | 그 origin을 trusted domains에 추가 |

### 9.9 앱 주인이 할 Neon 콘솔 작업 (새 프로젝트)

1. **새 프로젝트**: Region **AWS Asia Pacific (Singapore) ap-southeast-1**, 데이터베이스 이름 `neondb`(기본값).
2. **Auth 켜기**: 프로젝트 → Auth.
   - Email & password **ON**, Email verification **OFF**.
   - **Auth URL**을 복사해 `apps/workout/.env`의 `NEON_AUTH_URL=`에 붙여 넣기.
3. **Data API 켜기**: Postgres database → Data API.
   - **Use Neon Auth ✓**, **Grant public schema access ☐(체크 해제)** → Enable Data API.
   - **API URL**(`https://<ep>.apirest.c-3.ap-southeast-1.aws.neon.tech/neondb/rest/v1` 형태)을 `apps/workout/.env`의 `DATA_API_URL=`에.
   - Settings 탭: Exposed schemas = `public`만, JWT Audience 비움, OpenAPI 끔.
   - **반드시 4번보다 먼저.**
4. **DB 연결 문자열**: Dashboard → Connect → 역할 `neondb_owner` → 연결 문자열 복사 → `db/.env`에 `DATABASE_URL=<붙여 넣기>`. 비밀값이므로 채팅·스크린샷에 올리지 않는다.
5. 터미널(루트): `melos run db:install` → `melos run db:migrate`(적용함: 0001_workout.sql, 0002_data_api.sql, 0003_pull_security_definer.sql).
6. 콘솔 Data API → **Refresh schema cache** 클릭.
7. (출시 전) 개인정보처리방침을 Notion 또는 GitHub Pages로 공개하고 URL을 `apps/workout/.env`의 `PRIVACY_POLICY_URL=`에 넣기.
