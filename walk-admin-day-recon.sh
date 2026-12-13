#!/usr/bin/env bash
# Admin, as an admin: sign in on the release build and walk the day's screens, photographing each
# one and printing what is on it. NOTHING IS DECIDED in this script - it only looks. The write
# steps run separately once the labels are known, so a blind tap cannot change staging data.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.admin

adb uninstall com.nemo.kids.admin.debug >/dev/null 2>&1 || true
adb install -r app.apk </dev/null >/dev/null 2>&1 || adb install app.apk </dev/null >/dev/null 2>&1
adb shell pm clear "$P" >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
adb root >/dev/null 2>&1 || true; sleep 2

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
texts() {
  python3 - <<'PY' 2>&1 | head -45
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY
}
fields() {
  dump
  python3 - <<'PY'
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
}
tap_text() {
  dump
  local coords=$(python3 find_text.py "$1" exact bottom 2>/dev/null | head -1)
  echo "TAP_TEXT=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
tap_prefix() {
  dump
  local coords=$(python3 find_text.py "$1" prefix top 2>/dev/null | head -1)
  echo "TAP_PREFIX=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}

landed=""
for attempt in 1 2 3 4; do
  adb shell am start -W -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
  sleep 9
  mapfile -t PLAN < <(fields)
  if [ "${#PLAN[@]}" -ge 2 ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  tap_text "Wait" >/dev/null 2>&1 || true
  adb shell am force-stop "$P" >/dev/null 2>&1 || true
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"
if ! python3 guard.py "تسجيل الدخول" 60; then echo "HARNESS FAILURE: not the app"; rm -f shots/*.png; exit 2; fi
adb exec-out screencap -p > shots/01-login.png || true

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
adb exec-out screencap -p > shots/02-dashboard.png || true
texts

echo "=== registrations"
tap_prefix "راجع التسجيلات"; sleep 9
adb exec-out screencap -p > shots/03-registrations.png || true
texts
adb shell input keyevent 4 >/dev/null 2>&1; sleep 4

echo "=== payments"
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/04-payments.png || true
texts
adb shell input keyevent 4 >/dev/null 2>&1; sleep 4

echo "=== parents"
tap_text "أولياء الأمور"; sleep 9
adb exec-out screencap -p > shots/05-parents.png || true
texts
adb shell input keyevent 4 >/dev/null 2>&1; sleep 4

echo "=== account"
tap_text "الحساب"; sleep 6
adb exec-out screencap -p > shots/06-account.png || true
texts
ls -l shots
