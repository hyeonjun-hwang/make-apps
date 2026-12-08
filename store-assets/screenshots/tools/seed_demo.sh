#!/usr/bin/env bash
# 데모 계정을 새로 만들고 8주치 샘플 기록을 실제 Neon에 올린다.
# 사용: SEED_CREDS=/어딘가/git-밖/.env.demo store-assets/screenshots/tools/seed_demo.sh
# 이메일·비밀번호는 SEED_CREDS 파일에만 저장된다(출력하지 않음). 실행할 때마다 새 계정이 생긴다.
set -euo pipefail
: "${SEED_CREDS:?SEED_CREDS(자격 정보를 저장할 git 밖 파일 경로)를 지정하세요}"
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
APP="$ROOT/apps/workout"
TMP_TEST="$APP/test/integration/_seed_demo_tmp_test.dart"
cp "$(dirname "$0")/seed_demo_test.dart" "$TMP_TEST"
trap 'rm -f "$TMP_TEST"' EXIT
cd "$APP"
SEED_DEMO=1 SEED_CREDS="$SEED_CREDS" flutter test "$TMP_TEST" --reporter expanded
