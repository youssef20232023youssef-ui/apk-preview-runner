#!/usr/bin/env bash
# Reject PAY_AP2VTEZNGB, addressed by the action's own description, with an identity check on the
# destination screen before any tap that changes state.
set -uo pipefail
adb wait-for-device </dev/null >/dev/null 2>&1 || true
for i in $(seq 1 30); do
  boot=$(adb shell getprop sys.boot_completed </dev/null 2>/dev/null | tr -d '\r')
  [ "$boot" = "1" ] && break
  sleep 2
done
mkdir -p shots
P=com.nemo.kids.admin.debug
TARGET="${TARGET_ID:-}"
adb install -r app.apk </dev/null || adb install app.apk </dev/null
adb shell pm clear "$P" </dev/null >/dev/null 2>&1 || true
dump() { adb shell rm -f /sdcard/ui.xml >/dev/null 2>&1; adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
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
tap_desc() {
  dump
  local coords=$(python3 find_desc.py "$1" | head -1)
  echo "TAP_DESC=$1 -> ${coords:-none}"
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
scroll_to_desc() {
  local want="$1"
  for step in $(seq 1 12); do
    local coords=$(python3 find_desc.py "$want" | head -1)
    if [ -n "$coords" ]; then echo "DESC_FOUND step=$step at $coords"; echo "$coords"; return 0; fi
    adb shell input swipe 540 1500 540 1100 250 </dev/null >/dev/null 2>&1
    sleep 2
    dump
  done
  echo "DESC_NOT_FOUND $want"
  return 1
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
tap_text "دخول"
for wait in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_LANDED wait=$wait"; break; }
done
tap_text "المدفوعات"; sleep 9
adb exec-out screencap -p > shots/01-queue.png || true
# Pick the row off the screen: the first pending id that is not the parent's claim and not a
# row already spent tonight. Nothing is tapped until the id is read and confirmed.
if [ -z "$TARGET" ]; then
  dump
  TARGET=$(python3 - <<'PY4'
import re
x = open('/tmp/ui.xml', encoding='utf-8').read()
seen = []
for n in re.findall(r'<node[^>]*/?>', x):
    t = (re.search(r'text="([^"]*)"', n) or [None, ''])[1].strip()
    if t.startswith('PAY_') and t not in seen:
        seen.append(t)
skip = {'PAY_JEZVNU4X7B', 'PAY_TRJC2EG2MJ', 'PAY_A4BUMN7E2Z', 'PAY_AP2VTEZNGB'}
pick = [p for p in seen if p not in skip]
print(pick[0] if pick else '')
PY4
)
  echo "PICKED=$TARGET"
  if [ -z "$TARGET" ]; then
    echo "NO_FRESH_PENDING_ROW"
    adb exec-out screencap -p > shots/00-no-fresh-row.png || true
    exit 4
  fi
fi
coords=$(scroll_to_desc "رفض الدفعة $TARGET")
if [ -z "$coords" ]; then echo "ABORT_NO_ACTION"; exit 3; fi
# A Compose list keeps moving after a swipe, so coordinates read mid-fling are stale by the time
# the tap lands. Let it settle, read again, and only then tap - and confirm the destination
# opened before doing anything else.
sleep 3
dump
coords=$(python3 find_desc.py "رفض الدفعة $TARGET" | head -1)
echo "SETTLED_ACTION=$coords"
if [ -z "$coords" ]; then echo "ABORT_ACTION_MOVED"; exit 3; fi
set -- $coords
adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
sleep 6
dump
if ! grep -q "رفض الدفعة" /tmp/ui.xml; then
  echo "REJECT_SCREEN_DID_NOT_OPEN retrying once"
  coords=$(python3 find_desc.py "رفض الدفعة $TARGET" | head -1)
  [ -n "$coords" ] && set -- $coords && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  sleep 6
  dump
  grep -q "رفض الدفعة" /tmp/ui.xml || { echo "ABORT_NO_REJECT_SCREEN"; adb exec-out screencap -p > shots/02b-no-screen.png || true; exit 3; }
fi
adb exec-out screencap -p > shots/02-reject-no-reason.png || true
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
source ./lib-driver.sh
if ! assert_identity "$TARGET" "$SEEN"; then
  adb exec-out screencap -p > shots/02b-identity-abort.png || true
  echo "ABORTED_BEFORE_ANY_TAP expected=$TARGET seen=$SEEN"
  exit 3
fi
tap_text "المبلغ غلط"; sleep 3
adb exec-out screencap -p > shots/03-reason-chosen.png || true
# The second admin, with the network fine: decide the same row through the API while this
# screen is open. The confirm below must then be refused for the true reason.
python3 decide_row.py "$TARGET" 2>&1 | tee /tmp/decide.txt || true
sleep 4
adb exec-out screencap -p > shots/03b-decided-underneath.png || true
if [ "${FAIL_PROOF:-0}" = "1" ]; then
  # Cut the network after the reason is chosen, so the confirm has to fail. Nothing reaches the
  # server and the screen must say why instead of closing.
  adb shell svc wifi disable </dev/null >/dev/null 2>&1 || true
  adb shell settings put global airplane_mode_on 1 </dev/null >/dev/null 2>&1 || true
  adb shell am broadcast -a android.intent.action.AIRPLANE_MODE </dev/null >/dev/null 2>&1 || true
  # The radio toggles above do not always take on an emulator, and a confirm that quietly
  # succeeds proves nothing. A dead proxy makes every request from the app fail at the socket,
  # and it is undone below.
  adb shell settings put global http_proxy 127.0.0.1:9 </dev/null >/dev/null 2>&1 || true
  sleep 4
fi
adb logcat -c </dev/null >/dev/null 2>&1 || true
tap_text "تأكيد الرفض"; sleep 6
adb exec-out screencap -p > shots/04a-six-seconds.png || true
sleep 8
adb exec-out screencap -p > shots/04-after-reject.png || true
# What the app did, not what it drew: the lines around the request.
adb logcat -d -v brief </dev/null 2>/dev/null | grep -iE "nemo|okhttp|http|Exception|FATAL|AndroidRuntime" | tail -80 || true
texts
if [ "${FAIL_PROOF:-0}" = "1" ]; then
  adb shell settings put global airplane_mode_on 0 </dev/null >/dev/null 2>&1 || true
  adb shell am broadcast -a android.intent.action.AIRPLANE_MODE </dev/null >/dev/null 2>&1 || true
  adb shell svc wifi enable </dev/null >/dev/null 2>&1 || true
  adb shell settings put global http_proxy :0 </dev/null >/dev/null 2>&1 || true
  echo "FAIL_PROOF_DONE"
  exit 0
fi
adb exec-out screencap -p > shots/04-after-reject.png || true
texts
adb exec-out screencap -p > shots/05-queue-after.png || true
ls -l shots
