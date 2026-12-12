#!/usr/bin/env bash
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
python3 unban_driver.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
