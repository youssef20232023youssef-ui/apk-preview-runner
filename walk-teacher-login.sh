#!/usr/bin/env bash
# Photographs Teacher's Compose sign-in, light then dark, and prints what the launcher says.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell pm list packages | grep nemo || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
echo "--- start light"
adb shell am start -n "com.nemo.kids.teacher.debug/com.nemo.kids.teacher.TeacherLoginActivity" || true
sleep 9
adb shell dumpsys activity activities | grep -i "mResumedActivity\|topResumedActivity" | head -3 || true
adb exec-out screencap -p > shots/01-teacher-login-light.png || true
echo "--- logcat"
adb logcat -d -t 200 2>/dev/null | grep -iE "nemo|AndroidRuntime|FATAL" | tail -25 || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
adb shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
adb shell am start -n "com.nemo.kids.teacher.debug/com.nemo.kids.teacher.TeacherLoginActivity" >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > shots/02-teacher-login-dark.png || true
ls -l shots
