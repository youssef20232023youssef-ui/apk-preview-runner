#!/usr/bin/env bash
# The release artifact on a clean device: uninstall anything installed, install this APK, open
# it, sign in, and photograph each of the four screens.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher
adb uninstall com.nemo.kids.teacher </dev/null >/dev/null 2>&1 || true
adb uninstall com.nemo.kids.teacher.debug </dev/null >/dev/null 2>&1 || true
adb install app.apk </dev/null || adb install -r app.apk </dev/null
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
        y = (int(b.group(2)) + int(b.group(4))) // 2
        x = (int(b.group(1)) + int(b.group(3))) // 2
        out.append((y, x))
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
tap_text "دخول"
for wait in 1 2 3 4 5 6; do sleep 5; dump; grep -q "الشهر" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }; done
adb exec-out screencap -p > shots/01-home.png || true
tap_text "الأطفال"; sleep 7; adb exec-out screencap -p > shots/02-kids.png || true
tap_text "الحضور"; sleep 8; adb exec-out screencap -p > shots/03-records.png || true
tap_text "الحساب"; sleep 6; adb exec-out screencap -p > shots/04-account.png || true
dump
python3 - <<'PY' 2>&1 | head -24
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY
ls -l shots
