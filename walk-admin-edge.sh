#!/usr/bin/env bash
# The possibilities, read-only: a search that matches nothing, one that matches many, and the
# app with no network. Nothing is decided and no row is touched.
set -uo pipefail
adb wait-for-device </dev/null >/dev/null 2>&1 || true
mkdir -p shots
P=com.nemo.kids.admin.debug
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
texts() {
  python3 - <<'PY2' 2>&1 | head -30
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
echo "--- parents, search that matches nothing"
tap_text "أولياء الأمور"; sleep 9
adb exec-out screencap -p > shots/01-parents.png || true
mapfile -t F < <(fields)
if [ "${#F[@]}" -ge 1 ]; then
  set -- ${F[0]}
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 1
  adb shell input text "zzzzqqq" </dev/null >/dev/null 2>&1; sleep 6
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3
  adb exec-out screencap -p > shots/02-no-match.png || true
  texts
  echo "--- clear the search"
  set -- ${F[0]}
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 1
  for k in 1 2 3 4 5 6 7 8; do adb shell input keyevent 67 </dev/null >/dev/null 2>&1; done
  sleep 6
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3
  adb exec-out screencap -p > shots/03-all.png || true
  texts
fi
echo "--- no network"
adb shell svc wifi disable </dev/null >/dev/null 2>&1 || true
adb shell svc data disable </dev/null >/dev/null 2>&1 || true
adb shell settings put global airplane_mode_on 1 </dev/null >/dev/null 2>&1 || true
adb shell am broadcast -a android.intent.action.AIRPLANE_MODE </dev/null >/dev/null 2>&1 || true
sleep 3
tap_text "المدفوعات"; sleep 8
adb exec-out screencap -p > shots/04-offline-payments.png || true
texts
adb shell settings put global airplane_mode_on 0 </dev/null >/dev/null 2>&1 || true
adb shell am broadcast -a android.intent.action.AIRPLANE_MODE </dev/null >/dev/null 2>&1 || true
adb shell svc wifi enable </dev/null >/dev/null 2>&1 || true
ls -l shots
