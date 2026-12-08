# 앱 공장 (make-apps)

여러 개의 Flutter 앱을 같은 뼈대로 찍어내는 모노레포.
앱 주인은 비개발자다. 설명은 쉬운 한국어로, 작업은 아래 규칙대로 한다.

## 스택

**별도 서버가 없다.** 앱이 Neon Auth로 로그인해 JWT를 받고, 그 JWT로 Neon Data API(DB 앞의 REST)를 직접 부른다. 보안은 전부 DB 안(GRANT·RLS·RPC 함수)에 있다.

| 영역 | 도구 | 비고 |
|------|------|------|
| 앱 | Flutter 3.47 / Dart 3.13 | 상태관리 Riverpod 3 (코드 생성 없이 `Provider`/`FutureProvider` 사용) |
| 모노레포 | Dart pub workspace + Melos 8 | Melos 설정은 루트 `pubspec.yaml`의 `melos:` 키 (melos.yaml 없음) |
| 서버 API | Neon Data API (PostgREST 호환) | 앱 → `POST <DATA_API_URL>/rpc/<함수>`, `Authorization: Bearer <Neon Auth JWT>`. 클라이언트는 `app_data`의 `DataApiClient` |
| DB | Neon Postgres (싱가포르, ap-southeast-1) | SQL은 루트 `db/`(npm, Dart 워크스페이스 밖). 마이그레이션은 `@neondatabase/serverless`의 `Client`, 테스트는 PGlite |
| 인증 | Neon Auth (Managed Better Auth) | 이메일+비밀번호. 앱은 REST로 로그인(`NeonAuthRepository`), Data API가 JWT를 검증, DB는 `auth.user_id()`(= JWT `sub`)로 사용자 구분 |
| 폰 DB | drift (SQLite) | workout 앱. 코드 생성(`melos run gen:workout`), 생성된 `.g.dart`는 git에 올린다 |
| 앱 업데이트 | Shorebird | Dart 코드 변경은 스토어 재심사 없이 패치 |
| ~~백엔드~~ | ~~Hono 4 on Cloudflare Workers~~ | `apps/backend`: **동결·사용 안 함.** 지울지는 앱 주인이 결정. 고치지도, 새 기능을 넣지도 않는다 |

**라이브러리 설정을 바꿀 때는 기억이 아니라 최신 공식 문서를 먼저 확인한다** (context7 또는 공식 사이트).

## 폴더 구조

```
make-apps/
├─ pubspec.yaml          # 워크스페이스 루트: 멤버 목록 + melos 설정 + 공통 의존성 버전
├─ pubspec.lock          # 워크스페이스 전체가 공유하는 lock 파일 (하나만 존재)
├─ CLAUDE.md             # 이 파일
├─ docs/                 # PRD 등 문서. 앱별 문서는 docs/<앱 이름>/ (workout: ARCHITECTURE.md, privacy-policy.md)
├─ db/                   # 앱 공장 공용 DB (npm 패키지, Dart 워크스페이스 밖)
│  ├─ migrations/        # 0001_workout.sql, 0002_data_api.sql, 0003_pull_security_definer.sql …
│  ├─ scripts/migrate.mjs# 안 적용된 마이그레이션만 이름순 적용 + 스키마 캐시 새로고침 요청
│  ├─ test/              # vitest + PGlite: 마이그레이션·RPC·권한 테스트
│  └─ .env               # DATABASE_URL (비밀값, git 제외)
├─ store-assets/         # 스토어 제출용 그림 (아래 "스토어 에셋")
│  ├─ icon/              # concepts/(시안), final/(최종 아이콘 원본·PNG), tools/(export-final.sh 등)
│  ├─ screenshots/       # raw/(에뮬레이터 캡처), google-play/, app-store/(6.9"), app-store/6.3-inch/, tools/
│  ├─ feature-graphic/   # 구글 플레이 피처 그래픽 1024x500
│  ├─ tools/             # preview.html (전체 미리보기 시트)
│  └─ preview.png        # 아이콘·스크린샷·피처 그래픽을 한 장에 모은 확인용 시트
├─ apps/
│  ├─ workout/           # 1호 앱: 헬스크크 (운동 기록, Flutter, drift, Shorebird 설정됨. 패키지 id·Dart 이름은 workout 그대로)
│  └─ backend/           # (동결·사용 안 함) 예전 Hono 백엔드. 수정 금지
└─ packages/
   ├─ core/   (app_core) # 순수 Dart 유틸: Env, AppException, Clock, DateUtil, Formatters
   ├─ ui/     (app_ui)   # 디자인 시스템: AppTheme, 색·간격·글꼴, AppButton·AppCard·EmptyState 등
   └─ data/   (app_data) # 서버 통신: DataApiClient, NeonAuthRepository, AuthController, 계정 삭제, 연결 상태, Riverpod 프로바이더
```

