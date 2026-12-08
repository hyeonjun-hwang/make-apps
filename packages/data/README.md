# app_data

모든 앱이 서버와 통신할 때 쓰는 패키지.

- `ApiClient` — 공통 백엔드(apps/backend) 호출. 로그인 상태면 JWT를 자동으로 붙이고, 실패를 `AppException`으로 바꾼다.
- `AuthRepository` / `NeonAuthRepository` — 이메일 회원가입·로그인·로그아웃, JWT 발급 (Neon Auth REST)
- `SessionStore` — 세션 토큰 보관 (실제: 키체인/보안 저장소, 테스트: 메모리)
- Riverpod 프로바이더 — `envProvider`, `apiClientProvider`, `authRepositoryProvider`, `healthProvider` 등

⚠️ `NeonAuthRepository`는 공식 문서 기준으로 작성했지만 아직 실제 Neon 프로젝트로 검증하지 않았다. 첫 로그인 기능 개발 때 확인한다.

앱 전용 데이터(예: 운동 기록 모델)는 이 패키지가 아니라 각 앱 안에 둔다. 두 개 이상의 앱이 쓰게 되면 그때 여기로 옮긴다.
