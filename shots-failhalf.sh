#!/usr/bin/env bash
# Failure half of the retry: network off, tap retry, the banner must return intact.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell settings put global hide_error_dialogs 1 || true
# The debug variant carries an applicationId suffix, so resolve the package from the device
# instead of assuming it.
PKG=$(adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2 | tr -d '\r')
echo "package: $PKG"
export PACKAGE="$PKG"
if ! python3 guard.py "جرّب تاني" 60; then
  echo "HARNESS FAILURE: dropping this run's frames"
  rm -f shots/*.png
  exit 2
fi
python3 driver-failhalf.py || echo "driver reported a problem"
adb exec-out screencap -p > shots/99-last.png || true
adb shell cmd connectivity airplane-mode disable || true
ls -l shots
