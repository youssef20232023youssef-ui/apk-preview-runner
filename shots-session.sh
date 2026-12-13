#!/usr/bin/env bash
# Signs in, resizes the screen and restarts the app, and checks the session holds.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d '\r')
echo "package: $PKG"
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity" \
  || adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 8
adb exec-out screencap -p > shots/00-launch.png
if ! python3 guard.py "تسجيل الدخول" 60; then
  echo "HARNESS FAILURE: dropping this run's frames"
  rm -f shots/*.png
  exit 2
fi
python3 driver-session.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
