#!/usr/bin/env python3
"""Failure half of the retry: network off, tap retry, the banner must come back.

Sequence: airplane mode on -> open home (load fails) -> banner up -> tap the retry ->
"بنحاول تاني..." must appear while the fetch is in flight -> the failure text must be
back afterwards, unchanged. Airplane mode is switched off at the end either way.
"""
import os
import re
import subprocess
import time

SHOTS = "shots"
PKG = os.environ.get("PACKAGE", "com.nemo.kids.connect")
ACTIVITY = "com.nemo.kids.connect.compose.ComposeActivity"
MESSAGE = "النت ضعيف أو مقطوع"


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


def nodes(xml):
    out = []
    for tag in re.findall(r"<node[^>]*>", xml):
        b = re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', tag)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        t = re.search(r'\stext="([^"]*)"', tag)
        c = re.search(r'\sclass="([^"]*)"', tag)
        cl = re.search(r'\sclickable="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "x1": x1, "y1": y1, "x2": x2, "y2": y2,
                    "text": t.group(1) if t else "",
                    "cls": c.group(1) if c else "",
                    "clickable": cl.group(1) if cl else "?"})
    return out


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def find(needle, exact=False, timeout=30):
    end = time.time() + timeout
    while time.time() < end:
        hits = [n for n in nodes(dump())
                if n["text"] and ((n["text"] == needle) if exact else (needle in n["text"]))]
        if hits:
            return hits[0]
        time.sleep(1)
    return None


def logs(tag):
    out = (sh("adb logcat -d -s NemoConnect").stdout or "").strip()
    print("---- logcat " + tag + " ----", flush=True)
    print(out[-1500:] if out else "(no NemoConnect lines)", flush=True)


def airplane(on):
    sh("adb shell cmd connectivity airplane-mode %s" % ("enable" if on else "disable"))
    time.sleep(3)
    print("airplane", "on" if on else "off", flush=True)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    airplane(True)
    try:
        sh("adb shell am force-stop %s" % PKG)
        start = sh("adb shell am start -W -n %s/%s" % (PKG, ACTIVITY))
        print("am start:", (start.stdout or "") + (start.stderr or ""), flush=True)
        if not find(MESSAGE, timeout=90):
            shot("01-no-failure-banner-offline")
            logs("offline, no banner")
            crash = sh("adb logcat -d -b crash | tail -40").stdout or ""
            print("---- crash buffer ----", flush=True)
            print(crash[-2000:], flush=True)
            focus = sh("adb shell dumpsys window | grep -m2 -E 'mCurrentFocus|mFocusedApp'").stdout or ""
            print("focus:", focus, flush=True)
            return
        shot("01-offline-failure-banner")
        sh("adb logcat -c")
        ns = nodes(dump())
        retry = next((n for n in reversed(ns) if n["text"].strip() == "جرّب تاني"), None)
        box = next((n for n in ns if n["clickable"] == "true"
                    and retry and n["x1"] <= retry["x"] <= n["x2"] and n["y1"] <= retry["y"] <= n["y2"]), None)
        target = box or retry
        if not target:
            shot("02-no-retry-node")
            return
        print("retry box", target["x1"], target["y1"], target["x2"], target["y2"], flush=True)
        sh("adb shell input tap %d %d" % (target["x"], target["y"]))
        time.sleep(0.6)
        shot("02-just-after-tap-retrying")
        time.sleep(2)
        shot("03-two-seconds-after-tap")
        logs("after tap, offline")
        time.sleep(8)
        shot("04-ten-seconds-after-tap")
        time.sleep(10)
        shot("05-twenty-seconds-after-tap")
        logs("after 20s, offline")
        back = find(MESSAGE, timeout=10)
        print("failure text back:", bool(back), flush=True)
    finally:
        airplane(False)


if __name__ == "__main__":
    main()
