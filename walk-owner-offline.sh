#!/usr/bin/env bash
# The two sign-in states a person reaches with a bad connection: the request in flight, and the
# sentence when it cannot reach the server. Both are reached by taking the network away, not by
# pretending: airplane mode on, ask for the code, photograph while it waits, then photograph
# what the app says when the request times out.
set -uo pipefail
mkdir -p shots
P="${PACKAGE:-com.nemo.kids.owner}"

adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb logcat -c </dev/null >/dev/null 2>&1 || true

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
        tag = bounds(n); break
if tag is None: sys.exit(0)
x1, y1, x2, y2 = tag
for n in nodes:
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' not in cls: continue
    b = bounds(n)
    if not b: continue
    cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    if x1 <= cx <= x2 and y1 <= cy <= y2:
        print(cx, cy); sys.exit(0)
print((x1 + x2) // 2, (y1 + y2) // 2)
PY
byid() { dump; python3 /tmp/byid.py "$1" | head -1; }
tap_id() { local c=$(byid "$1"); echo "TAP_ID=$1 -> ${c:-none}"; [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; return 0; }
tap_text() { dump; local c=$(python3 find_text.py "$1" exact bottom | head -1); echo "TAP_TEXT=$1 -> ${c:-none}"; [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; return 0; }
kb_shown() { adb shell dumpsys input_method </dev/null 2>/dev/null | grep -m1 -o "mInputShown=[a-z]*" | cut -d= -f2; }
hide_kb() { if [ "$(kb_shown)" = "true" ]; then adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 2; echo "KEYBOARD_HIDDEN"; else echo "KEYBOARD_ALREADY_DOWN"; fi; return 0; }
texts() {
  dump
  python3 - <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for t in re.findall(r'text="([^"]+)"', x):
    print("TEXT:", t)
PY
}

landed=""
for attempt in 1 2 3; do
  tap_text "Wait" >/dev/null 2>&1 || true
  echo "LAUNCH attempt=$attempt: $(adb shell am start -W -n "$P/com.nemo.kids.owner.OwnerLoginActivity" </dev/null 2>&1 | tr '\n' ' ')"
  sleep 12
  # The launcher on this emulator throws its own "isn't responding" dialog over the app; it is
  # dismissed by its own button, never with BACK, and only then is the screen read.
  tap_text "Wait" >/dev/null 2>&1 || true
  sleep 2
  if [ -n "$(byid field-user)" ] && [ -n "$(byid field-code)" ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"

tap_id field-user; sleep 1
adb shell input text "owner.e2e" </dev/null >/dev/null 2>&1; sleep 1
hide_kb

echo "=== NETWORK OFF"
adb shell cmd connectivity airplane-mode enable </dev/null 2>&1 | tail -1
adb shell svc wifi disable </dev/null >/dev/null 2>&1 || true
adb shell svc data disable </dev/null >/dev/null 2>&1 || true
sleep 3

tap_text "ابعت الكود على إيميلي"
sleep 3
adb exec-out screencap -p > shots/01-requesting.png
echo "=== IN FLIGHT"
texts
sleep 26
adb exec-out screencap -p > shots/02-offline.png
echo "=== AFTER TIMEOUT"
texts
echo "=== LOGCAT"
adb logcat -d -s NemoOwner </dev/null 2>/dev/null | tail -8

echo "=== NETWORK BACK"
adb shell cmd connectivity airplane-mode disable </dev/null >/dev/null 2>&1 || true
adb shell svc wifi enable </dev/null >/dev/null 2>&1 || true
echo "=== DONE"
