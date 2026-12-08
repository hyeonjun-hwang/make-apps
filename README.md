# make-apps — 앱 공장

여러 Flutter 앱을 같은 뼈대(공통 디자인·로그인·DB)로 찍어내는 모노레포.
별도 서버 없이 앱이 Neon Auth로 로그인하고 Neon Data API로 DB에 직접 붙는다.
구조, 규칙, 새 앱 추가 방법은 [CLAUDE.md](CLAUDE.md)에 있다.

```bash
melos bootstrap          # 설치
melos analyze            # 검사
melos test               # 앱·패키지 테스트
melos run run:workout    # 운동 기록 앱 실행 (apps/workout/.env 필요)
melos run gen:workout    # 운동 기록 앱 코드 생성 (폰 DB 테이블을 바꾼 뒤)

melos run db:install     # DB 도구 설치 (처음 한 번)
melos run db:test        # DB 테스트
melos run db:migrate     # Neon DB에 마이그레이션 적용 (db/.env 필요)
```

`apps/backend`(예전 Hono 백엔드)는 사용하지 않는다(동결).
