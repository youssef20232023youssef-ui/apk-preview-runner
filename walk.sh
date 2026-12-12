#!/usr/bin/env bash
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am start -W -n com.nemo.kids.connect/${NEMO_ACTIVITY:-.MainActivity}
sleep 8
python3 driver.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
ls -l shots
