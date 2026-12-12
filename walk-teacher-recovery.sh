#!/usr/bin/env bash
# The sign-in screen with its recovery link, closed then opened, at full resolution.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 9
adb exec-out screencap -p > shots/01-signin-closed.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
cat > /tmp/find.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    if 'نسيت' in t:
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
TAP=$(python3 /tmp/find.py 2>/dev/null | head -1)
echo "TAP=${TAP:-none}"
if [ -n "$TAP" ]; then set -- $TAP; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; fi
sleep 3
adb exec-out screencap -p > shots/02-signin-open.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' 2>&1 | head -14
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY
ls -l shots
