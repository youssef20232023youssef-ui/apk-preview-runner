#!/usr/bin/env bash
# Read-only: sign in, open the payments queue, and print every payment id in it. Decides nothing.
set -uo pipefail
adb wait-for-device </dev/null >/dev/null 2>&1 || true
mkdir -p shots
P=com.nemo.kids.admin.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
texts() {
  python3 - <<'PY2' 2>&1 | head -60
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY2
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
echo "FIELDS=${#PLAN[@]}"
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
dump
coords=$(python3 find_text.py "دخول" exact bottom | head -1)
[ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
for wait in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }
done
coords=$(python3 find_text.py "المدفوعات" exact bottom | head -1)
[ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
sleep 10
for scroll in 1 2 3 4 5; do
  dump
  texts | grep -E "TEXT: (PAY_|دفعة في الحالة)"
  adb shell input swipe 540 1500 540 900 250 </dev/null >/dev/null 2>&1
  sleep 2
done
adb exec-out screencap -p > shots/queue.png || true
echo "--- rejected filter"
coords=$(python3 find_text.py "مرفوضة" exact top | head -1)
[ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
sleep 9
for scroll in 1 2 3; do
  dump
  texts | grep -E "TEXT: (PAY_|دفعة في الحالة|مفيش)"
  adb shell input swipe 540 1500 540 900 250 </dev/null >/dev/null 2>&1
  sleep 2
done
adb exec-out screencap -p > shots/rejected.png || true