패키지 이름은 다른 pub 패키지와 충돌하지 않도록 `app_` 접두사를 쓴다(폴더명은 `core/ui/data`).

### 의존 방향 (반드시 지킨다)

```
apps/<앱>  ──▶  app_data  ──▶  app_core          app_data ──HTTP──▶ Neon Auth
     │                          ▲                app_data ──HTTP──▶ Neon Data API ──▶ db/의 함수·테이블
     └──────▶  app_ui            │
     └──────────────────────────┘
```

- 앱은 `packages/`만 가져다 쓴다. **앱끼리는 절대 서로 import 하지 않는다.**
- `app_core`는 아무 패키지에도 의존하지 않는다(Flutter도 X).
- `app_ui`는 `app_core`/`app_data`를 모른다. `app_data`는 `app_ui`를 모른다.
- 두 개 이상의 앱이 쓰게 된 코드만 `packages/`로 올린다. 한 앱 전용 코드(예: workout의 동기화 API `DataApiWorkoutSyncApi`)는 그 앱 안에 둔다.
- 앱의 서버 호출은 전부 `dataApiClientProvider`(`DataApiClient.rpc`)로 한다. `ApiClient`·`apiClientProvider`·`healthProvider`는 예전 백엔드용으로 남아 있을 뿐 **새 사용처 금지.**
- `db/`와 앱 사이의 계약은 RPC 함수 이름·인자·응답 JSON이다. 바꾸면 앱 쪽 호출 코드와 `db/test`를 같이 고친다.

## 규칙

### 비밀값
- 비밀값은 `.env` 파일에만 둔다. `.gitignore`가 `.env`, `.env.*`를 제외하고 `.env.example`만 올린다.
- `.env`를 새로 쓰거나 키를 추가하면 같은 폴더의 `.env.example`에도 **값 없이** 키와 설명을 추가한다.
- **에이전트는 `.env` 파일을 열거나 값을 출력하지 않는다.** 들어 있는지 확인할 때는 `grep -c '^DATABASE_URL=postgres' db/.env`처럼 숫자만 보는 명령을 쓴다. 값은 앱 주인이 직접 붙여 넣는다.
- `db/.env`: `DATABASE_URL`(Neon 콘솔 > Connect > `neondb_owner` 연결 문자열). **비밀값.** 마이그레이션 때만 쓴다.
- 앱의 `.env`(예: `apps/workout/.env`)는 `--dart-define-from-file=.env`로 앱에 **그대로 컴파일되어 들어간다.** 공개돼도 되는 값만 넣는다: `APP_ENV`, `NEON_AUTH_URL`, `DATA_API_URL`, `PRIVACY_POLICY_URL`(`API_BASE_URL`은 사용 안 함, 비워 둠). DB 주소 같은 비밀값은 절대 넣지 않는다.
- 앱에서 환경변수는 `app_core`의 `Env`로 읽는다. 키를 추가하면 `Env`(필수 값이면 `missingKeys`도)와 `.env.example`을 같이 고친다.

### 코드
- UI 문구는 한국어.
- 화면에서 색·간격 숫자를 직접 쓰지 말고 `app_ui`의 `AppSpacing`, `AppRadius`, `Theme.of(context).colorScheme`을 쓴다. 앱마다 다른 것은 **브랜드색 하나**(`AppTheme.light(seedColor: ...)`).
- 서버 호출 실패는 `AppException` 하위 타입으로 다루고, 화면은 `e.message`(한국어 사용자 문구)를 보여 준다. 서버의 영어 문구는 화면에 절대 보여 주지 않는다(`DataApiClient`가 이미 걸러 준다).
- 공통 의존성 버전은 루트 `pubspec.yaml`의 `melos.command.bootstrap.dependencies`에서 관리한다. `melos bootstrap` 때 각 패키지의 버전이 자동으로 맞춰진다.
- `flutter_test`가 `test_api`를 고정하기 때문에 `test` 패키지는 Flutter SDK와 맞는 버전(현재 `^1.31.1`)을 쓴다. 올리면 `melos bootstrap`이 실패한다.
- 같은 이유로 `build_runner`는 `^2.16.1`로 둔다(`test ^1.31.1`이 analyzer <14를 요구). 더 높은 버전으로 올리지 않는다.
- drift 테이블을 바꾸면 `melos run gen:workout`으로 코드를 다시 만들고, 생성된 `.g.dart`를 git에 올린다(그래야 `melos analyze`가 코드 생성 없이 통과).

