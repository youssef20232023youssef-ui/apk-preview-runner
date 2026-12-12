#!/usr/bin/env bash
# Why does the release APK not come to the front? Install it, launch it, and read the device
# instead of guessing: is the process alive, which activity is resumed, and what is in the crash
# buffer. No tapping, no typing, nothing that assumes a state.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.owner
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb logcat -c </dev/null >/dev/null 2>&1 || true
adb logcat -b crash -c </dev/null >/dev/null 2>&1 || true
adb shell am start -W -n "$P/com.nemo.kids.owner.OwnerLoginActivity" </dev/null 2>&1 | head -12
sleep 12
echo "PIDOF=$(adb shell pidof "$P" </dev/null 2>/dev/null)"
echo "RESUMED=$(adb shell dumpsys activity activities </dev/null 2>/dev/null | grep -m1 -E 'mResumedActivity|topResumedActivity' )"
echo "=== CRASH BUFFER"
adb logcat -d -b crash </dev/null 2>/dev/null | tail -40
echo "=== APP LOG"
adb logcat -d </dev/null 2>/dev/null | grep -E "com.nemo.kids.owner|NemoOwner|AndroidRuntime" | tail -40
adb exec-out screencap -p > shots/diag.png
echo "=== DONE"
