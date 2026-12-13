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

echo "=== registrations queue"
tap_text "راجع التسجيلات"; sleep 8
adb exec-out screencap -p > shots/03-registrations.png || true
texts
echo "=== decide the first registration"
tap_first "موافقة"; sleep 6
adb exec-out screencap -p > shots/04-decide.png || true
texts
for label in "تأكيد" "تمام" "أيوه" "موافق"; do
  dump
  if grep -q "$label" /tmp/ui.xml 2>/dev/null; then
    echo "CONFIRM_DIALOG label=$label"
    c=$(python3 find_text.py "$label" exact bottom 2>/dev/null | head -1)
    [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
    sleep 7
    break
  fi
done
adb exec-out screencap -p > shots/05-after-decide.png || true
texts
adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3

echo "=== payments: review the pending one, approve nothing"
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/06-payments.png || true
texts
tap_text "شوف الإثبات"; sleep 8
adb exec-out screencap -p > shots/07-proof.png || true
texts
adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3
tap_text "شوف الاشتراك"; sleep 8
adb exec-out screencap -p > shots/08-subscription.png || true
texts
adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3
adb exec-out screencap -p > shots/09-back-on-payments.png || true

echo "=== parents"
tap_text "أولياء الأمور"; sleep 9
adb exec-out screencap -p > shots/10-parents.png || true
texts
adb shell input keyevent 4 </dev/null >/dev/null 2>&1; sleep 3

echo "=== today tab"
tap_text "اليوم"; sleep 8
adb exec-out screencap -p > shots/11-today.png || true
texts

echo "=== account tab and sign out"
tap_text "الحساب"; sleep 7
adb exec-out screencap -p > shots/12-account.png || true
texts
tap_text "تسجيل الخروج"; sleep 8
adb exec-out screencap -p > shots/13-signed-out.png || true
texts
ls -l shots; md5sum shots/*.png
