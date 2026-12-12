#!/usr/bin/env bash
# The nine base components, then scrolled all the way to the last row to prove the inset.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 3 >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-gallery-top.png || true
for i in 1 2 3 4 5 6; do
  adb shell input swipe 540 1400 540 400 250 >/dev/null 2>&1 || true
  sleep 1
done
sleep 2
adb exec-out screencap -p > shots/02-gallery-bottom.png || true
ls -l shots
