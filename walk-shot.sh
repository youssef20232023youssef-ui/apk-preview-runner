#!/usr/bin/env bash
# Photographs the frosted bar over three backdrops: a light page, a dark page, a busy image.
set -uo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
for m in 0 1 2; do
  adb shell cmd uimode night no >/dev/null 2>&1 || true
  adb shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
  adb shell am start -n "$PACKAGE/.PreviewActivity" --ei mode "$m" >/dev/null 2>&1 || true
  sleep 7
  adb exec-out screencap -p > "shots/0${m}-glass.png" || true
done
ls -l shots
