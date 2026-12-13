#!/usr/bin/env bash
# Teacher, as a teacher on a school morning: sign in, try to register attendance (two photos),
# then walk the tabs. Photographs each step and prints what is on the screen.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher

adb uninstall com.nemo.kids.teacher.debug >/dev/null 2>&1 || true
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
grant_camera() {
  for n in 1 2 3; do
    dump
    local c=$(python3 find_text.py "While using the app" prefix bottom 2>/dev/null | head -1)
    [ -z "$c" ] && c=$(python3 find_text.py "أثناء استخدام التطبيق" prefix bottom 2>/dev/null | head -1)
    [ -z "$c" ] && c=$(python3 find_text.py "Allow" prefix bottom 2>/dev/null | head -1)
    [ -z "$c" ] && c=$(python3 find_text.py "السماح" prefix bottom 2>/dev/null | head -1)
    if [ -z "$c" ]; then echo "CAMERA_DIALOG none n=$n"; return; fi
    echo "CAMERA_DIALOG allow n=$n -> $c"
    set -- $c; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; sleep 3
  done
}

landed=""
for attempt in 1 2 3 4; do
  adb shell am start -W -n "$P/com.nemo.kids.teacher.TeacherLoginActivity" </dev/null >/dev/null 2>&1 || true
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

VALUES=("${NEMO_TEACHER_USER:-}" "${NEMO_TEACHER_PASS:-}")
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
c=$(python3 find_text.py "تسجيل الدخول" exact bottom 2>/dev/null | head -1)
[ -z "$c" ] && c=$(python3 find_text.py "دخول" exact bottom 2>/dev/null | head -1)
echo "TAP_SIGNIN=${c:-none}"
[ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
for wait in 1 2 3 4 5 6 7 8 9 10 11 12; do
  sleep 5; dump
  if grep -q "الرئيسية" /tmp/ui.xml 2>/dev/null && ! grep -q "تسجيل الدخول" /tmp/ui.xml 2>/dev/null; then echo "HOME_LANDED wait=$wait"; break; fi
  OK=$(python3 find_text.py "تمام" exact bottom 2>/dev/null | head -1)
  if [ -n "$OK" ]; then echo "DISMISS wait=$wait"; set -- $OK; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; continue; fi
  echo "still loading wait=$wait"
done
adb exec-out screencap -p > shots/02-home.png || true
texts

echo "=== try to register attendance"
tap_text "تسجيل الحضور"; sleep 5
grant_camera
sleep 4
adb exec-out screencap -p > shots/03-attendance-start.png || true
texts
echo "--- first photo"
tap_prefix "صوّر"; sleep 10
adb exec-out screencap -p > shots/04-photo-one.png || true
texts
echo "--- second photo"
tap_prefix "صوّر"; sleep 10
adb exec-out screencap -p > shots/05-photo-two.png || true
texts
for w in 1 2 3 4 5 6 7 8; do
  sleep 5; dump
  if grep -q "اتسجل\|سجلت حضورك\|تمام" /tmp/ui.xml 2>/dev/null; then echo "CHECKIN_RESULT wait=$w"; break; fi
  echo "waiting result w=$w"
done
adb exec-out screencap -p > shots/06-checkin-result.png || true
texts

echo "=== tabs"
for tab in "الأطفال:07-kids" "الحضور:08-attendance" "الحساب:09-account"; do
  label="${tab%%:*}"; out="${tab##*:}"
  tap_text "$label"; sleep 9
  adb exec-out screencap -p > "shots/$out.png" || true
  echo "--- $label"
  texts
done
ls -l shots; md5sum shots/*.png
