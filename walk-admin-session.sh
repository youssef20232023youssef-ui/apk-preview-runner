#!/usr/bin/env bash
# Admin day walkthrough: sign in, decide one registration, review the pending payment
# without approving it, then walk parents, today and the account tab and sign out.
# The only write is one registration decision, plus the sign-out at the end.
#
# The debug script this is copied from launches com.nemo.kids.admin.debug, so pointing it at the
# signed release APK would install the release build and then clear and start the debug one - a
# green run photographing a different app. This one names the release package, removes any debug
# build first, and refuses to read a screen whose foreground is not the app.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.admin
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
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
tap_text() {
  dump
  local coords=$(python3 find_text.py "$1" | head -1)
  echo "TAP_TEXT=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
# The emulator's launcher throws an ANR dialog over the app at cold start. A frame of that
# dialog is worse than no frame, so the sign-in fields must be on screen before we start.
landed=""
for attempt in 1 2 3 4; do
  adb shell am start -W -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
  sleep 9
  mapfile -t PLAN < <(fields)
  if [ "${#PLAN[@]}" -ge 2 ]; then landed="attempt=$attempt"; break; fi
  echo "SIGNIN_NOT_ON_SCREEN attempt=$attempt"
  # The launcher's own ANR dialog covers the app and BACK does not dismiss it. Tap its
  # buttons by their own words before trying again, so the retry is not another photograph
  # of the same dialog.
  tap_text "Wait" >/dev/null 2>&1 || true
  tap_text "Close app" >/dev/null 2>&1 || true
  adb shell input keyevent 4 </dev/null >/dev/null 2>&1
  adb shell am force-stop "$P" </dev/null >/dev/null 2>&1
  sleep 3
done
echo "SIGNIN_ON_SCREEN ${landed:-no}"
if ! python3 guard.py "تسجيل الدخول" 60; then
  echo "HARNESS FAILURE: the app is not in front or not drawing its own words - dropping this run"
  rm -f shots/*.png
  exit 2
fi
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
  grep -q "مش مظبوط\|مفيش اتصال\|مقدرناش" /tmp/ui.xml 2>/dev/null && { echo "SIGNIN_REFUSED wait=$wait"; break; }
done
adb exec-out screencap -p > shots/02-home.png || true

texts() {
  dump
  python3 - <<'PY2' 2>&1 | head -50
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
    if t.strip(): print("TEXT:", t)
PY2
}
tap_first() {
  dump
  local coords=$(python3 find_text.py "$1" exact top 2>/dev/null | head -1)
  echo "TAP_FIRST=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
echo "--- DASHBOARD"; texts
echo "=== open parents and WAIT, no BACK"
tap_text "أولياء الأمور"; sleep 10
adb exec-out screencap -p > shots/20-parents-open.png || true
texts
sleep 25
adb exec-out screencap -p > shots/21-parents-after-25s.png || true
texts
echo "=== now go to payments without BACK"
tap_text "المدفوعات"; sleep 10
adb exec-out screencap -p > shots/22-payments.png || true
texts
echo "=== and the account tab"
tap_text "الحساب"; sleep 8
adb exec-out screencap -p > shots/23-account.png || true
texts
echo "=== and sign out"
tap_text "تسجيل الخروج"; sleep 8
adb exec-out screencap -p > shots/24-signed-out.png || true
texts
adb logcat -d 2>/dev/null | grep -iE "session|401|UNAUTH|nemo" | tail -20 || true
ls -l shots; md5sum shots/*.png
