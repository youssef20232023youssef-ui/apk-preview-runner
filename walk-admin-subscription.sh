#!/usr/bin/env bash
# Open the approved payment and photograph the subscription behind it.
# Read-only: this driver decides nothing.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.admin.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
tap_text() {
  dump
  local coords=$(python3 find_text.py "$1" exact bottom | head -1)
  echo "TAP_TEXT=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
tap_prefix() {
  dump
  local coords=$(python3 find_text.py "$1" prefix top | head -1)
  echo "TAP_PREFIX=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
fields() {
  dump
  cat > /tmp/fields.py <<'PY'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
out = []
for n in re.findall(r'<node[^>]*/?>', x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
    if 'EditText' in cls:
        out.append(((int(b.group(2)) + int(b.group(4))) // 2, (int(b.group(1)) + int(b.group(3))) // 2))
out.sort()
for y, x in out: print(x, y)
PY
  python3 /tmp/fields.py
}
landed=""
for attempt in 1 2 3 4; do
  adb shell am start -W -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
  sleep 9
  mapfile -t PLAN < <(fields)
  if [ "${#PLAN[@]}" -ge 2 ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  tap_text "Wait" >/dev/null 2>&1 || true
  tap_text "Close app" >/dev/null 2>&1 || true
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"
VALUES=("${NEMO_ADMIN_USER:-}" "${NEMO_ADMIN_PASS:-}")
i=0
for line in "${PLAN[@]}"; do
  [ -z "$line" ] && continue
  [ "$i" -ge 2 ] && break
  set -- $line
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 1
  adb shell input text "${VALUES[$i]}" </dev/null >/dev/null 2>&1; sleep 1
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 1
  i=$((i+1))
done
echo "FILLED=$i"
tap_text "دخول"
for wait in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }
done
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/01-queue-before.png || true
dump
python3 - <<'PY' 2>&1 | head -30
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY
tap_text "مقبولة"; sleep 8
adb exec-out screencap -p > shots/01-approved-queue.png || true
dump
python3 - <<'PY2' 2>&1 | head -25
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY2
tap_prefix "شوف الاشتراك"
sleep 9
adb exec-out screencap -p > shots/02-subscription.png || true
dump
python3 - <<'PY2' 2>&1 | head -25
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("SUB:", t)
PY2
ls -l shots
