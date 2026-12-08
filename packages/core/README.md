# app_core

모든 앱이 공유하는 **순수 Dart** 유틸. Flutter에 의존하지 않는다.

- `Env` — `--dart-define-from-file=.env` 로 주입된 환경변수
- `AppException` — 공통 에러 (네트워크/인증/검증/서버/알 수 없음)
- `DateUtil` — 날짜 키(`YYYY-MM-DD`), 주 시작(월요일) 계산
- `Formatters` — 천 단위 쉼표, kg, 한국어 날짜 표기
