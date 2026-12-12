#!/usr/bin/env bash
# Reject one named payment and photograph the whole chain. Only PAY_AP2VTEZNGB is decided.
set -uo pipefail
# Preflight: wait for the device to finish booting, and clear any dialog the launcher left
# over the screen before the first screenshot. A frame of "Pixel Launcher isn't responding" is
# worse than no frame.
adb wait-for-device </dev/null >/dev/null 2>&1 || true
for i in $(seq 1 30); do
  boot=$(adb shell getprop sys.boot_completed </dev/null 2>/dev/null | tr -d '\r')
  [ "$boot" = "1" ] && break
  sleep 2
done
sleep 3
adb shell am force-stop com.google.android.apps.nexuslauncher </dev/null >/dev/null 2>&1 || true
mkdir -p shots
P=com.nemo.kids.admin.debug
TARGET=PAY_AP2VTEZNGB
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true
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
tap_prefix() {
  dump
  local coords=$(python3 find_text.py "$1" prefix top | head -1)
  echo "TAP_PREFIX=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
tap_under() {
  dump
  local coords=$(python3 find_after.py "$1" "$2" | head -1)
  echo "TAP_UNDER=$1/$2 -> ${coords:-none}"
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
tap_text "دخول"
for wait in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }
done
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/01-queue.png || true
echo "--- find $TARGET and reach its action"
# The card is taller than the screen, so the id and its buttons are never visible at once.
# Scroll in small steps and remember that the id was seen: the first رفض that appears while the
# id was seen in the last two dumps belongs to that card, because cards are drawn in order.
found=""
seen=0
for step in $(seq 1 14); do
  dump
  if grep -q "$TARGET" /tmp/ui.xml; then seen=2; else [ "$seen" -gt 0 ] && seen=$((seen-1)); fi
  if [ "$seen" -gt 0 ]; then
    coords=$(python3 find_text.py "رفض" exact top | head -1)
    if [ -n "$coords" ]; then
      found="$coords"
      echo "REACHED $TARGET action at $coords step=$step"
      break
    fi
  fi
  echo "SCROLL step=$step seen=$seen"
  adb shell input swipe 540 1500 540 1150 250 </dev/null >/dev/null 2>&1
  sleep 2
done
adb exec-out screencap -p > shots/02-target-card.png || true
if [ -n "$found" ]; then
  set -- $found
  adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
else
  echo "TARGET_ACTION_UNREACHABLE"
fi
sleep 5
adb exec-out screencap -p > shots/03-reject-no-reason.png || true
# Identity is read off the screen that will perform the action, and compared before any reason is
# chosen. A guard that has never fired is not a guard, so MISMATCH_TEST=1 makes the comparison
# deliberately fail and proves the driver stops.
dump
SEEN=$(python3 - <<'PY3'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1].strip()
    if t.startswith('PAY_'):
        print(t)
        break
PY3
)
EXPECT="${MISMATCH_TEST:+PAY_DELIBERATELY_WRONG}"
EXPECT="${EXPECT:-$TARGET}"
source ./lib-driver.sh
if ! assert_identity "$EXPECT" "$SEEN"; then
  adb exec-out screencap -p > shots/03b-identity-abort.png || true
  echo "ABORTED_BEFORE_ANY_TAP expected=$EXPECT seen=$SEEN"
  exit 3
fi
texts
tap_text "المبلغ غلط"; sleep 3
adb exec-out screencap -p > shots/04-reason-chosen.png || true
texts
tap_text "تأكيد الرفض"; sleep 9
adb exec-out screencap -p > shots/05-after-reject.png || true
texts
echo "--- the rejected payment and its subscription"
tap_text "مرفوضة"; sleep 9
adb exec-out screencap -p > shots/06-rejected-filter.png || true
texts
tap_under "$TARGET" "شوف الاشتراك"
sleep 10
adb exec-out screencap -p > shots/07-subscription.png || true
texts
ls -l shots
