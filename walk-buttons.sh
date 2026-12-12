#!/usr/bin/env bash
# The button states on the gallery page: primary, quiet, danger, working, disabled.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 3 >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-buttons-light.png || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
adb shell am start -n com.nemo.preview/.PreviewActivity --ei mode 3 >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > shots/02-buttons-dark.png || true
ls -l shots
