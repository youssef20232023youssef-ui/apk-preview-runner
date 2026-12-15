#!/usr/bin/env bash
# Generic debug-APK walker for the emulator harness.
#
# Installs whatever APK is at ./app.apk, launches it, waits for the first frame, and
# saves a screenshot. Then runs the steps passed in STEPS and screenshots on demand.
# No login, no app-specific knowledge: any package works.
#
# Inputs (env):
#   PACKAGE   package name to launch, required
#   NEMO_ACTIVITY  explicit activity (pkg/.Activity); resolved from the package if empty
#   STEPS     ';'-separated steps, in order:
#               wait:3            sleep 3 seconds
#               tap:540,2200      tap at x,y
#               swipe:x1,y1,x2,y2[,ms]
#               text:hello        type text
#               key:4             keyevent (4 = back, 3 = home)
#               shot:name         screenshot to shots/NN-name.png
#               dump:name         save the UI hierarchy to shots/NN-name.xml
#               sh:COMMAND        run a device shell command (no ';' inside it)
#               clear             empty the focused field (a prefilled field would otherwise
#                                 receive the new text appended to the old)
#               hideIme           close the keyboard if it is up (back closes the IME, not the screen)
#               edit:N            tap the Nth text input on screen (0-based), no label needed
#               field:LABEL       tap the text input that sits under the label LABEL
#                                 (a Compose field's label is a separate node, so tapping the
#                                  label focuses nothing - this finds the EditText below it)
#               tapText:TEXT      tap the element whose text or content-desc contains TEXT
#                                 (no coordinates needed - this is how an unknown screen gets walked)
#
# Always writes shots/00-launch.png, shots/99-last.png, shots/logcat.txt,
# shots/install.txt, shots/launch.txt, and prints a crash verdict.
set -uo pipefail
mkdir -p shots

PKG=${PACKAGE:?PACKAGE is required}
ACT=${NEMO_ACTIVITY:-}
STEPS=${STEPS:-}


# Focus line for the app under test, or whatever holds focus instead.
focus_line() { adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus" | head -1 | tr -d '\r'; }

# The emulator's own launcher sometimes ANRs under load and its dialog steals focus from
# the app. That is the emulator, not the app: dismiss it and carry on rather than
# photographing a system dialog and calling it a screen.
clear_dialog() {
  timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
  HIT=$(python3 - <<'PYEOF'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
texts = [(n.get('text') or '') + ' ' + (n.get('content-desc') or '') for n in root.iter('node')]
if not any('isn' in t and 'responding' in t for t in texts):
    sys.exit(0)
for n in root.iter('node'):
    label = ((n.get('text') or '') + ' ' + (n.get('content-desc') or '')).strip()
    if label in ('Wait', 'انتظر'):
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
        if m:
            x1, y1, x2, y2 = map(int, m.groups())
            print((x1 + x2) // 2, (y1 + y2) // 2)
            break
PYEOF
)
  if [ -n "$HIT" ]; then
    echo "dismissing a system dialog at $HIT"
    adb shell input tap $HIT
    sleep 3
    return 0
  fi
  return 1
}

echo "== device"
adb shell getprop ro.product.model | tr -d '\r'
adb shell getprop ro.build.version.release | tr -d '\r'
adb shell wm size | tr -d '\r'

echo "== locale"
if [ -n "${NEMO_LOCALE:-}" ]; then
  adb root >/dev/null 2>&1 || true
  sleep 2
  adb shell setprop persist.sys.locale "$NEMO_LOCALE" 2>&1 | head -2
  adb shell setprop persist.sys.language "${NEMO_LOCALE%%-*}" 2>&1 | head -2
  adb shell stop 2>&1 | head -2
  sleep 2
  adb shell start 2>&1 | head -2
  for i in $(seq 1 40); do
    B=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    [ "$B" = "1" ] && break
    sleep 2
  done
  sleep 5
fi
echo "locale read-back: persist.sys.locale=$(adb shell getprop persist.sys.locale | tr -d '\r') language=$(adb shell getprop persist.sys.language | tr -d '\r')"

echo "== settle"
sleep 10

echo "== install"
adb install -r -g app.apk 2>&1 | tee shots/install.txt
if adb shell pm path "$PKG" 2>/dev/null | tr -d '\r' | grep -q "^package:"; then
  echo "installed: yes"
else
  echo "installed: NO"
fi

if [ -z "$ACT" ]; then
  ACT=$(adb shell cmd package resolve-activity --brief "$PKG" | tr -d '\r' | tail -1)
fi
echo "activity: $ACT"

echo "== launch"
adb shell am start -W -n "$ACT" 2>&1 | tee shots/launch.txt

echo "== first frame"
FOCUSED=""
for i in $(seq 1 40); do
  FOCUS=$(focus_line)
  case "$FOCUS" in
    *"$PKG"*) FOCUSED="$FOCUS"; echo "focused after ${i}s: $FOCUS"; break;;
  esac
  if clear_dialog; then continue; fi
  if [ "$i" = "20" ]; then
    echo "no focus after 20s, starting the activity once more"
    adb shell am start -W -n "$ACT" >/dev/null 2>&1
  fi
  sleep 1
done
if [ -z "$FOCUSED" ]; then
  echo "NOT FOCUSED after 40s: ${FOCUS:-no window line}"
  clear_dialog || true
  sleep 2
  FOCUSED=$(focus_line)
  case "$FOCUSED" in *"$PKG"*) echo "focused after dismissing a dialog: $FOCUSED";; esac