### DB 규칙 (`db/`)
- **마이그레이션**은 `db/migrations/NNNN_<이름>.sql`(4자리 번호, 이름순 적용). 파일 안에 `BEGIN/COMMIT`을 쓰지 않는다(스크립트가 파일마다 트랜잭션으로 감싼다). **이미 적용한 파일은 절대 고치지 않는다** — 바꿀 것이 있으면 다음 번호 파일을 새로 만든다(예: `0003_pull_security_definer.sql`).
- **테이블 이름은 앱 이름 접두사**(`workout_sets`, `habit_entries`). 모든 사용자 행에 `user_id text` = JWT의 `sub`(`auth.user_id()`). 기본 데이터(모두에게 보이는 행)만 `user_id IS NULL`.
- **새 테이블은 같은 마이그레이션 안에서 반드시** ① `ENABLE ROW LEVEL SECURITY` ② 정책(보통 `FOR SELECT TO authenticated USING (user_id = (SELECT auth.user_id()))`) ③ 명시적 `GRANT`(보통 `SELECT ... TO authenticated`만). 기본 권한에 기대지 않는다. `anonymous`에는 아무것도 주지 않는다.
- **쓰기는 RPC 함수로만.** `authenticated`에 테이블 `INSERT/UPDATE/DELETE` 권한을 주지 않는다(검증·충돌 규칙을 우회하지 못하게).
- **모든 함수**(트리거 함수 포함): `SET search_path = ''` + 함수 안의 모든 이름을 스키마까지 적는다(`public.workout_sets`, `nextval('public.workout_server_seq')`). 만든 뒤 `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anonymous;` 그리고 필요한 역할에만 `GRANT EXECUTE ... TO authenticated;`.
- **`auth.user_id()`를 부르는 함수는 반드시 `SECURITY DEFINER`.** 실제 Neon에서 `authenticated`는 `auth` 스키마를 쓸 수 없어서, `SECURITY INVOKER` 함수는 "permission denied for schema auth"(42501)가 난다. 대신 DEFINER 함수는 RLS를 건너뛰므로 **모든 문장을 `v_uid := auth.user_id()`로 직접 거른다.** RLS 정책 안의 `auth.user_id()`는 괜찮다.
- 함수가 처음에 `v_uid IS NULL`이면 `RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501'`. 요청 값 오류는 `RAISE EXCEPTION '<한국어 문구>' USING ERRCODE = '22023', DETAIL = '<영어 코드>'` → 앱에서 `ValidationException(문구)`. 행 단위 거부는 예외 대신 응답 JSON에 담는다(workout push의 `rejected` 참고).
- Data API에 노출되는 스키마는 `public`뿐이다. 앱이 직접 부르면 안 되는 내부 함수는 `<앱>_private` 스키마에 두고 `REVOKE ALL ... FROM PUBLIC`.
- **계정 삭제**는 공용 RPC `public.delete_my_account()` 하나다(모든 앱이 같은 Neon Auth 사용자를 공유). 새 앱이 테이블을 만들면 그 앱의 마이그레이션에서 `CREATE OR REPLACE FUNCTION public.delete_my_account()`로 **기존 DELETE를 전부 유지한 채** 새 테이블 DELETE를 추가하고, REVOKE/GRANT를 다시 적는다. 사용자 삭제는 `DELETE FROM neon_auth."user" WHERE id = v_uid::uuid`(session·account는 CASCADE).
- 적용 전제: Neon 콘솔에서 **Data API를 먼저 켠다**(`authenticated` 역할과 `auth.user_id()`가 그때 생긴다). 적용 후 Data API 스키마 캐시를 새로고침해야 새 함수가 보인다(스크립트가 `NOTIFY pgrst, 'reload schema'`를 보내지만, 안 보이면 콘솔 Data API > "Refresh schema cache"). 새로고침 전에는 RPC가 404 `PGRST202`.
- 새 함수·테이블에는 `db/test`에 테스트를 추가한다(`helpers.ts`의 `asRole`로 `authenticated`/`anonymous` 흉내). PGlite 스텁도 실제처럼 `auth` 스키마 USAGE를 주지 않으므로 INVOKER 실수는 테스트에서 잡힌다.

