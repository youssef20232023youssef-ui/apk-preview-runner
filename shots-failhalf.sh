#!/usr/bin/env bash
# Failure half of the retry: network off, tap retry, the banner must return intact.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
python3 driver-failhalf.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
adb shell cmd connectivity airplane-mode disable || true
ls -l shots
