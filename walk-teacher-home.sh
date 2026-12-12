#!/usr/bin/env bash
# Teacher's home: the top, the mid-scroll frame where the month figures meet the bar, and the
# bottom of the scroll. Keeps relaunching until the app itself is on screen.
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

adb shell cmd uimode night no >/dev/null 2>&1 || true
for attempt in 1 2 3; do
  adb shell am force-stop "$P" >/dev/null 2>&1 || true
  adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherHomeActivity" </dev/null >/dev/null 2>&1 || true
  sleep 8
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then echo "ON_SCREEN attempt=$attempt"; break; fi
  ANR=$(python3 /tmp/anr.py 2>/dev/null | head -1)
  echo "ATTEMPT=$attempt NOT_ON_SCREEN ANR=${ANR:-none}"
  if [ -n "$ANR" ]; then set -- $ANR; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 4; fi
done
adb exec-out screencap -p > shots/01-top.png || true
# A short drag, not to the end: this is the frame where the month figures meet the bar.
adb shell input swipe 540 1700 540 1000 400 </dev/null >/dev/null 2>&1
sleep 2
adb exec-out screencap -p > shots/02-midscroll.png || true
adb shell input swipe 540 1700 540 700 300 </dev/null >/dev/null 2>&1
sleep 2
adb exec-out screencap -p > shots/03-bottom.png || true
adb logcat -d -t 400 2>/dev/null | grep -i "NemoGlass" | tail -3 || true
ls -l shots
