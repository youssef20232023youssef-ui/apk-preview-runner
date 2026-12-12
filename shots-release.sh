#!/usr/bin/env bash
# Clean device, release build: install, open, sign in, photograph the sign-in and the home.
set -uxo pipefail
mkdir -p shots
adb uninstall com.nemo.kids.connect || true
adb uninstall com.nemo.kids.connect.debug || true
adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d '\r')
echo "package: $PKG"
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity" || true
sleep 6
if ! python3 guard.py "تسجيل الدخول" 60; then
  echo "HARNESS FAILURE: dropping this run's frames"
  rm -f shots/*.png
  exit 2
fi
python3 driver-release.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
