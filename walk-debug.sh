#!/usr/bin/env bash
# Generic debug-APK walker for the emulator harness.
#
# Installs whatever APK is at ./app.apk, launches it, waits for the first frame, and
# saves a screenshot. Then runs the steps passed in STEPS and screenshots on demand.
# No login, no app-specific knowledge: any package works.
#
# Inputs (env):
#   PACKAGE   package name to launch, required
#   NEMO_ACTIVITY  explicit activity (pkg/.Activity); resolved from the package if empty
#   STEPS     ';'-separated steps, in order:
#               wait:3            sleep 3 seconds
#               tap:540,2200      tap at x,y
#               swipe:x1,y1,x2,y2[,ms]
#               text:hello        type text
#               key:4             keyevent (4 = back, 3 = home)
#               shot:name         screenshot to shots/NN-name.png
#
# Always writes shots/00-launch.png, shots/99-last.png, shots/logcat.txt,
# shots/install.txt, shots/launch.txt, and prints a crash verdict.
set -uo pipefail
mkdir -p shots

PKG=${PACKAGE:?PACKAGE is required}
ACT=${NEMO_ACTIVITY:-}
STEPS=${STEPS:-}

echo "== device"
adb shell getprop ro.product.model | tr -d '\r'
adb shell getprop ro.build.version.release | tr -d '\r'
adb shell wm size | tr -d '\r'

echo "== install"
adb install -r -g app.apk 2>&1 | tee shots/install.txt
if adb shell pm list packages | tr -d '\r' | grep -qx "package:$PKG"; then
  echo "installed: yes"
else
  echo "installed: NO"
fi

if [ -z "$ACT" ]; then
  ACT=$(adb shell cmd package resolve-activity --brief "$PKG" | tr -d '\r' | tail -1)
fi
echo "activity: $ACT"

echo "== launch"
adb shell am start -W -n "$ACT" 2>&1 | tee shots/launch.txt

echo "== first frame"
FOCUSED=""
for i in $(seq 1 25); do
  FOCUS=$(adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | head -1 | tr -d '\r')
  case "$FOCUS" in
    *"$PKG"*) FOCUSED="$FOCUS"; echo "focused after ${i}s: $FOCUS"; break;;
  esac
  sleep 1
done
[ -z "$FOCUSED" ] && echo "NOT FOCUSED after 25s: ${FOCUS:-no window line}"
sleep 3
adb exec-out screencap -p > shots/00-launch.png

echo "== steps"
i=1
IFS=';' read -ra CMDS <<< "$STEPS"
for raw in "${CMDS[@]}"; do
  cmd=$(echo "$raw" | sed 's/^ *//; s/ *$//')
  [ -z "$cmd" ] && continue
  kind=${cmd%%:*}
  arg=${cmd#*:}
  [ "$kind" = "$cmd" ] && arg=""
  echo "-- $kind $arg"
  case "$kind" in
    wait) sleep "${arg:-2}";;
    tap) adb shell input tap ${arg/,/ }; sleep 2;;
    swipe) IFS=',' read -r x1 y1 x2 y2 ms <<< "$arg"; adb shell input swipe "$x1" "$y1" "$x2" "$y2" "${ms:-300}"; sleep 2;;
    text) adb shell input text "$arg"; sleep 1;;
    key) adb shell input keyevent "${arg:-4}"; sleep 2;;
    shot) adb exec-out screencap -p > "shots/$(printf '%02d' "$i")-${arg:-step}.png"; i=$((i+1));;
    *) echo "unknown step: $cmd";;
  esac
done

adb exec-out screencap -p > shots/99-last.png
adb logcat -d -v time > shots/logcat.txt || true

echo "== verdict"
if grep -q "FATAL EXCEPTION" shots/logcat.txt; then
  echo "CRASH: fatal exception in logcat"
  grep -n "FATAL EXCEPTION" -A 20 shots/logcat.txt | head -50
else
  echo "no fatal exception in logcat"
fi
grep -E "ANR in |Force finishing|Unable to start activity|Error:" shots/logcat.txt | tail -8 || true
echo "== shots"
ls -l shots
