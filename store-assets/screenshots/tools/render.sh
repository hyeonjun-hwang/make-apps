#!/usr/bin/env bash
# 스토어 스크린샷(구글 플레이·앱 스토어)과 피처 그래픽을 헤드리스 Chrome으로 다시 만든다.
# 사용: store-assets/screenshots/tools/render.sh        (문구·순서는 아래 SHOTS 표에서 고친다)
# 결과: ../google-play/*.png (1080x1920), ../app-store/*.png (1320x2868, 6.9"),
#       ../app-store/6.3-inch/*.png (1206x2622), ../../feature-graphic/*.png (1024x500)
# 마지막에 sips로 크기와 알파 채널 없음을 확인한다(혹시 알파가 생기면 JPEG를 거쳐 알파 없는 PNG로 저장).
set -euo pipefail
TOOLS="$(cd "$(dirname "$0")" && pwd)"
OUT="$(cd "$TOOLS/.." && pwd)"
FG_OUT="$(cd "$TOOLS/../../feature-graphic" && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# 순서|파일이름|캡처|큰 문구(줄바꿈은 |)|작은 문구
SHOTS=(
  "01|workout|workout-s5.png|세트·무게 10초 기록|지난번 무게를 보면서 바로 입력해요"
  "02|progress|stats-s9-bench.png|늘어나는 무게를|그래프로|종목별 최고 기록과 성장 곡선"
  "03|history|history-s4.png|지난 운동 한눈에|달력에서 날짜만 누르면 그날 기록"
  "04|signup|login-s1.png|가입하면 바로 시작|이메일 하나로, 폰을 바꿔도 기록은 그대로"
)
# 폴더|가로|세로
SIZES=(
  "google-play|1080|1920"
  "app-store|1320|2868"
  "app-store/6.3-inch|1206|2622"
)

enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$1"; }

# Chrome 캡처 → 알파 없는 PNG
shoot() { # url w h out
  local url="$1" w="$2" h="$3" out="$4" raw="$TMP/raw.png"
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run --no-default-browser-check \
    --force-device-scale-factor=1 --virtual-time-budget=4000 --allow-file-access-from-files \
    --user-data-dir="$TMP/profile" --window-size="$w,$h" --screenshot="$raw" "$url" >/dev/null 2>&1
  if sips -g hasAlpha "$raw" | grep -q 'hasAlpha: yes'; then
    # 알파가 있으면 JPEG(최고 품질)를 거쳐 알파 없는 PNG로
    sips -s format jpeg -s formatOptions 100 "$raw" --out "$TMP/flat.jpg" >/dev/null
    sips -s format png "$TMP/flat.jpg" --out "$out" >/dev/null
  else
    cp "$raw" "$out"
  fi
}

for size in "${SIZES[@]}"; do
  IFS='|' read -r dir w h <<<"$size"
  mkdir -p "$OUT/$dir"
  for s in "${SHOTS[@]}"; do
    # 큰 문구에 | 가 들어갈 수 있으므로 앞 3칸과 마지막 칸만 고정으로 자른다
    num="${s%%|*}"; rest="${s#*|}"; name="${rest%%|*}"; rest="${rest#*|}"
    shot="${rest%%|*}"; rest="${rest#*|}"; sub="${rest##*|}"; title="${rest%|*}"
    url="file://$TOOLS/screenshot.html?shot=$(enc "../raw/$shot")&title=$(enc "$title")&sub=$(enc "$sub")"
    shoot "$url" "$w" "$h" "$OUT/$dir/$num-$name.png"
    echo "$dir/$num-$name.png"
  done
done

# 피처 그래픽: 아이콘이 있으면 최종본, 없으면 자리 표시 초안
ICON="$(cd "$OUT/.." && pwd)/icon/final/app-store-1024.png"   # 최종 아이콘(1024 불투명)
shoot "file://$TOOLS/feature-graphic.html" 1024 500 "$FG_OUT/draft.png"
echo "feature-graphic/draft.png"
if [ -f "$ICON" ]; then
  shoot "file://$TOOLS/feature-graphic.html?icon=$(enc "$ICON")" 1024 500 "$FG_OUT/feature-graphic-1024x500.png"
  echo "feature-graphic/feature-graphic-1024x500.png (icon: ${ICON##*/store-assets/})"
fi

echo "── 확인 (크기 · 알파) ──"
find "$OUT/google-play" "$OUT/app-store" "$FG_OUT" -name '*.png' | sort | while read -r f; do
  sips -g pixelWidth -g pixelHeight -g hasAlpha "$f" | awk -v f="${f#$OUT/../}" 'NR>1{printf "%s=%s ", $1, $2} END{print " " f}'
done
