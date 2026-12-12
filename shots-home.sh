#!/usr/bin/env bash
# Signs in and photographs home while it loads, loaded, and scrolled to the bottom.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
adb shell am start -W -n "${PACKAGE:-com.nemo.kids.connect}/${NEMO_ACTIVITY:-.compose.ComposeActivity}"
sleep 10
adb exec-out screencap -p > shots/01-login.png
python3 driver-home.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
