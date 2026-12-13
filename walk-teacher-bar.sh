#!/usr/bin/env bash
# Bottom bar proof: install the build from the pushed tip, sign in, and photograph the bar on
# two different screens. Nothing is written - this run only looks at the shared navigation bar.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.teacher

adb uninstall com.nemo.kids.teacher >/dev/null 2>&1 || true
adb uninstall com.nemo.kids.teacher.debug >/dev/null 2>&1 || true
echo "INSTALL:"
adb install app.apk </dev/null 2>&1 | tail -2 || adb install -r app.apk </dev/null 2>&1 | tail -2
adb shell cmd uimode night no >/dev/null 2>&1 || true
echo "PACKAGES:"
adb shell pm list packages 2>/dev/null | grep -i nemo

cat > /tmp/ui.py <<'PY'
import re, sys
mode, arg = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else '')
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
def bounds(n):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: return None
    x1, y1, x2, y2 = map(int, b.groups())
    return x1, y1, x2, y2
def text(n):
    return (re.search(r'text="([^"]*)"', n) or [None, ''])[1]
if mode == 'tap':
    for n in nodes:
        b = bounds(n)
        if b and text(n).strip() == arg:
            print((b[0] + b[2]) // 2, (b[1] + b[3]) // 2); break
elif mode == 'fields':
    out = []
    for n in nodes:
        b = bounds(n)
        if not b: continue
        cls = (re.search(r'class="([^"]*)"', n) or [None, ''])[1]
        if 'EditText' in cls:
            out.append(((b[1] + b[3]) // 2, (b[0] + b[2]) // 2))
    out.sort()
    for y, x in out: print(x, y)
elif mode == 'anr':
    for n in nodes:
        b = bounds(n)
        if b and text(n).strip() in ('Wait', 'انتظار', 'Close app', 'إغلاق التطبيق'):
            print((b[0] + b[2]) // 2, (b[1] + b[3]) // 2); break
elif mode == 'texts':
    for n in nodes:
        t = text(n)
        if t.strip(): print("TEXT:", t)
PY

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }

echo "START:"
adb shell am start -W -n "$P/com.nemo.kids.teacher.MainActivity" </dev/null 2>&1 | tail -5
for round in 1 2 3 4 5 6; do
  sleep 5
  dump
  if grep -q "تسجيل الدخول" /tmp/ui.xml 2>/dev/null; then echo "SIGNIN_ON_SCREEN round=$round"; break; fi
  ANR=$(python3 /tmp/ui.py anr | head -1)
  echo "PRE round=$round ANR=${ANR:-none}"
  if [ -n "$ANR" ]; then set -- $ANR; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; fi
  adb shell monkey -p "$P" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
done
adb exec-out screencap -p > shots/00-signin.png || true
dump
python3 /tmp/ui.py texts | head -25

python3 /tmp/ui.py fields > /tmp/plan.txt
mapfile -t PLAN < /tmp/plan.txt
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
# The heading reads «تسجيل الدخول» and the button «دخول»; matching the heading by its own words
# taps dead space under it and the sign-in never happens.
SIGNIN=$(python3 /tmp/ui.py tap "دخول" | head -1)
echo "TAP_SIGNIN=${SIGNIN:-none}"
[ -n "$SIGNIN" ] && set -- $SIGNIN && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
# After the tap the app can put a one-off notice («الباسورد بتاعك») over the home, and the
# notice appears a few seconds later than the tap, so acknowledgement and the home check are
# the same loop: each round, dismiss anything standing in front, then look for the tabs.
for wait in 1 2 3 4 5 6 7 8 9 10 11 12; do
  sleep 5
  dump
  if grep -q "الحضور" /tmp/ui.xml 2>/dev/null && ! grep -q "تسجيل الدخول" /tmp/ui.xml 2>/dev/null && ! grep -q "الباسورد بتاعك" /tmp/ui.xml 2>/dev/null; then
    echo "HOME_LANDED wait=$wait"; break
  fi
  OK=$(python3 /tmp/ui.py tap "تمام" | head -1)
  if [ -n "$OK" ]; then
    echo "DISMISS wait=$wait TAP=$OK"
    set -- $OK
    adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
    continue
  fi
  if grep -q "مفيش اتصال\|مقدرناش\|كلمة السر" /tmp/ui.xml 2>/dev/null; then echo "HOME_FAILED wait=$wait"; break; fi
  echo "still loading wait=$wait"
done
adb exec-out screencap -p > shots/01-home.png || true
dump
echo "--- HOME TEXTS ---"
python3 /tmp/ui.py texts | head -40



tap_by() {
  local c=$(python3 /tmp/ui.py tap "$1" | head -1)
  echo "TAP=$1 -> ${c:-none}"
  [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
}
for w in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "خصم الشهر" /tmp/ui.xml 2>/dev/null && { echo "HOME_SETTLED w=$w"; break; }
  echo "home loading w=$w"
done
sleep 3
adb exec-out screencap -p > shots/20-home-bar.png || true
dump; python3 /tmp/ui.py texts | tail -8
tap_by "الأطفال"
for w in 1 2 3 4 5 6; do
  sleep 5; dump
  grep -q "الأطفال النهاردة" /tmp/ui.xml 2>/dev/null && { echo "KIDS_DRAWN w=$w"; break; }
  echo "kids loading w=$w"
done
sleep 3
adb exec-out screencap -p > shots/21-kids-bar.png || true
dump; python3 /tmp/ui.py texts | tail -8
ls -l shots; md5sum shots/*.png
