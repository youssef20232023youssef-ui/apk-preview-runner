#!/usr/bin/env bash
# Submits Teacher's register form to the live route and photographs the server's answer.
# The password is digits only: the app's rule accepts it, the server's refuses it, so a real
# call goes out and a real answer comes back without creating an account.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherRegisterActivity" >/dev/null 2>&1 || true
sleep 12
adb exec-out screencap -p > shots/01-register-empty.png || true

read_fields() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  python3 /tmp/fields.py
}

for try in 1 2 3 4 5 6; do
  cat > /tmp/fields.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
out = []
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' in cls:
        out.append(((y1 + y2) // 2, (x1 + x2) // 2))
out.sort()
for y, x in out:
    print(x, y)
PY
  read_fields > /tmp/plan.txt 2>&1
  n=$(grep -c . /tmp/plan.txt || true)
  echo "TRY=$try FIELDS=$n"
  [ "$n" -ge 5 ] && break
  sleep 3
done
cat /tmp/plan.txt

VALUES=("TestTeacher" "30" "check.route@example.com" "12345678" "12345678")
mapfile -t PLAN < /tmp/plan.txt
i=0
for line in "${PLAN[@]}"; do
  [ -z "$line" ] && continue
  [ "$i" -ge 5 ] && break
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
adb exec-out screencap -p > shots/02-register-filled.png || true

adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
cat > /tmp/btn.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
hit = None
low = None
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if 'clickable="true"' not in n:
        continue
    cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
    if 'سجّل' in txt or 'سجل' in txt:
        hit = (cx, cy)
    if y1 > 2000 and low is None:
        low = (cx, cy)
pick = hit or low
print("%d %d" % pick if pick else "")
PY
python3 /tmp/btn.py > /tmp/btn.txt 2>&1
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
sleep 8
adb exec-out screencap -p > shots/04-after-submit.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
cat > /tmp/texts.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if txt.strip():
        print("TEXT:", txt)
PY
python3 /tmp/texts.py 2>&1 | head -40
ls -l shots
