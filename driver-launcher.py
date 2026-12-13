#!/usr/bin/env python3
"""One frame of the launcher: how many Nemo icons a person sees after installing."""
import os
import subprocess
import time

SHOTS = "shots"


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    print("packages:", sh("adb shell pm list packages | grep -i nemo").stdout, flush=True)
    sh("adb shell am force-stop com.nemo.kids.connect.debug")
    time.sleep(2)
    sh("adb shell input keyevent KEYCODE_HOME")
    time.sleep(4)
    shot("01-launcher-home")
    # the app drawer, where a freshly installed app usually sits
    w, h = [int(v) for v in sh("adb shell wm size").stdout.strip().split()[-1].split("x")]
    sh("adb shell input swipe %d %d %d %d 300" % (w // 2, int(h * 0.85), w // 2, int(h * 0.25)))
    time.sleep(4)
    shot("02-app-drawer")
    out = sh("adb shell dumpsys package com.nemo.kids.connect.debug | grep -i -A2 'Activity Resolver Table' | head -20")
    print("resolver:", out.stdout[:800], flush=True)
    print("done", flush=True)


if __name__ == "__main__":
    main()
