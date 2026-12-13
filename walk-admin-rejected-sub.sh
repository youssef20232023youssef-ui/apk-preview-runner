#!/usr/bin/env bash
# After the rejection: the queue without the row, and the subscription behind it showing the
# rejected payment and its reason. Read-only.
set -uo pipefail
adb wait-for-device </dev/null >/dev/null 2>&1 || true
mkdir -p shots
P=com.nemo.kids.admin.debug
TARGET=PAY_AP2VTEZNGB
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
texts() {
  python3 - <<'PY2' 2>&1 | head -40
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY2
}
tap_text() {
  dump
  local coords=$(python3 find_text.py "$1" exact bottom | head -1)
  echo "TAP_TEXT=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
fields() {
  dump
  cat > /tmp/fields.py <<'PY3'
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
PY3
  python3 /tmp/fields.py
}
adb shell am start -W -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 10
mapfile -t PLAN < <(fields)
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
tap_text "دخول"
for wait in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }
done
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/01-pending-after.png || true
texts
echo "--- the rejected filter"
tap_text "مرفوضة"; sleep 9
adb exec-out screencap -p > shots/02-rejected.png || true
texts
echo "--- reach the subscription of $TARGET"
found=""
for step in $(seq 1 12); do
  dump
  if grep -q "$TARGET" /tmp/ui.xml; then
    sleep 2; dump
    found=$(python3 find_after.py "$TARGET" "شوف الاشتراك" | head -1)
    [ -n "$found" ] && { echo "SUB_BUTTON=$found step=$step"; break; }
  fi
  adb shell input swipe 540 1500 540 1100 250 </dev/null >/dev/null 2>&1
  sleep 2
done
if [ -n "$found" ]; then
  set -- $found
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  sleep 12
  adb exec-out screencap -p > shots/03-subscription.png || true
  texts
else
  echo "SUB_BUTTON_NOT_FOUND"
fi
ls -l shots
