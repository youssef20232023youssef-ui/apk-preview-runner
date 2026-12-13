#!/usr/bin/env bash
# Photograph the two states that matter on the owner's sign-in now that the code arrives by email:
# the request action in its waiting state, and the server's refusal of a wrong code.
#
# The username typed here is deliberately wrong. The server answers owner.requestCode identically
# whether or not the account exists (it omits expiresInMinutes instead of refusing), so this run
# proves the request path, the notice and the countdown without sending him mail and without
# spending one of his three codes an hour.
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
if tag is None:
    sys.exit(0)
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
        tag = bounds(n); break
if tag is None:
    print("MISSING"); sys.exit(0)
x1, y1, x2, y2 = tag
for n in nodes:
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' not in cls: continue
    b = bounds(n)
    if not b: continue
    cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    if x1 <= cx <= x2 and y1 <= cy <= y2:
        t = re.search(r'text="([^"]*)"', n)
        print(len(t.group(1)) if t else 0); sys.exit(0)
print("NO_INPUT")
PY
byid() { dump; python3 /tmp/byid.py "$1" | head -1; }
filled() { dump; python3 /tmp/fieldtext.py "$1" | head -1; }
tap_id() { local c=$(byid "$1"); echo "TAP_ID=$1 -> ${c:-none}"; [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; return 0; }
tap_text() { dump; local c=$(python3 find_text.py "$1" exact bottom | head -1); echo "TAP_TEXT=$1 -> ${c:-none}"; [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; return 0; }
kb_shown() { adb shell dumpsys input_method </dev/null 2>/dev/null | grep -m1 -o "mInputShown=[a-z]*" | cut -d= -f2; }
hide_kb() { if [ "$(kb_shown)" = "true" ]; then adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 2; echo "KEYBOARD_HIDDEN"; else echo "KEYBOARD_ALREADY_DOWN"; fi; return 0; }
type_verified() {
  local tag="$1" value="$2" n=1 got=""
  while [ "$n" -le 3 ]; do
    tap_id "$tag"; sleep 1
    adb shell input text "$value" </dev/null >/dev/null 2>&1; sleep 1
    got=$(filled "$tag"); echo "TRY_$tag attempt=$n holds=$got expected=${#value}"
    [ "$got" = "${#value}" ] && return 0
    hide_kb; n=$((n + 1))
  done
  echo "FIELD_$tag NOT_FILLED holds=$got"; return 0
}

landed=""
for attempt in 1 2 3; do
  tap_text "Wait" >/dev/null 2>&1 || true
  echo "LAUNCH attempt=$attempt: $(adb shell am start -W -n "$P/com.nemo.kids.owner.OwnerLoginActivity" </dev/null 2>&1 | tr '\n' ' ')"
  sleep 12
  echo "PIDOF attempt=$attempt = $(adb shell pidof "$P" </dev/null 2>/dev/null)"
  if [ -n "$(byid field-user)" ] && [ -n "$(byid field-code)" ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"
adb exec-out screencap -p > shots/01-signin.png

# A deliberately wrong username: no mail is sent, and the request path is still exercised.
type_verified field-user "owner.e2e"
hide_kb
tap_text "ابعت الكود على إيميلي"
sleep 9
adb exec-out screencap -p > shots/02-code-requested.png
echo "=== SCREEN AFTER REQUEST"
dump
python3 - <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for t in re.findall(r'text="([^"]+)"', x):
    print("TEXT:", t)
PY

# Now a wrong password and a wrong code, to photograph the server's refusal.
type_verified field-pass "wrongpass1"
hide_kb
type_verified field-code "123456"
hide_kb
tap_text "تسجيل الدخول"
sleep 10
adb exec-out screencap -p > shots/03-refused.png
echo "=== LOGCAT"
adb logcat -d -s NemoOwner </dev/null 2>/dev/null | tail -12
echo "=== FINAL SCREEN TEXT"
dump
python3 - <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for t in re.findall(r'text="([^"]+)"', x):
    print("TEXT:", t)
PY
echo "=== DONE"