fi
sleep 3
adb exec-out screencap -p > shots/00-launch.png

echo "== steps"
i=1
IFS=';' read -ra CMDS <<< "$STEPS"
for raw in "${CMDS[@]}"; do
  cmd=$(echo "$raw" | sed 's/^ *//; s/ *$//')
  [ -z "$cmd" ] && continue
  kind=${cmd%%:*}
  arg=${cmd#*:}
  [ "$kind" = "$cmd" ] && arg=""
  echo "-- $kind $arg"
  case "$kind" in
    wait) sleep "${arg:-2}";;
    tap) adb shell input tap ${arg/,/ }; sleep 2;;
    swipe) IFS=',' read -r x1 y1 x2 y2 ms <<< "$arg"; adb shell input swipe "$x1" "$y1" "$x2" "$y2" "${ms:-300}"; sleep 2;;
    textEnv)
      # Type the value of an environment variable without printing it.
      VAL="${!arg:-}"
      if [ -z "$VAL" ]; then echo "textEnv: $arg is empty"; else
        echo "textEnv: typing $arg (${#VAL} chars, value not shown)"
        adb shell input text "$VAL"; sleep 2
      fi;;
    text)
      adb shell input text "$arg"; sleep 2
      timeout 15 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
      adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
      LANDED=$(python3 - <<'PYEOF'
import xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    print(''); raise SystemExit
vals = [n.get('text') or '' for n in root.iter('node') if 'EditText' in (n.get('class') or '')]
print(' | '.join(v for v in vals if v))
PYEOF
)
      echo "fields now hold: $LANDED";;
    sh)
      # Run a device-side command, e.g. cmd connectivity airplane-mode enable.
      # No ';' inside the command: steps are ';'-separated.
      echo "sh: $arg"
      adb shell $arg 2>&1 | head -5
      sleep 2;;
    clear)
      # empty the focused field: jump to the end and delete a field's worth of characters
      adb shell input keyevent 123
      for _ in $(seq 1 60); do adb shell input keyevent 67; done
      sleep 1; echo "field cleared";;
    hideIme)
      if adb shell dumpsys input_method 2>/dev/null | grep -q "mInputShown=true"; then
        adb shell input keyevent 4; sleep 1; echo "keyboard closed"
      else
        echo "keyboard not shown"
      fi;;
    key) adb shell input keyevent "${arg:-4}"; sleep 2;;
    shot)
      F=$(focus_line); case "$F" in *"$PKG"*) ;; *) clear_dialog || true;; esac
      adb exec-out screencap -p > "shots/$(printf '%02d' "$i")-${arg:-step}.png"; i=$((i+1));;
    dump)
      timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
      adb shell cat /sdcard/ui.xml > "shots/$(printf '%02d' "$i")-${arg:-ui}.xml" 2>/dev/null
      echo "ui dump: $(wc -c < "shots/$(printf '%02d' "$i")-${arg:-ui}.xml") bytes"; i=$((i+1));;
    edit)
      # Tap the Nth text input on screen, 0-based. Immune to label layout changes.
      timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
      adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
      COORDS=$(python3 - "$arg" <<'PYEOF'
import re, sys, xml.etree.ElementTree as ET
idx = int(sys.argv[1] or 0)
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
edits = [n for n in root.iter('node') if 'EditText' in (n.get('class') or '')]
if idx < len(edits):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', edits[idx].get('bounds') or '')
    if m:
        x1, y1, x2, y2 = map(int, m.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
PYEOF
)
      if [ -z "$COORDS" ]; then echo "edit: no input number $arg on screen"; else
        echo "edit: input $arg at $COORDS"; adb shell input tap $COORDS; sleep 2
      fi;;
    field)
      timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
      adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
      COORDS=$(python3 - "$arg" <<'PYEOF'
import re, sys, xml.etree.ElementTree as ET
want = sys.argv[1]
def box(n):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
    return tuple(map(int, m.groups())) if m else None
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
label = None
for n in root.iter('node'):
    if want in ((n.get('text') or '') + ' ' + (n.get('content-desc') or '')):
        b = box(n)
        if b:
            label = b
            break
if label is None:
    sys.exit(0)
best = None
for n in root.iter('node'):
    if 'EditText' not in (n.get('class') or ''):
        continue
    b = box(n)
    if b and b[1] >= label[3] - 8 and (best is None or b[1] < best[1]):
        best = b
if best is None:
    for n in root.iter('node'):
        b = box(n)
        if b and (n.get('focusable') == 'true') and b[1] >= label[3] - 8 and (best is None or b[1] < best[1]):
            best = b
if best:
    print((best[0] + best[2]) // 2, (best[1] + best[3]) // 2)
PYEOF
)
      if [ -z "$COORDS" ]; then echo "field: '$arg' has no input under it"; else
        echo "field: '$arg' input at $COORDS"
        FOCUS_OK=""
        for attempt in 1 2 3; do
          adb shell input tap $COORDS; sleep 2
          timeout 15 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
          adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
          if grep -q 'class="android.widget.EditText"[^>]*focused="true"' /tmp/ui.xml 2>/dev/null; then
            FOCUS_OK=yes; echo "field: focused on attempt $attempt"; break
          fi
          echo "field: not focused after attempt $attempt, tapping again"
        done
        [ -z "$FOCUS_OK" ] && echo "field: WARNING '$arg' never reported focus; typing may go nowhere"
      fi;;
    tapText)
      F=$(focus_line); case "$F" in *"$PKG"*) ;; *) clear_dialog || true;; esac
      timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
      adb shell cat /sdcard/ui.xml > /tmp/ui.xml 2>/dev/null
      COORDS=$(python3 - "$arg" <<'PYEOF'
import re, sys, xml.etree.ElementTree as ET
want = sys.argv[1]
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception as e:
    print('', end=''); sys.exit(0)
def box(n):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
    return tuple(map(int, m.groups())) if m else None

def centre(b):
    return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2

# An exact label first, then a clickable node that starts with it, then a substring.
nodes = list(root.iter('node'))
for test in ('exact', 'clickable', 'contains'):
    for node in nodes:
        label = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
        if not label:
            continue
        hit = (label == want) if test == 'exact' else (want in label)
        if not hit:
            continue
        if test == 'clickable' and node.get('clickable') != 'true':
            continue
        b = box(node)
        if b:
            x, y = centre(b)
            print(x, y)
            raise SystemExit
PYEOF
)
      if [ -z "$COORDS" ]; then echo "tapText: '$arg' not on screen"; else
        echo "tapText: '$arg' at $COORDS"; adb shell input tap $COORDS; sleep 3
      fi;;
    *) echo "unknown step: $cmd";;
  esac
done

adb exec-out screencap -p > shots/99-last.png
adb logcat -d -v time > shots/logcat.txt || true

echo "== verdict"
if grep -q "FATAL EXCEPTION" shots/logcat.txt; then
  echo "CRASH: fatal exception in logcat"
  grep -n "FATAL EXCEPTION" -A 20 shots/logcat.txt | head -50
else
  echo "no fatal exception in logcat"
fi
grep -E "ANR in |Force finishing|Unable to start activity|Error:" shots/logcat.txt | tail -8 || true
echo "== shots"
ls -l shots
