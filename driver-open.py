#!/usr/bin/env python3
"""Clean-device check: the app opens on a fresh install and shows the sign-in screen."""
import os
import re
import subprocess
import time

SHOTS = "shots"


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


def dump():
    for _ in range(3):
        sh("adb shell uiautomator dump /sdcard/ui.xml")
        sh("adb pull /sdcard/ui.xml /tmp/ui.xml")
        try:
            return open("/tmp/ui.xml", encoding="utf-8").read()
        except FileNotFoundError:
            time.sleep(1)
    return ""


def texts():
    xml = dump()
    return [t for t in re.findall(r'\stext="([^"]*)"', xml) if t.strip()]


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    shot("01-first-open")
    print("texts:", texts(), flush=True)
    print("focus:", sh("adb shell dumpsys window | grep -m2 -E 'mCurrentFocus|mFocusedApp'").stdout, flush=True)
    print("crash:", (sh("adb logcat -d -b crash | tail -20").stdout or "(empty)")[-1200:], flush=True)
    time.sleep(8)
    shot("02-eight-seconds-later")
    print("texts later:", texts(), flush=True)


if __name__ == "__main__":
    main()
