#!/usr/bin/env bash
# Fills Teacher's register form and submits it for real, then photographs what the server answered.
# The email is taken from the existing staff credential in the environment, so the server's own
# duplicate check is what answers. Nothing is created either way.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
U="${NEMO_TEACHER_USER:-}"
case "$U" in
  *@*) echo "SECRET_SHAPE=email" ;;
  "") echo "SECRET_SHAPE=missing" ;;
  *) echo "SECRET_SHAPE=username" ;;
esac
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherRegisterActivity" >/dev/null 2>&1 || true
sleep 10
adb exec-out screencap -p > shots/01-register-empty.png || true

dump() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
}

dump
python3 - "$U" <<'PY' > /tmp/plan.txt 2>&1
import re, sys
u = sys.argv[1]
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
fields, buttons = [], []
for n in nodes:
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    clk = 'clickable="true"' in n
    cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
    if 'EditText' in cls:
        fields.append((y1, cx, cy))
    elif clk:
        buttons.append((y1, cx, cy, txt))
fields.sort()
for f in fields: print("FIELD", f[1], f[2])
for b in buttons: print("BUTTON", b[1], b[2], b[3])
PY
cat /tmp/plan.txt
mapfile -t FIELDS < <(grep '^FIELD' /tmp/plan.txt | awk '{print $2" "$3}')
VALUES=("Test Teacher" "Test Teacher" "30" "$U" "Test12345" "Test12345")
i=0
for f in "${FIELDS[@]}"; do
  [ "$i" -ge 6 ] && break
  set -- $f
  adb shell input tap "$1" "$2" >/dev/null 2>&1
  sleep 1
  adb shell input text "${VALUES[$i]}" >/dev/null 2>&1
  sleep 1
  i=$((i+1))
done
echo "FILLED=$i"
adb exec-out screencap -p > shots/02-register-filled.png || true
adb shell input keyevent 4 >/dev/null 2>&1
sleep 1
dump
python3 - <<'PY' > /tmp/btn.txt 2>&1
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
best = None
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    x1, y1, x2, y2 = map(int, b.groups())
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    clk = 'clickable="true"' in n
    if clk and ('سجّل' in txt or 'تسجيل' in txt or 'سجل' in txt):
        print((x1 + x2) // 2, (y1 + y2) // 2); break
    if clk and y1 > 1800 and best is None:
        best = ((x1 + x2) // 2, (y1 + y2) // 2)
else:
    if best: print(best[0], best[1])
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
sleep 10
adb exec-out screencap -p > shots/03-after-submit.png || true
dump
python3 - <<'PY' > /tmp/after.txt 2>&1
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    txt = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if txt.strip():
        print("TEXT:", txt)
PY
cat /tmp/after.txt
adb logcat -d -t 300 2>/dev/null | grep -iE "nemo|AndroidRuntime|FATAL" | tail -15 || true
ls -l shots
