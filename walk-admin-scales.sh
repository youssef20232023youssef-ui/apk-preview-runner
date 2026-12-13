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
TARGET="${TARGET_ID:-PAY_AP2VTEZNGB}"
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
shot() { adb exec-out screencap -p > "shots/$1" || true; }
# 1.8, the stress case: the dashboard first, because its figures panel is where the labels collided.
adb shell wm size 720x1280 </dev/null >/dev/null 2>&1 || true
adb shell wm density 320 </dev/null >/dev/null 2>&1 || true
adb shell settings put system font_scale 1.8 </dev/null >/dev/null 2>&1 || true
adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
sleep 2
adb shell am start -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 6
for wait in 1 2 3 4 5 6; do sleep 5; dump; grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_18 wait=$wait"; break; }; done
shot 01-dashboard-18.png
# to the end of the scroll, to answer whether the card was cut by the bar or simply below it
adb shell input swipe 360 1000 360 300 300 </dev/null >/dev/null 2>&1 || true
sleep 2
adb shell input swipe 360 1000 360 300 300 </dev/null >/dev/null 2>&1 || true
sleep 3
shot 02-dashboard-18-end.png
tap_desc "أولياء الأمور" || tap_text "أولياء الأمور"; sleep 8
shot 03-parents-18.png
# 1.3, a real large-font setting, where the labels fit
adb shell settings put system font_scale 1.3 </dev/null >/dev/null 2>&1 || true
adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
sleep 2
adb shell am start -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 6
for wait in 1 2 3 4 5 6; do sleep 5; dump; grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_13 wait=$wait"; break; }; done
tap_desc "أولياء الأمور" || tap_text "أولياء الأمور"; sleep 8
shot 04-parents-13.png
# normal
adb shell wm size reset </dev/null >/dev/null 2>&1 || true
adb shell wm density reset </dev/null >/dev/null 2>&1 || true
adb shell settings put system font_scale 1.0 </dev/null >/dev/null 2>&1 || true
adb shell am force-stop "$P" </dev/null >/dev/null 2>&1 || true
sleep 2
adb shell am start -n "$P/com.nemo.kids.admin.AdminLoginActivity" </dev/null >/dev/null 2>&1 || true
sleep 6
for wait in 1 2 3 4 5 6; do sleep 5; dump; grep -q "مستني قرار" /tmp/ui.xml 2>/dev/null && { echo "HOME_NORMAL wait=$wait"; break; }; done
tap_desc "أولياء الأمور" || tap_text "أولياء الأمور"; sleep 8
shot 05-parents-normal.png
md5sum shots/*.png 2>/dev/null | tee /tmp/hashes.txt || true
awk '{print $1}' /tmp/hashes.txt | sort | uniq -d | while read -r h; do
  echo "SUSPECT_IDENTICAL_FRAMES $h: $(grep "^$h" /tmp/hashes.txt | awk '{print $2}' | tr '\n' ' ')"
done
ls -l shots
