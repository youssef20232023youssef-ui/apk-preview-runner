#!/usr/bin/env bash
# Photographs one Compose screen: install, launch the given activity, wait, shoot.
set -uxo pipefail
mkdir -p shots
adb install -r app.apk || adb install app.apk
adb shell am start -W -n com.nemo.kids.connect/${NEMO_ACTIVITY:-.compose.ComposeActivity}
sleep 3
# the emulator launcher sometimes throws an ANR dialog over the app; suppress it, never press back
adb shell settings put global hide_error_dialogs 1 || true
sleep 10
adb exec-out screencap -p > shots/01-compose-login.png
# the keyboard-free second shot after a tap on the first field, to prove the field draws and focuses
python3 - <<'PY' || true
import re, subprocess, time
def sh(c):
    subprocess.run(c, shell=True, capture_output=True, text=True)
sh("adb shell uiautomator dump /sdcard/ui.xml")
sh("adb pull /sdcard/ui.xml /tmp/ui.xml")
xml = open("/tmp/ui.xml", encoding="utf-8").read()
best = None
for m in re.finditer(r"<node[^>]*>", xml):
    tag = m.group(0)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    c = re.search(r'class="([^"]*)"', tag)
    if not b or not c or "EditText" not in c.group(1):
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    best = ((x1 + x2) // 2, (y1 + y2) // 2)
    break
if best:
    sh("adb shell input tap %d %d" % best)
    time.sleep(2)
    sh("adb shell input text 'nemo.identity.hub+handoff01@gmail.com'")
    time.sleep(2)
    subprocess.run("adb exec-out screencap -p > shots/02-compose-filled.png", shell=True)
    print("typed into field at", best)
else:
    print("no editable field found")
PY
ls -l shots
