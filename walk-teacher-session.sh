#!/usr/bin/env bash
# Sign in once, photograph the day, then kill the app and open it again: the session must
# survive a cold start, and logging out must end it.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
tap_text() {
  dump
  cat > /tmp/find.py <<'PY'
import re, sys
want = sys.argv[1]
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    if t.strip() == want:
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
  local coords=$(python3 /tmp/find.py "$1" | head -1)
  echo "TAP_TEXT=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}

adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 9
dump
cat > /tmp/fields.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
out = []
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' in cls:
        out.append(((y1 := (int(b.group(2)) + int(b.group(4))) // 2), (int(b.group(1)) + int(b.group(3))) // 2))
out.sort()
for y, x in out: print(x, y)
PY
python3 /tmp/fields.py > /tmp/plan.txt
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
tap_text "دخول"
for wait in 1 2 3 4 5 6 7 8; do
  sleep 5
  dump
  if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then echo "DAY_LANDED wait=$wait"; break; fi
  echo "still loading wait=$wait"
done
adb exec-out screencap -p > shots/01-home-with-month.png || true
# Cold start: kill the process, open the app again, and the day must come back without a password.
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 12
dump
if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then echo "SESSION_RESUMED=yes"; else echo "SESSION_RESUMED=no"; fi
adb exec-out screencap -p > shots/02-cold-start.png || true
# Log out, and the sign-in screen must be what is left.
tap_text "تسجيل الخروج"
sleep 5
dump
if grep -q "نسيت الباسورد" /tmp/ui.xml 2>/dev/null; then echo "LOGOUT_OK=yes"; else echo "LOGOUT_OK=no"; fi
adb exec-out screencap -p > shots/03-after-logout.png || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 8
dump
if grep -q "الشهر" /tmp/ui.xml 2>/dev/null; then echo "AFTER_LOGOUT_RESUMED=yes"; else echo "AFTER_LOGOUT_RESUMED=no"; fi
ls -l shots
