#!/usr/bin/env bash
# Runs one Nemo staff APK. PACKAGE, TABS and SIGNIN_LABEL come from the workflow inputs.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
python3 staff_driver.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