### 완료 전 체크 (작업을 끝내기 전에 반드시 통과)
```bash
melos bootstrap
melos analyze          # info·warning도 실패로 처리
melos test
melos run db:test      # DB 마이그레이션·RPC·권한 테스트 (처음이면 melos run db:install 먼저)
```

## 명령어

환경 준비(터미널마다 한 번, 또는 `~/.zprofile`에 추가):
```bash
export PATH="$HOME/develop/flutter/bin:$HOME/.pub-cache/bin:$HOME/.shorebird/bin:$PATH"
```

| 명령 | 하는 일 |
|------|---------|
| `melos bootstrap` | 모든 패키지 의존성 설치 + 공통 버전 맞추기 (처음, 그리고 pubspec 바꿀 때마다) |
| `melos analyze` | 전체 정적 분석 |
| `melos test` | 전체 Dart/Flutter 테스트 (Flutter는 `flutter test`, 순수 Dart는 `dart test`) |
| `melos run format` | 코드 포맷 정리 |
| `melos run run:workout` | workout 앱 실행 (에뮬레이터/기기 켜 둔 상태, `apps/workout/.env` 필요) |
| `melos run icons:workout` | workout 앱 아이콘 다시 만들기 (`store-assets/icon/final/` 원본 → android/ios 아이콘, pbxproj 버그 줄 자동 복구. 아래 "스토어 에셋") |
| `melos run gen:workout` | workout 앱 코드 생성 (drift 폰 DB 테이블을 바꾼 뒤, `.g.dart`는 git에 올림) |
| `melos run db:install` | `db/` npm 패키지 설치 (처음 한 번) |
| `melos run db:migrate` | Neon DB에 안 적용된 마이그레이션 적용 (`db/.env`의 `DATABASE_URL` 필요, Data API를 먼저 켜 둘 것) |
| `melos run db:test` | DB 마이그레이션·RPC·권한 테스트 (PGlite, 인터넷·`.env` 불필요) |
| `melos run backend:install` / `backend:dev` / `backend:test` | (동결) 예전 Hono 백엔드용. 쓰지 않는다 |

- 앱은 클라우드의 Neon Auth·Data API 주소로 바로 붙는다. 로컬 서버가 없으므로 안드로이드 에뮬레이터·iOS 시뮬레이터·실기기 모두 같은 `.env`를 쓰고, 인터넷만 되면 된다(예전의 `10.0.2.2:8787` 같은 로컬 주소는 필요 없음).
- 에뮬레이터에서 로그인·동기화가 안 되면 `.env`의 `NEON_AUTH_URL`·`DATA_API_URL`이 채워져 있는지(`Env.missingKeys`), 에뮬레이터에 인터넷이 되는지부터 본다.

## Neon에서 확인된 사실 (2026-11-02, 실제 인스턴스)

새 앱도 같은 Neon 프로젝트(같은 `NEON_AUTH_URL`·`DATA_API_URL`)를 쓴다. 아래는 `NeonAuthRepository`·`DataApiClient`에 이미 반영돼 있다. 바꿀 일이 생기면 이 두 파일만 고친다.

**Neon Auth (Better Auth)**
- 가입 `POST <AUTH_URL>/sign-up/email`, 로그인 `POST <AUTH_URL>/sign-in/email`, 로그아웃 `POST <AUTH_URL>/sign-out`(`Content-Type: application/json` + 본문 `{}`).
- 세션 쿠키 이름 `__Secure-neon-auth.session_token`. 값은 `set-cookie`에 온 그대로(URL 인코딩된 상태) 저장하고 그대로 돌려보낸다.
- **모든 POST에 `Origin: <AUTH_URL의 origin>`** 필요. 없으면 가입은 400 `MISSING_ORIGIN`, 로그아웃은 403.
- JWT는 `GET /get-session` 응답 헤더 `set-auth-jwt`(없으면 `GET /token`). EdDSA, 수명 15분, `sub` = 사용자 UUID, `iss` = `aud` = auth origin.
- 이메일 인증 OFF, 세션 7일. `/delete-user`는 꺼져 있음 → 계정 삭제는 RPC `delete_my_account`가 SQL로 `neon_auth."user"`를 지운다(CASCADE).

