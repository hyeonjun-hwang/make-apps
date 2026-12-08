#!/usr/bin/env bash
# seed_demo.sh로 만든 데모 계정과 모든 기록을 지운다(delete_my_account RPC). 비밀번호는 출력하지 않는다.
# 사용: SEED_CREDS=<seed 때 쓴 파일> store-assets/screenshots/tools/delete_demo.sh
# 성공하면 SEED_CREDS 파일은 직접 지운다.
set -euo pipefail
: "${SEED_CREDS:?SEED_CREDS(seed_demo.sh 때 쓴 자격 정보 파일)를 지정하세요}"
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
APP="$ROOT/apps/workout"
TMP_TEST="$APP/test/integration/_delete_demo_tmp_test.dart"
cp "$(dirname "$0")/delete_demo_test.dart" "$TMP_TEST"
trap 'rm -f "$TMP_TEST"' EXIT
cd "$APP"
DELETE_DEMO=1 SEED_CREDS="$SEED_CREDS" flutter test "$TMP_TEST" --reporter expanded
