#!/usr/bin/env bash
# 안드로이드 에뮬레이터 상태 표시줄을 스크린샷용으로 깔끔하게(09:41, 배터리·와이파이 가득, 알림 없음).
# 사용: demo_mode.sh [on|off]   (기본 on, 기기 지정은 ANDROID_SERIAL=emulator-5554)
set -euo pipefail
export ANDROID_SERIAL="${ANDROID_SERIAL:-emulator-5554}"
b() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
if [ "${1:-on}" = "off" ]; then b exit; exit 0; fi
adb shell settings put global sysui_demo_allowed 1
b enter
b clock -e hhmm 0941
b battery -e level 100 -e plugged false -e powersave false
b network -e wifi show -e level 4 -e fully true
b network -e mobile hide
b network -e airplane hide
b notifications -e visible false
b status -e volume hide -e bluetooth hide -e location hide -e alarm hide -e sync hide -e mute hide -e speakerphone hide -e tty hide -e eri hide -e zen hide
echo "demo mode on ($ANDROID_SERIAL)"
