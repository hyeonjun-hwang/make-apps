#!/usr/bin/env bash
# 아이콘 시안 렌더링: concepts/*.svg → concepts/png/*.png (1024px) + concepts/comparison.png
# 사용법: bash store-assets/icon/tools/render.sh   (어디서 실행해도 됨, macOS + Google Chrome 필요)
set -euo pipefail

TOOLS="$(cd "$(dirname "$0")" && pwd)"
ICON="$(dirname "$TOOLS")"
CONCEPTS="$ICON/concepts"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

shot() { # shot <url> <out.png> <width> <height>
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --allow-file-access-from-files --user-data-dir="$TMP/profile" \
    --virtual-time-budget=2000 --window-size="$3,$4" --screenshot="$2" "$1" >/dev/null 2>&1
}

mkdir -p "$CONCEPTS/png"
for svg in "$CONCEPTS"/concept-*.svg; do
  name="$(basename "$svg" .svg)"
  cat > "$TMP/$name.html" <<EOF
<!doctype html><html><body style="margin:0;background:#fff">
<img src="file://$svg" width="1024" height="1024" style="display:block"></body></html>
EOF
  shot "file://$TMP/$name.html" "$CONCEPTS/png/$name.png" 1024 1024
  echo "rendered png/$name.png"
done

shot "file://$TOOLS/comparison.html" "$CONCEPTS/comparison.png" 1680 "${COMPARISON_HEIGHT:-1560}"
echo "rendered comparison.png"
