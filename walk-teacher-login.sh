#!/usr/bin/env bash
# Photographs Teacher's Compose sign-in, light then dark.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell am start -n "$PACKAGE/.TeacherLoginActivity" >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > shots/01-teacher-login-light.png || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
adb shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
adb shell am start -n "$PACKAGE/.TeacherLoginActivity" >/dev/null 2>&1 || true
sleep 6
adb exec-out screencap -p > shots/02-teacher-login-dark.png || true
ls -l shots
