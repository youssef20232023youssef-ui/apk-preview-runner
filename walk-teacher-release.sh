#!/usr/bin/env bash
# The signed release artifact: install, open it from the launcher, dismiss the emulator
# launcher's own ANR dialog if it appears, photograph the sign-in, then the home screen.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true

cat > /tmp/anr.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    if t.strip() in ('Wait', 'انتظار', 'Close app', 'إغلاق التطبيق'):
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY

shoot_until() {
  local marker="$1" out="$2"
  for attempt in 1 2 3 4; do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
    if grep -q "$marker" /tmp/ui.xml 2>/dev/null; then
      echo "ON_SCREEN attempt=$attempt marker=$marker"
      adb exec-out screencap -p > "shots/$out" || true
      return 0
    fi
    ANR=$(python3 /tmp/anr.py 2>/dev/null | head -1)
    echo "ATTEMPT=$attempt marker=$marker ANR=${ANR:-none}"
    if [ -n "$ANR" ]; then set -- $ANR; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 3; fi
    sleep 4
  done
  adb exec-out screencap -p > "shots/$out" || true
  return 1
}

adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell monkey -p "$P" -c android.intent.category.LAUNCHER 1 </dev/null >/dev/null 2>&1 || true
sleep 8
shoot_until "تسجيل الدخول" 01-release-signin.png
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherHomeActivity" </dev/null >/dev/null 2>&1 || echo "HOME_START_REFUSED"
sleep 7
shoot_until "الشهر" 02-release-home.png
adb shell dumpsys activity activities 2>/dev/null | grep -i "topResumedActivity" | head -2 || true
adb logcat -d -s AndroidRuntime:E 2>/dev/null | tail -6 || true
ls -l shots
