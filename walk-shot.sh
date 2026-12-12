#!/usr/bin/env bash
# Opens one app to its first screen and photographs it, in light and then in dark.
# No sign-in, no driving: this is for a design proof, not a flow.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb shell monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > shots/01-first-screen-light.png || true
adb shell cmd uimode night yes >/dev/null 2>&1 || true
sleep 4
adb exec-out screencap -p > shots/02-first-screen-dark.png || true
ls -l shots
