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
# The throwaway account was locked by the server-side test at 11:12 EET (09:12 UTC) for fifteen
# minutes. Attempts before 09:28 UTC would answer ACCOUNT_LOCKED immediately and give no counting
# states, so the run waits for the lock to expire rather than wasting the frames.
while [ "$(date -u +%H%M)" -lt "0928" ]; do echo "waiting for the previous lock to expire"; sleep 20; done
python3 driver-lock.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
