#!/usr/bin/env bash
# The nine base components, on one page.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 3 >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-gallery-top.png || true
adb shell input swipe 540 1400 540 500 300 >/dev/null 2>&1 || true
sleep 2
adb exec-out screencap -p > shots/02-gallery-bottom.png || true
ls -l shots