**Data API**
- 게이트웨이의 인증 오류(토큰 없음·만료·위조)는 전부 **HTTP 400 + `code: null`**(401 아님).
- 막 받은 JWT가 첫 호출에서 가끔 42501 "로그인이 필요해요"를 받는다. 그래서 `DataApiClient`는 인증 오류면 ① 같은 토큰으로 한 번 더 ② 새 토큰을 받아 한 번 더 ③ 그래도 실패하면 `UnauthorizedException`(RPC는 모두 멱등이라 재전송 안전).
- `authenticated`는 `auth` 스키마를 쓸 수 없다 → `auth.user_id()`를 부르는 함수는 SECURITY DEFINER(위 DB 규칙).
- 마이그레이션 뒤에는 스키마 캐시 새로고침(스크립트의 `NOTIFY pgrst, 'reload schema'` 또는 콘솔 "Refresh schema cache").

**Neon 콘솔 설정(이미 끝남, 프로젝트를 새로 만들 때만)**: 리전 싱가포르(ap-southeast-1) → Auth 켜기(Email & password ON, Email verification OFF) → Data API 켜기("Use Neon Auth" ON, "Grant public schema access" **OFF**) → 그다음에 `db/.env`에 `DATABASE_URL` 넣고 `melos run db:install && melos run db:migrate` → "Refresh schema cache". 자세한 순서는 `docs/workout/ARCHITECTURE.md` §9.9.

## 새 앱 추가하는 방법

예: 이름이 `habit`(습관 기록)인 앱. 아래 `habit`과 브랜드색만 바꿔서 그대로 따라 한다.

1. **Flutter 앱 만들기** (루트에서)
   ```bash
   flutter create --org com.hwanga --project-name habit --platforms android,ios --empty apps/habit
   rm -rf apps/habit/.idea apps/habit/*.iml apps/habit/pubspec.lock apps/habit/.dart_tool
   ```

2. **`apps/habit/pubspec.yaml`을 workout과 같은 형태로 바꾸기** — `resolution: workspace`가 핵심:
   ```yaml
   name: habit
   description: 습관 기록 앱 (앱 공장 N호).
   publish_to: none
   version: 0.1.0+1
   resolution: workspace

   environment:
     sdk: ^3.13.0
     flutter: ">=3.47.0"

   dependencies:
     app_core: any
     app_data: any
     app_ui: any
     flutter:
       sdk: flutter
     flutter_riverpod: ^3.4.3

   dev_dependencies:
     flutter_test:
       sdk: flutter
     flutter_lints: ^6.0.0

   flutter:
     uses-material-design: true
   ```
   go_router·drift 등이 필요하면 루트 `melos.command.bootstrap.dependencies`에 있는 버전 그대로 추가한다.

3. **루트 `pubspec.yaml`에 등록**
   - `workspace:` 목록에 `- apps/habit` 추가
   - `melos.scripts`에 실행 스크립트 추가:
     ```yaml
     run:habit:
       description: habit 앱 실행 (apps/habit/.env 필요)
       run: cd apps/habit && flutter run --dart-define-from-file=.env
     ```
   - drift를 쓰면 `gen:habit`(`cd apps/habit && dart run build_runner build`)도 추가

4. **앱 코드 뼈대** — `apps/workout/lib/`의 `main.dart`, `app.dart`를 복사해 이름·제목·브랜드색(`habitBrandColor`)만 바꾼다. 첫 화면은 `EmptyState`로 시작. `apps/workout/test/app_test.dart`도 복사해 고친다. 로그인은 `app_data`의 `authControllerProvider`를 그대로 쓴다.

5. **환경변수** — `apps/workout/.env.example`을 `apps/habit/.env.example`로 복사, 그다음 `cp .env.example .env`. `NEON_AUTH_URL`·`DATA_API_URL`은 workout과 **같은 값**(같은 Neon 프로젝트)이므로 앱 주인에게 workout `.env`에서 복사해 넣어 달라고 한다(에이전트는 값을 보지 않는다).

6. **플랫폼 설정**
   - `android/app/src/main/AndroidManifest.xml`: `<uses-permission android:name="android.permission.INTERNET"/>` 추가(없으면 출시 빌드에서 통신 불가), `android:label`을 한국어 앱 이름으로
   - `ios/Runner/Info.plist`: `CFBundleDisplayName`을 한국어 앱 이름으로
   - 로컬 서버가 없으므로 debug 매니페스트의 `usesCleartextTraffic`, iOS `NSAllowsLocalNetworking`은 넣지 않아도 된다(workout에는 예전 설정이 남아 있음)

