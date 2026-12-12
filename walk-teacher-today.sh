#!/usr/bin/env bash
# Sign in for real with the test teacher, then photograph the home the server actually describes.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 9
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
cat > /tmp/fields.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
out = []
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' in cls:
        out.append(((y1 + y2) // 2, (x1 + x2) // 2))
out.sort()
for y, x in out: print(x, y)
PY
python3 /tmp/fields.py > /tmp/plan.txt
cat /tmp/plan.txt
mapfile -t PLAN < /tmp/plan.txt
VALUES=("${NEMO_TEACHER_USER:-}" "${NEMO_TEACHER_PASS:-}")
i=0
for line in "${PLAN[@]}"; do
  [ -z "$line" ] && continue
  [ "$i" -ge 2 ] && break
  set -- $line
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  sleep 1
  adb shell input text "${VALUES[$i]}" </dev/null >/dev/null 2>&1
  sleep 1
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1
  sleep 1
  i=$((i+1))
done
echo "FILLED=$i"
adb exec-out screencap -p > shots/01-signin-filled.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
cat > /tmp/btn.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
# The label sits on a child node of the button, so the text is what locates it; a tap at its
# centre reaches the button whether or not that node is the clickable one.
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    if t.strip() == 'دخول':
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
BTN=$(python3 /tmp/btn.py | head -1)
echo "TAP_SIGNIN=${BTN:-none}"
[ -n "$BTN" ] && set -- $BTN && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
# teacher.today can take a few seconds on a cold Apps Script start, so wait for the day itself.
for wait in 1 2 3 4 5 6; do
  sleep 5
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then echo "DAY_LANDED wait=$wait"; break; fi
  if grep -q "مفيش اتصال\|مقدرناش\|الجلسة" /tmp/ui.xml 2>/dev/null; then echo "DAY_FAILED wait=$wait"; break; fi
  echo "still loading wait=$wait"
done
adb exec-out screencap -p > shots/02-home-real.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' 2>&1 | head -30
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY
ls -l shots
