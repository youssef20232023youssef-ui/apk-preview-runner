#!/usr/bin/env bash
# Mode 5 of the proof harness: a top bar with a way back and three rows that lead somewhere.
# Shot at the emulator's full resolution. The launcher sometimes throws its own ANR dialog over
# the app; this keeps relaunching until the app is actually the thing on screen.
set -uo pipefail
mkdir -p shots
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true

cat > /tmp/anr.py <<'PY'
import re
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

FOUND=0
for attempt in 1 2 3 4; do
  adb shell am force-stop com.nemo.preview >/dev/null 2>&1 || true
  adb shell am start -W -n com.nemo.preview/com.nemo.preview.PreviewActivity --ei mode 5 </dev/null 2>&1 | tail -3
  sleep 8
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  if grep -q "ملف الطفل" /tmp/ui.xml 2>/dev/null; then
    echo "APP_ON_SCREEN attempt=$attempt"
    FOUND=1
    break
  fi
  ANR=$(python3 /tmp/anr.py 2>/dev/null | head -1)
  echo "ATTEMPT=$attempt NOT_ON_SCREEN ANR=${ANR:-none}"
  if [ -n "$ANR" ]; then
    set -- $ANR
    adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
    sleep 4
  fi
done
adb exec-out screencap -p > shots/01-chevrons.png || true
echo "FOUND=$FOUND"
adb shell dumpsys activity activities 2>/dev/null | grep -i "topResumedActivity\|mResumedActivity" | head -2 || true
python3 - <<'PY' 2>&1 | head -20
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if txt.strip():
        print("TEXT:", txt)
PY
ls -l shots