7. **Shorebird 연결** (앱 주인이 `shorebird login`을 해 둔 상태여야 함)
   ```bash
   cd apps/habit && shorebird init
   ```
   생성된 `shorebird.yaml`은 git에 올린다(app_id는 비밀이 아님).

8. **DB가 필요하면** `db/migrations/000N_habit.sql`(다음 번호)을 만든다. 위 **DB 규칙**을 전부 지킨다:
   - 테이블 `habit_...`, 모든 행에 `user_id text NOT NULL DEFAULT auth.user_id()`
   - 각 테이블: `ENABLE ROW LEVEL SECURITY` + SELECT 정책 + `GRANT SELECT ... TO authenticated`
   - 쓰기용 RPC 함수 `public.habit_...(...) RETURNS jsonb`: `LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''`, 첫 줄에서 `v_uid := auth.user_id()` 검사, 모든 문장을 `user_id = v_uid`로 제한, `REVOKE ALL ... FROM PUBLIC, anonymous` + `GRANT EXECUTE ... TO authenticated`
   - `public.delete_my_account()`를 `CREATE OR REPLACE`로 다시 정의해 habit 테이블 DELETE 추가(기존 workout DELETE 유지)
   - 함께 쓸 수 있는 예: `0002_data_api.sql`(workout의 RLS·push/pull RPC), `0003_pull_security_definer.sql`
   - 앱에서는 앱 안에 `DataApiHabitApi` 같은 클래스를 만들어 `ref.watch(dataApiClientProvider).rpc('habit_...', params: {...})`로 부른다

9. **DB 테스트·적용**
   - `db/test/habit.test.ts`를 만들어 RPC 결과·다른 사용자 행 차단·`anonymous` 차단·직접 INSERT 차단(42501)·계정 삭제 후 0행을 검사 → `melos run db:test`
   - 통과하면 앱 주인이 `melos run db:migrate` 실행(또는 에이전트가 실행하되 `db/.env`는 열지 않는다) → 새 RPC가 404면 콘솔 "Refresh schema cache"

10. **확인**: `melos bootstrap && melos analyze && melos test && melos run db:test`, 그리고 `melos run run:habit`으로 에뮬레이터에서 실행.

11. **문서** — 이 파일의 폴더 구조와 명령어 표에 새 앱을 추가한다.

## 스토어 에셋 (`store-assets/`)

- 앱 이름은 **헬스크크**(화면 제목, `android:label`, `CFBundleDisplayName`). 패키지 id(`com.hwanga.workout`)와 Dart 패키지 이름(`workout`)은 바꾸지 않는다.
- **규격(2026-11 공식 문서 확인)**
  - 구글 플레이: 휴대전화 스크린샷 4장 1080x1920(9:16, 추천 노출 조건), 피처 그래픽 1024x500. JPEG 또는 24비트 PNG, 알파 없음.
  - 애플: 6.9" = **1320x2868**(1290x2796, 1260x2736도 허용), 6.3" = **1206x2622**(현재 "필수"로 표시된 크기). PNG/JPEG, 알파 없음. 둘 다 만들어 둔다.
- **다시 만들기**
  - 아이콘: `store-assets/icon/final/icon.svg`가 원본 → `bash store-assets/icon/tools/export-final.sh`로 PNG들 생성 → `melos run icons:workout`으로 앱에 적용. 앱 안 로고(스플래시·로그인)는 `apps/workout/assets/app_logo.png`(최종 아이콘을 320px로 줄인 것)라서 아이콘을 바꾸면 이것도 같이 바꾼다.
  - 스크린샷·피처 그래픽: `store-assets/screenshots/tools/render.sh` (문구·순서는 파일 위쪽 `SHOTS` 표). 헤드리스 Chrome으로 찍고 크기·알파를 검사한다. 캡처는 `screenshots/raw/`의 PNG를 쓴다.
  - 캡처용 데이터: `SEED_CREDS=<git 밖 파일> store-assets/screenshots/tools/seed_demo.sh`가 실제 Neon에 데모 계정 + 8주치 기록을 만든다(매번 새 계정, 비밀번호는 그 파일에만). 다 쓰면 `SEED_CREDS=<같은 파일> store-assets/screenshots/tools/delete_demo.sh`로 계정·기록을 지우고(`delete_my_account` RPC) 그 파일도 지운다.
  - 상태 표시줄 정리: `store-assets/screenshots/tools/demo_mode.sh on|off` (09:41, 배터리·와이파이 가득, 알림 숨김). 캡처: `adb exec-out screencap -p > raw/xxx.png`.
  - 전체 확인: `store-assets/tools/preview.html` → `store-assets/preview.png`(명령은 html 맨 위 주석).
