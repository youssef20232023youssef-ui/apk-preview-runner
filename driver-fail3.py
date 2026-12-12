#!/usr/bin/env python3
"""Signs in, cuts the network, pulls to refresh so home's failed call and retry show, then restores."""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")


def sh(c):
    r = subprocess.run(c, shell=True, capture_output=True, text=True)
    print("$", c, "->", (r.stdout or "").strip()[:100], flush=True)
    return r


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
    for m in re.finditer(r"<node[^>]*>", xml):
        tag = m.group(0)
        b = re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', tag)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        t = re.search(r'\stext="([^"]*)"', tag)
        d = re.search(r'\scontent-desc="([^"]*)"', tag)
        c = re.search(r'\sclass="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "text": t.group(1) if t else "",
                    "desc": d.group(1) if d else "",
                    "cls": c.group(1) if c else ""})
    return out


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def find(needle, exact=False, timeout=30):
    end = time.time() + timeout
    while time.time() < end:
        for n in nodes(dump()):
            for v in (n["text"], n["desc"]):
                if not v:
                    continue
                if (v == needle) if exact else (needle in v):
                    return n
        time.sleep(1)
    return None


def tap(needle, settle=5, timeout=30, exact=False):
    n = find(needle, exact=exact, timeout=timeout)
    if not n:
        print("missing:", needle, flush=True)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(settle)
    return True


def type_into(index, value):
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    if len(fields) <= index:
        print("no field", index, flush=True)
        return False
    f = fields[index]
    sh("adb shell input tap %d %d" % (f["x"], f["y"]))
    time.sleep(1)
    sh("adb shell input text '%s'" % value)
    time.sleep(1)
    return True


def net(down):
    sh("adb root")
    time.sleep(2)
    sh("adb shell cmd connectivity airplane-mode %s" % ("enable" if down else "disable"))
    sh("adb shell svc wifi %s" % ("disable" if down else "enable"))
    sh("adb shell svc data %s" % ("disable" if down else "enable"))


def pull():
    # a real pull gesture: press near the top of the content and drag well down
    sh("adb shell input swipe 540 700 540 1900 600")


def main():
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True)
    if not find("آخر إشعار", timeout=60):
        print("home never loaded", flush=True)
        shot("01-never-loaded")
        return
    shot("01-home-loaded")
    net(True)
    time.sleep(2)
    pull()
    time.sleep(3)
    shot("02-pulling-offline")
    time.sleep(12)
    shot("03-home-error")
    net(False)
    time.sleep(6)
    for attempt in range(3):
        r = sh("adb shell ping -c1 -W2 8.8.8.8")
        out = (r.stdout or "") + (r.stderr or "")
        if "1 received" in out or "1 packets received" in out:
            print("network is back", flush=True)
            break
        print("still offline, toggling again", flush=True)
        sh("adb shell cmd connectivity airplane-mode disable")
        sh("adb shell svc wifi enable")
        sh("adb shell svc data enable")
        time.sleep(8)
    time.sleep(6)
    shot("04-network-back")
    pull()
    time.sleep(4)
    shot("05-pulling-online")
    time.sleep(14)
    shot("06-home-recovered")
    if tap("جرّب", settle=10, timeout=8):
        time.sleep(8)
        shot("07-after-retry-tap")


if __name__ == "__main__":
    main()
