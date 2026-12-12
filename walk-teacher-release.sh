#!/usr/bin/env bash
# The release artifact, not a debug build: install it, open it the way a person does (the
# launcher icon), photograph the sign-in, then open the home screen and photograph it.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
# Launcher intent, exactly what tapping the icon does.
adb shell monkey -p "$P" -c android.intent.category.LAUNCHER 1 </dev/null >/dev/null 2>&1 || true
sleep 9
adb exec-out screencap -p > shots/01-release-signin.png || true
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
python3 - <<'PY' 2>&1 | head -12
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip():
        print("TEXT:", t)
PY
# The home screen is not exported in release; the shell can still start it for a photograph.
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherHomeActivity" </dev/null >/dev/null 2>&1 || echo "HOME_START_REFUSED"
sleep 8
adb exec-out screencap -p > shots/02-release-home.png || true
adb shell dumpsys activity activities 2>/dev/null | grep -i "topResumedActivity" | head -2 || true
adb logcat -d -s AndroidRuntime:E NemoGlass:* 2>/dev/null | tail -8 || true
ls -l shots
