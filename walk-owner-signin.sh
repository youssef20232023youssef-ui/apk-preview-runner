#!/usr/bin/env bash
# Photograph the owner's sign-in and prove it posts to owner.login.
#
# No owner credential exists that an agent may use: owner.login wants the authenticator code and
# only Youssef has the secret. So this driver fills the three fields with deliberately wrong
# values, taps the one action, and photographs what the server answered. A sentence that only the
# server can produce ("the username, the password or the code is wrong") is proof that the three
# fields reached owner.login and came back refused, not that the app refused its own form.
#
# Fields are addressed by testTag, which the form root exposes as resource-ids: no tap here
# depends on where a field happens to sit or on whether it looks empty.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.owner.debug

adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb logcat -c </dev/null >/dev/null 2>&1 || true

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }

cat > /tmp/byid.py <<'PY'
import re, sys
x = open('/tmp/ui.xml', encoding='utf-8').read()
want = sys.argv[1]
for n in re.findall(r'<node[^>]*/?>', x):
    rid = re.search(r'resource-id="([^"]*)"', n)
    if not rid or rid.group(1) != want:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    print((int(b.group(1)) + int(b.group(3))) // 2, (int(b.group(2)) + int(b.group(4))) // 2)
    break
PY

byid() { dump; python3 /tmp/byid.py "$1" | head -1; }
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

landed=""
for attempt in 1 2 3; do
  adb shell am start -W -n "$P/com.nemo.kids.owner.OwnerLoginActivity" </dev/null >/dev/null 2>&1 || true
  sleep 9
  if [ -n "$(byid field-user)" ] && [ -n "$(byid field-code)" ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  tap_text "Wait" >/dev/null 2>&1 || true
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"
echo "FIELDS_FOUND user=$(byid field-user | wc -w) pass=$(byid field-pass | wc -w) code=$(byid field-code | wc -w)"
adb exec-out screencap -p > shots/01-signin.png

tap_id field-user; sleep 1
adb shell input text "owner.e2e" </dev/null >/dev/null 2>&1; sleep 1
tap_id field-pass; sleep 1
adb shell input text "wrongpass1" </dev/null >/dev/null 2>&1; sleep 1
tap_id field-code; sleep 1
adb shell input text "000000" </dev/null >/dev/null 2>&1; sleep 2
# The keyboard is up because a field was just typed into; BACK here only closes the keyboard.
adb shell input keyevent 4 </dev/null >/dev/null 2>&1
sleep 2
adb exec-out screencap -p > shots/02-signin-filled.png

tap_text "تسجيل الدخول"
sleep 10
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
