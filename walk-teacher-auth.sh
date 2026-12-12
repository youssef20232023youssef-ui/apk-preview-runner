#!/usr/bin/env bash
# Teacher's auth screens: register, register with errors, pending. Light, then dark pending.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher.debug
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherRegisterActivity" >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-register.png || true
adb shell input swipe 540 1500 540 500 250 >/dev/null 2>&1 || true
sleep 2
adb exec-out screencap -p > shots/02-register-bottom.png || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherPendingActivity" >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > shots/03-pending.png || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
adb shell am force-stop "$P" >/dev/null 2>&1 || true
adb shell am start -n "$P/com.nemo.kids.teacher.TeacherPendingActivity" >/dev/null 2>&1 || true
sleep 6
adb exec-out screencap -p > shots/04-pending-dark.png || true
ls -l shots
