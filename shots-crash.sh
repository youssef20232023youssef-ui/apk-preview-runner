#!/usr/bin/env bash
# Installs build 92, launches it, and captures the full crash stack on launch and after a size change.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d '\r')
echo "package: $PKG"
dump_crash () {
  local tag="$1"
  adb logcat -d > /tmp/lc.txt
  echo "=== LOGCAT $tag ==="
  grep -n -A 60 "FATAL EXCEPTION" /tmp/lc.txt | head -90
  echo "=== END $tag ==="
  adb shell pidof "$PKG" || echo "no pid $tag"
}
adb logcat -c
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity"
sleep 12
adb exec-out screencap -p > shots/01-launch.png
dump_crash launch
adb logcat -c
adb shell wm size 720x1280
sleep 10
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity"
sleep 12
adb exec-out screencap -p > shots/02-after-resize.png
dump_crash resize
adb logcat -c
adb shell wm size reset
sleep 6
adb shell am force-stop "$PKG"
sleep 3
adb shell am start -W -n "$PKG/com.nemo.kids.connect.compose.ComposeActivity"
sleep 12
adb exec-out screencap -p > shots/03-cold-start.png
dump_crash cold
ls -l shots
