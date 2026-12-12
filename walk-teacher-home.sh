#!/usr/bin/env bash
# Teacher's home, light then dark. Keeps relaunching until the app itself is on screen.
set -uo pipefail
mkdir -p shots
adb install -r app.apk </dev/null || adb install app.apk </dev/null
P=com.nemo.kids.teacher.debug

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

shoot() {
  local out="$1"
  local found=0
  for attempt in 1 2 3; do
    adb shell am force-stop "$P" >/dev/null 2>&1 || true
    adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherHomeActivity" </dev/null >/dev/null 2>&1 || true
    sleep 8
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
    if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then found=1; break; fi
    ANR=$(python3 /tmp/anr.py 2>/dev/null | head -1)
    echo "ATTEMPT=$attempt NOT_ON_SCREEN ANR=${ANR:-none}"
    if [ -n "$ANR" ]; then set -- $ANR; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 4; fi
  done
  adb exec-out screencap -p > "shots/$out" || true
  echo "SHOT=$out FOUND=$found"
}

adb shell cmd uimode night no >/dev/null 2>&1 || true
shoot 01-home-light.png
adb shell input swipe 540 1600 540 700 300 </dev/null >/dev/null 2>&1
sleep 2
adb exec-out screencap -p > shots/02-home-light-bottom.png || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
shoot 03-home-dark.png
ls -l shots
