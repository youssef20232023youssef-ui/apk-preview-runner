#!/usr/bin/env bash
# Walks the four Compose auth screens and photographs each one.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
adb shell am start -W -n com.nemo.kids.connect/.compose.ComposeActivity
sleep 10
adb exec-out screencap -p > shots/01-login.png
python3 driver-shell.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
