#!/usr/bin/env bash
# Connect bottom bar proof: sign in as the staging parent from the workflow's secrets, photograph
# the bar on home and on a second screen, and print what the home says about the children.
# No credential lives in this file; both values come from the environment.
set -uo pipefail
mkdir -p shots
P=com.nemo.kids.connect

adb install -r app.apk </dev/null >/dev/null 2>&1 || adb install app.apk </dev/null >/dev/null 2>&1
adb shell pm clear "$P" >/dev/null 2>&1 || true
adb shell cmd uimode night no >/dev/null 2>&1 || true

cat > /tmp/ui.py <<'PY'
import re, sys
mode, arg = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else '')
x = open('/tmp/ui.xml', encoding='utf-8').read()
nodes = re.findall(r'<node[^>]*/?>', x)
def bounds(n):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: return None
    return tuple(map(int, b.groups()))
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
elif mode == 'texts':
    for n in nodes:
        t = text(n)
        if t.strip(): print("TEXT:", t)
PY
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }

echo "LAUNCH:"
for round in 1 2 3 4 5; do
  adb shell monkey -p "$P" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 9; dump
  if grep -q "ادخل\|تسجيل الدخول\|ايميل\|البريد" /tmp/ui.xml 2>/dev/null; then echo "SIGNIN_ON_SCREEN round=$round"; break; fi
  echo "PRE round=$round"
done
adb exec-out screencap -p > shots/00-signin.png || true
python3 /tmp/ui.py fields > /tmp/plan.txt
mapfile -t PLAN < /tmp/plan.txt
VALUES=("${NEMO_PARENT_USER:-}" "${NEMO_PARENT_PASS:-}")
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
for label in "دخول" "تسجيل الدخول"; do
  c=$(python3 /tmp/ui.py tap "$label" | head -1)
  [ -n "$c" ] && { echo "TAP=$label -> $c"; set -- $c; adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1; break; }
done
for w in 1 2 3 4 5 6 7 8 9 10; do
  sleep 5; dump
  if grep -q "الخدمات" /tmp/ui.xml 2>/dev/null && ! grep -q "الباسورد" /tmp/ui.xml 2>/dev/null; then echo "HOME_LANDED w=$w"; break; fi
  echo "waiting home w=$w"
done
sleep 4
adb exec-out screencap -p > shots/01-home-bar.png || true
echo "--- HOME"
dump; python3 /tmp/ui.py texts | head -40
for tab in "أطفالي:02-kids-bar" "حسابي:03-account-bar"; do
  label="${tab%%:*}"; out="${tab##*:}"
  c=$(python3 /tmp/ui.py tap "$label" | head -1)
  echo "TAP=$label -> ${c:-none}"
  [ -n "$c" ] && set -- $c && adb shell input tap "$1" "$2" </dev/null >/dev/null 2>&1
  sleep 9
  adb exec-out screencap -p > "shots/$out.png" || true
  echo "--- $label"
  dump; python3 /tmp/ui.py texts | head -40
done
ls -l shots; md5sum shots/*.png
