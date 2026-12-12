#!/usr/bin/env bash
# Mode 5 of the proof harness: a top bar with a way back and three rows that lead somewhere.
# Shot at the emulator's full resolution, so the marks can be read pixel by pixel.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop com.nemo.preview.debug >/dev/null 2>&1 || true
adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
adb shell am start -n com.nemo.preview.debug/com.nemo.preview.PreviewActivity --ei mode 5 >/dev/null 2>&1 \
  || adb shell am start -n com.nemo.preview/com.nemo.preview.PreviewActivity --ei mode 5 >/dev/null 2>&1 || true
sleep 9
adb exec-out screencap -p > shots/01-chevrons.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' 2>&1 | head -20
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if txt.strip():
        print("TEXT:", txt)
PY
ls -l shots
