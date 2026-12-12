#!/usr/bin/env bash
# Scrolls the glass list to its very last row: the proof that the bar does not sit on top of it.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 4 >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-glass-top.png || true
for i in $(seq 1 12); do
  adb shell input swipe 540 1500 540 400 200 >/dev/null 2>&1 || true
  sleep 0.6
done
sleep 2
adb exec-out screencap -p > shots/02-glass-last-row.png || true
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 3 >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > shots/03-gallery-buttons.png || true
ls -l shots
