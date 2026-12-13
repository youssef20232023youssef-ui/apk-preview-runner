#!/usr/bin/env bash
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d "\r")
echo "package: $PKG"
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity"
sleep 8
if ! python3 guard.py "تسجيل الدخول" 60; then
  echo "HARNESS FAILURE: dropping this run frames"
  rm -f shots/*.png
  exit 2
fi
python3 driver-scale.py || echo "driver reported a problem"
adb shell settings put system font_scale 1.0 || true
adb shell wm size reset || true
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
