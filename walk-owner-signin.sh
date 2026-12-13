#!/usr/bin/env bash
# Photograph the owner's sign-in and prove it posts to owner.login.
#
# No owner credential exists that an agent may use: owner.login wants the authenticator code and
# only Youssef has the secret. So this driver fills the three fields with deliberately wrong
# values, taps the one action, and photographs what the server answered. A sentence only the
# server can produce ("the username, the password or the code is wrong") is proof that the three
# fields reached owner.login and came back refused, not that the app refused its own form.
#
# Fields are addressed by testTag, which the form root exposes as resource-ids, and the tap lands
# on the text input inside that tagged box rather than on the tag's centre: the six-digit field is
# a row of boxes whose centre is not always the input. Nothing here depends on a field's position
# or on whether it looks empty, and the driver prints what each field holds after typing so the
# frame can be read against what was actually typed.
set -uo pipefail
mkdir -p shots
# The package comes from the workflow, never from this file. Hardcoding the debug package here
# is what made four release-APK runs report "the app never came to the front": the driver was
# launching com.nemo.kids.owner.debug while the release APK installed com.nemo.kids.owner, and
# am start answered "Activity class does not exist" into a log nobody read.
P="${PACKAGE:-com.nemo.kids.owner}"

adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb logcat -c </dev/null >/dev/null 2>&1 || true

# A dump that fails used to leave the previous file in place, so the driver read the launcher's
# tree while the app was on screen and reported every field missing. The file is now removed
# first and a failure is printed with what uiautomator said, so the next run can tell a dead app
# from a failed dump.
dump() {
  adb shell rm -f /sdcard/ui.xml </dev/null >/dev/null 2>&1
  local out=$(adb shell uiautomator dump /sdcard/ui.xml </dev/null 2>&1 | tr '\n' ' ')
  rm -f /tmp/ui.xml
  adb pull /sdcard/ui.xml /tmp/ui.xml </dev/null >/dev/null 2>&1
  if [ ! -s /tmp/ui.xml ]; then echo "DUMP_FAILED: ${out:-no output}"; fi
}

cat > /tmp/byid.py <<'PY'
import re, sys
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
def bounds(n):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    return (int(b.group(1)), int(b.group(2)), int(b.group(3)), int(b.group(4))) if b else None
want = sys.argv[1]
tag = None
for n in nodes:
    rid = re.search(r'resource-id="([^"]*)"', n)
    if rid and rid.group(1) == want:
        tag = bounds(n)
        break
if tag is None:
    sys.exit(0)
x1, y1, x2, y2 = tag
# The input inside the tagged box: an EditText whose centre falls inside the tag's bounds.
for n in nodes:
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' not in cls:
        continue
    b = bounds(n)
    if not b:
        continue
    cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    if x1 <= cx <= x2 and y1 <= cy <= y2:
        print(cx, cy)
        sys.exit(0)
