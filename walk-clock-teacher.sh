#!/usr/bin/env bash
# The clock proof. The same Teacher home is photographed twice: once with the emulator set to
# Cairo, once with it set to UTC. The screen prints the server's own clock («وقت السيرفر دلوقتي»),
# so a fix that follows the device makes the two frames disagree, and a fix that follows Cairo
# makes them identical. The device's own clock is UTC throughout; only the zone changes.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher

adb root >/dev/null 2>&1 || true
sleep 2

settz() {
  adb shell settings put global auto_time_zone 0 >/dev/null 2>&1 || true
  adb shell setprop persist.sys.timezone "$1" >/dev/null 2>&1 || true
  sleep 1
  echo "TZ now: $(adb shell getprop persist.sys.timezone | tr -d '\r')"
}

echo "=== pass 1: Cairo"
settz Africa/Cairo
echo "device date: $(adb shell date | tr -d '\r')"
bash walk-teacher-workday.sh
for f in shots/*.png; do mv "$f" "shots/cairo-$(basename "$f")"; done

echo "=== pass 2: UTC"
# The app does not keep its session across a force-stop, so each pass signs in again: the flow
# below is the one that has already proved this build end to end.
settz UTC
echo "device date: $(adb shell date | tr -d '\r')"
bash walk-teacher-workday.sh
for f in shots/*.png; do case "$f" in shots/cairo-*) ;; *) mv "$f" "shots/utc-$(basename "$f")";; esac; done

# A third pass in a zone far from Cairo. UTC is only two hours away and a fix that accidentally
# followed the device could still look plausible there; Los Angeles could not.
echo "=== pass 3: Los Angeles"
settz America/Los_Angeles
echo "device date: $(adb shell date | tr -d '\r')"
bash walk-teacher-workday.sh
for f in shots/*.png; do case "$f" in shots/cairo-*|shots/utc-*) ;; *) mv "$f" "shots/la-$(basename "$f")";; esac; done
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui.xml /tmp/ui-utc.xml >/dev/null 2>&1 || true
grep -o 'text="[^"]*"' /tmp/ui-utc.xml 2>/dev/null | head -40 || true
ls -l shots
