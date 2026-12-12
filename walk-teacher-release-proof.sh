#!/usr/bin/env bash
# The signed release on a clean device: uninstall, install, open, sign in, photograph four screens.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher
adb uninstall com.nemo.kids.teacher </dev/null >/dev/null 2>&1 || true
adb uninstall com.nemo.kids.teacher.debug </dev/null >/dev/null 2>&1 || true
adb install app.apk </dev/null || adb install -r app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true

cat > /tmp/ui.py <<'PY'
import re, sys
mode, arg = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else '')
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
def bounds(n):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: return None
    x1, y1, x2, y2 = map(int, b.groups())
    return x1, y1, x2, y2
def text(n):
    return (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
if mode == 'tap':
    for n in nodes:
        b = bounds(n)
        if b and text(n).strip() == arg:
            print((b[0] + b[2]) // 2, (b[1] + b[3]) // 2); break
elif mode == 'fields':
    out = []
    for n in nodes:
        b = bounds(n)
        if not b: continue
        cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
        if 'EditText' in cls:
            out.append(((b[1] + b[3]) // 2, (b[0] + b[2]) // 2))
    out.sort()
    for y, x in out: print(x, y)
elif mode == 'anr':
    for n in nodes:
        b = bounds(n)
        if b and text(n).strip() in ('Wait', 'انتظار', 'Close app', 'إغلاق التطبيق'):
            print((b[0] + b[2]) // 2, (b[1] + b[3]) // 2); break
elif mode == 'texts':
    for n in nodes:
        t = text(n)
        if t.strip(): print("TEXT:", t)
PY

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }

for round in 1 2 3 4; do
  dump
  if grep -q "تسجيل الدخول" /tmp/ui.xml 2>/dev/null; then echo "SIGNIN_ON_SCREEN round=$round"; break; fi
  ANR=$(python3 /tmp/ui.py anr | head -1)
  echo "PRE round=$round ANR=${ANR:-none}"
  [ -n "$ANR" ] && set -- $ANR && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
  sleep 7
done

dump
python3 /tmp/ui.py fields > /tmp/plan.txt
mapfile -t PLAN < /tmp/plan.txt
VALUES=("${NEMO_TEACHER_USER:-}" "${NEMO_TEACHER_PASS:-}")
i=0
for line in "${PLAN[@]}"; do
  [ -z "$line" ] && continue
  [ "$i" -ge 2 ] && break
  set -- $line
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 1
  adb shell input text "${VALUES[$i]}" </dev/null >/dev/null 2>&1; sleep 1
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 1
  i=$((i+1))
done
echo "FILLED=$i"
SIGNIN=$(python3 /tmp/ui.py tap "دخول" | head -1)
echo "TAP_SIGNIN=${SIGNIN:-none}"
[ -n "$SIGNIN" ] && set -- $SIGNIN && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
for wait in 1 2 3 4 5 6; do sleep 5; dump; grep -q "الشهر" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }; done
adb exec-out screencap -p > shots/01-home.png || true
for tab in "الأطفال:02-kids" "الحضور:03-records" "الحساب:04-account"; do
  label="${tab%%:*}"; out="${tab##*:}"
  COORDS=$(python3 /tmp/ui.py tap "$label" | head -1)
  echo "TAP=$label -> ${COORDS:-none}"
  [ -n "$COORDS" ] && set -- $COORDS && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  sleep 8
  adb exec-out screencap -p > "shots/$out.png" || true
done
dump
python3 /tmp/ui.py texts | head -20
ls -l shots