# No inner input found: the tag's own centre.
print((x1 + x2) // 2, (y1 + y2) // 2)
PY

cat > /tmp/fieldtext.py <<'PY'
import re, sys
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
def bounds(n):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    return (int(b.group(1)), int(b.group(2)), int(b.group(3)), int(b.group(4))) if b else None
want = sys.argv[1]
tag = None
for n in nodes:
    rid = re.search(r'resource-id="([^"]*)"', n)
    if rid and rid.group(1) == want:
        tag = bounds(n)
        break
if tag is None:
    print("MISSING")
    sys.exit(0)
x1, y1, x2, y2 = tag
for n in nodes:
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' not in cls:
        continue
    b = bounds(n)
    if not b:
        continue
    cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    if x1 <= cx <= x2 and y1 <= cy <= y2:
        t = re.search(r'text="([^"]*)"', n)
        print(len(t.group(1)) if t else 0)
        sys.exit(0)
print("NO_INPUT")
PY

byid() { dump; python3 /tmp/byid.py "$1" | head -1; }
filled() { dump; python3 /tmp/fieldtext.py "$1" | head -1; }
tap_id() {
  local c=$(byid "$1")
  echo "TAP_ID=$1 -> ${c:-none}"
  [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  return 0
}
tap_text() {
  dump
  local c=$(python3 find_text.py "$1" exact bottom | head -1)
  echo "TAP_TEXT=$1 -> ${c:-none}"
  [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  return 0
}
# Type into one field by tag and prove the value landed in that field before moving on.
type_into() {
  local tag="$1" value="$2"
  tap_id "$tag"
  sleep 1
  adb shell input text "$value" </dev/null >/dev/null 2>&1
  sleep 1
  local got=$(filled "$tag")
  echo "FIELD_$tag holds=$got expected=${#value}"
  return 0
}

# The keyboard state is read, never assumed: BACK pressed when no keyboard is up leaves the
# screen, which cost three runs tonight. mInputShown is what the input method reports.
kb_shown() { adb shell dumpsys input_method </dev/null 2>/dev/null | grep -m1 -o "mInputShown=[a-z]*" | cut -d= -f2; }
hide_kb() {
  if [ "$(kb_shown)" = "true" ]; then
    adb shell input keyevent 4 </dev/null >/dev/null 2>&1
    sleep 2
    echo "KEYBOARD_HIDDEN now=$(kb_shown)"
  else
    echo "KEYBOARD_ALREADY_DOWN"
  fi
  return 0
}
# Type into one field by tag, re-aiming until the field itself holds the value.
type_verified() {
  local tag="$1" value="$2" n=1 got=""
  while [ "$n" -le 3 ]; do
    tap_id "$tag"
    sleep 1
    adb shell input text "$value" </dev/null >/dev/null 2>&1
    sleep 1
    got=$(filled "$tag")
    echo "TRY_$tag attempt=$n holds=$got expected=${#value}"
    [ "$got" = "${#value}" ] && return 0
    hide_kb
    n=$((n + 1))
  done
  echo "FIELD_$tag NOT_FILLED holds=$got"
  return 0
}

landed=""
# The first frame of a Compose screen takes about four seconds on this emulator, and the
# launcher sometimes throws its own "isn't responding" dialog over the app. Both are read, not
# guessed: dismiss the dialog by its own button, then wait for the field, and only force-stop
# when three attempts have each failed with the app not resumed.
for attempt in 1 2 3; do
  tap_text "Wait" >/dev/null 2>&1 || true
  # Print what the launch said and check the process is alive before looking for a field: an
  # app that never started and an app that started without tags look identical in a dump.
  echo "LAUNCH attempt=$attempt: $(adb shell am start -W -n "$P/com.nemo.kids.owner.OwnerLoginActivity" </dev/null 2>&1 | tr '\n' ' ')"
  sleep 12
  echo "PIDOF attempt=$attempt = $(adb shell pidof "$P" </dev/null 2>/dev/null)"
  echo "RESUMED attempt=$attempt = $(adb shell dumpsys activity activities </dev/null 2>/dev/null | grep -m1 -E 'topResumedActivity')"
  adb exec-out screencap -p > "shots/00-launched-$attempt.png"
  if [ -n "$(byid field-user)" ] && [ -n "$(byid field-code)" ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  tap_text "Wait" >/dev/null 2>&1 || true
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
  sleep 3
done
# Before any frame counts, prove the app is the thing in front and drawing its own words. Two
# owner runs tonight were lost to the Pixel Launcher's "isn't responding" dialog sitting over the
# app; its buttons were read as if they were ours. The guard checks the focused package and the
# marker text, and refuses the run rather than photographing a launcher.
if ! python3 guard.py "تسجيل الدخول" 60; then
  echo "HARNESS FAILURE: app not in front or not drawing its own words - dropping this run's frames"
  rm -f shots/*.png
  exit 2
fi

echo "SIGNIN_ON_SCREEN ${landed:-no}"
adb exec-out screencap -p > shots/01-signin.png

type_verified field-user "owner.e2e"
hide_kb
type_verified field-pass "wrongpass1"
hide_kb
dump
type_verified field-code "000000"
hide_kb
adb exec-out screencap -p > shots/02-signin-filled.png
echo "BEFORE_TAP user=$(filled field-user) pass=$(filled field-pass) code=$(filled field-code)"

tap_text "تسجيل الدخول"
sleep 12
adb exec-out screencap -p > shots/03-signin-refused.png

echo "=== LOGCAT"
adb logcat -d -s NemoOwner </dev/null 2>/dev/null | tail -20
echo "=== SCREEN TEXT"
dump
python3 - <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for t in re.findall(r'text="([^"]+)"', x):
    print("TEXT:", t)
PY
echo "=== DONE"
