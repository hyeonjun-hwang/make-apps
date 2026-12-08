#!/usr/bin/env bash
# 최종 아이콘 내보내기: final/*.svg → final/*.png + final/preview.png
# 사용법: bash store-assets/icon/tools/export-final.sh   (macOS + Google Chrome 필요)
#
#   app-store-1024.png      1024 불투명 RGB (알파 채널 없음, Apple 요구)
#   google-play-512.png     512 32비트 RGBA PNG, 꽉 찬 정사각형 (Play 콘솔 규격, 모서리는 Google이 깎음)
#   adaptive-foreground.png 1024 투명 배경, 흰 마크 (108dp 레이어)
#   adaptive-background.png 1024 단색 #E8590C (앱에는 색상값으로 적용)
#   adaptive-monochrome.png 1024 투명 배경 (Android 13+ 테마 아이콘)
set -euo pipefail

TOOLS="$(cd "$(dirname "$0")" && pwd)"
FINAL="$(dirname "$TOOLS")/final"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shot <svg> <out.png> <size> <opaque|alpha>
shot() {
  local bg_flag=() body_bg="#fff"
  if [[ "$4" == alpha ]]; then bg_flag=(--default-background-color=00000000); body_bg="transparent"; fi
  cat > "$TMP/page.html" <<EOF
<!doctype html><html><body style="margin:0;background:$body_bg">
<img src="file://$1" width="$3" height="$3" style="display:block"></body></html>
EOF
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --allow-file-access-from-files --user-data-dir="$TMP/profile" ${bg_flag[@]+"${bg_flag[@]}"} \
    --virtual-time-budget=2000 --window-size="$3,$3" --screenshot="$2" "file://$TMP/page.html" >/dev/null 2>&1
  echo "exported $(basename "$2")"
}

shot "$FINAL/icon.svg"                "$FINAL/app-store-1024.png"      1024 opaque
shot "$FINAL/icon.svg"                "$FINAL/google-play-512.png"      512 alpha
python3 -I "$TOOLS/png_rgba.py" "$FINAL/google-play-512.png" "$FINAL/google-play-512.png" # Chrome이 뺀 알파 채널 복구
shot "$FINAL/adaptive-foreground.svg" "$FINAL/adaptive-foreground.png" 1024 alpha
shot "$FINAL/adaptive-background.svg" "$FINAL/adaptive-background.png" 1024 opaque
shot "$FINAL/adaptive-monochrome.svg" "$FINAL/adaptive-monochrome.png" 1024 alpha

"$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
  --allow-file-access-from-files --user-data-dir="$TMP/profile" \
  --virtual-time-budget=2000 --window-size=1600,"${PREVIEW_HEIGHT:-660}" \
  --screenshot="$FINAL/preview.png" "file://$TOOLS/preview.html" >/dev/null 2>&1
echo "exported preview.png"

cd "$FINAL" && for f in *.png; do
  sips -g pixelWidth -g pixelHeight -g hasAlpha "$f" | awk -v f="$f" 'NR>1{printf "%s=%s ", $1, $2} END{print " <- " f}'
done
