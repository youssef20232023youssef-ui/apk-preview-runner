#!/usr/bin/env bash
# Submits Teacher's register form to the live route and photographs the server's answer.
# The password is digits only: the app's rule accepts it, the server's refuses it, so a real
# call goes out and a real answer comes back without creating an account.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherRegisterActivity" >/dev/null 2>&1 || true
sleep 10
adb exec-out screencap -p > shots/01-register-empty.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' > /tmp/plan.txt 2>&1
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
fields = []
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' in cls:
        fields.append(((y1 + y2) // 2, (x1 + x2) // 2))
fields.sort()
for y, x in fields: print(x, y)
PY
cat /tmp/plan.txt
VALUES=("TestTeacher" "30" "check.route@example.com" "12345678" "12345678")
i=0
while read -r cx cy; do
  [ -z "${cx:-}" ] && continue
  [ "$i" -ge 5 ] && break
  adb shell input tap "$cx" "$cy" >/dev/null 2>&1
  sleep 1
  adb shell input text "${VALUES[$i]}" >/dev/null 2>&1
  sleep 1
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 1
  i=$((i+1))
done < /tmp/plan.txt
echo "FILLED=$i"
adb exec-out screencap -p > shots/02-register-filled.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' > /tmp/btn.txt 2>&1
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
hit = None
low = None
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if 'clickable="true"' not in n: continue
    cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
    if 'سجّل' in txt or 'سجل' in txt: hit = (cx, cy)
    if y1 > 2000 and low is None: low = (cx, cy)
pick = hit or low
print(f"{pick[0]} {pick[1]}" if pick else "")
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
ls -l shots
