#!/usr/bin/env bash
# Mode 5 of the proof harness: a top bar with a way back and three rows that lead somewhere.
# Shot at the emulator's full resolution, so the marks can be read pixel by pixel.
set -uo pipefail
mkdir -p shots
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true

cat > /tmp/anr.py <<'PY'
import re, sys
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    if txt.strip() in ('Wait', 'انتظار', 'Close app', 'إغلاق التطبيق'):
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2, txt)
        break
PY

dismiss_anr() {
  for round in 1 2 3; do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
    ANR=$(python3 /tmp/anr.py 2>/dev/null | head -1)
    if [ -z "$ANR" ]; then echo "NO_ANR round=$round"; return 0; fi
    echo "ANR_DIALOG=$ANR"
    set -- $ANR
    adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
    sleep 4
  done
}

launch() {
  adb shell am force-stop com.nemo.preview.debug >/dev/null 2>&1 || true
  adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
  adb shell am start -n com.nemo.preview.debug/com.nemo.preview.PreviewActivity --ei mode 5 </dev/null >/dev/null 2>&1 \
    || adb shell am start -n com.nemo.preview/com.nemo.preview.PreviewActivity --ei mode 5 </dev/null >/dev/null 2>&1 || true
}

launch
sleep 9
dismiss_anr
launch
sleep 7
dismiss_anr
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
