#!/usr/bin/env bash
# Submits Teacher's register form to the live route and photographs the server's answer.
# The password is digits only: the app's own rule accepts it, the server's rule refuses it,
# so a real call goes out and a real answer comes back without creating an account.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherRegisterActivity" >/dev/null 2>&1 || true
sleep 10
adb exec-out screencap -p > shots/01-register-empty.png || true

type_into() {
  adb shell input tap "$1" "$2" >/dev/null 2>&1
  sleep 1
  adb shell input text "$3" >/dev/null 2>&1
  sleep 1
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 1
}

type_into 540 555  TestTeacher
type_into 540 792  TestTeacher
type_into 540 1108 30
type_into 540 1593 check.route@example.com
type_into 592 1909 12345678
type_into 592 2146 12345678
adb exec-out screencap -p > shots/02-register-filled.png || true

adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' > /tmp/btn.txt 2>&1
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
fallback = None
hit = None
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if 'clickable="true"' not in n: continue
    cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
    if 'سجّل' in txt or 'سجل' in txt:
        hit = (cx, cy)
    if y1 > 2200 and fallback is None:
        fallback = (cx, cy)
pick = hit or fallback
print(pick[0], pick[1]) if pick else print("")
PY
cat /tmp/btn.txt
BTN=$(head -1 /tmp/btn.txt)
if [ -n "$BTN" ]; then
  set -- $BTN
  adb shell input tap "$1" "$2" >/dev/null 2>&1
  echo "TAPPED_SUBMIT=$1,$2"
else
  echo "NO_SUBMIT_FOUND"
fi
sleep 3
adb exec-out screencap -p > shots/03-working.png || true
sleep 9
adb exec-out screencap -p > shots/04-after-submit.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' 2>&1 | head -40
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if txt.strip(): print("TEXT:", txt)
PY
adb logcat -d -t 400 2>/dev/null | grep -iE "nemo|AndroidRuntime|FATAL" | tail -15 || true
ls -l shots