- **flutter_launcher_icons는 전역 도구로** 쓴다: `dart pub global activate flutter_launcher_icons 0.14.4`. dev_dependency로 넣으면 cli_util 버전이 melos 8과 충돌해 `melos bootstrap`이 실패한다. 설정은 `apps/workout/flutter_launcher_icons.yaml`.
- 0.14.4 버그: 실행하면 `ios/Runner.xcodeproj/project.pbxproj`의 `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;`가 `= AppIcon;`으로 바뀐다. `melos run icons:workout`이 바로 되돌리지만, 직접 실행했다면 `YES`로 고친다.
- 아이콘·앱 이름·에셋 변경은 **스토어 재배포**가 필요하다(Shorebird 패치로는 안 바뀐다).

## Shorebird (재심사 없는 업데이트)

- Shorebird CLI 1.6.134 설치됨(`~/.shorebird`, 내장 Flutter 3.47.8). 앱 코드는 이 Flutter 버전에서도 빌드되어야 하므로 `flutter: ">=3.47.0"` 제약을 유지한다.
- workout 앱은 연결 완료(2026-11-02, `shorebird init`): `apps/workout/shorebird.yaml`에 app_id가 있고, `pubspec.yaml`의 `flutter.assets`에 `shorebird.yaml`이 등록돼 있다. 이 두 가지를 지우지 않는다.
- 스토어용 빌드는 `flutter build` 대신 Shorebird로 만든다:
  ```bash
  cd apps/workout
  shorebird release android -- --dart-define-from-file=.env
  shorebird release ios -- --dart-define-from-file=.env
  ```
- 이후 Dart 코드만 바꿨다면 패치 배포:
  ```bash
  shorebird patch android -- --dart-define-from-file=.env
  shorebird patch ios -- --dart-define-from-file=.env
  ```
- 패치로 안 되는 변경(스토어 재배포 필요): 네이티브 코드가 들어간 패키지 추가/업그레이드, 권한·Info.plist·AndroidManifest 변경, 앱 아이콘, Flutter 버전 업그레이드, 에셋(이미지·폰트) 변경 등.

## 아직 검증 안 된 것 / 남은 결정

- **개인정보처리방침 호스팅**: 본문은 `docs/workout/privacy-policy.md`. Notion 공개 페이지 또는 GitHub Pages 중 정해서 공개한 뒤 URL을 `apps/workout/.env`의 `PRIVACY_POLICY_URL`에 넣는다. 그 전까지는 비워 두고(설정 화면에서 링크 숨김), 스토어 제출 전에 반드시 채운다.
- **`apps/backend` 삭제 여부**: 앱 주인 결정 대기. 그동안 동결(수정 금지). 지우게 되면 루트 `pubspec.yaml`의 `backend:*` 스크립트, `app_data`의 `ApiClient`·`apiClientProvider`·`healthProvider`·`HealthStatus`, `Env.apiBaseUrl`·`.env.example`의 `API_BASE_URL`도 함께 정리한다.
- 실제 인스턴스에서 아직 확인 기록이 없는 것(`docs/workout/ARCHITECTURE.md` §9.8):
  - 500행 push 요청 크기 제한(N8). 막히면 앱의 배치 크기(`SyncEngine.maxPushRows`)를 낮춘다.
  - 콘솔 Auth의 "Allow Localhost"를 끈 운영 설정에서도 `Origin = auth origin` POST가 허용되는지(N9).
  - `authenticated`가 실행할 수 있는 public 함수가 우리 RPC뿐인지, `authenticated`/`anonymous` 기본 권한(default ACL)이 남아 있지 않은지(N5·N6 카탈로그 쿼리).
  - Better Auth 에러 코드 문자열(`USER_ALREADY_EXISTS…`, `INVALID_EMAIL_OR_PASSWORD` 등)이 한국어 문구로 맞게 바뀌는지.
