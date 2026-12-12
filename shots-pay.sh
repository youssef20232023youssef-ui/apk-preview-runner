#!/usr/bin/env bash
# Signs in, opens payments, photographs it, the pay placeholder, and the way back.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d '\r')
echo "package: $PKG"
adb shell am start -W -n "$PKG/${NEMO_ACTIVITY:-com.nemo.kids.connect.compose.ComposeActivity}" \
  || adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 8
adb exec-out screencap -p > shots/00-launch.png
python3 driver-pay.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
