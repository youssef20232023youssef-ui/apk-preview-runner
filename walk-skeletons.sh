#!/usr/bin/env bash
# Mode 6 of the harness: the loading skeletons, each drawn by the real component.
set -uo pipefail
mkdir -p shots
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true
for attempt in 1 2 3; do
  adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
  adb shell am start -W -n com.nemo.preview/com.nemo.preview.PreviewActivity --ei mode 6 </dev/null >/dev/null 2>&1 || true
  sleep 8
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  if grep -q "هياكل التحميل" /tmp/ui.xml 2>/dev/null; then echo "ON_SCREEN attempt=$attempt"; break; fi
  echo "ATTEMPT=$attempt NOT_ON_SCREEN"
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1
  sleep 2
done
adb exec-out screencap -p > shots/01-skeletons.png || true
ls -l shots
