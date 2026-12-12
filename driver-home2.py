#!/usr/bin/env python3
"""Signs in, photographs home loading and loaded, scrolls to the bottom, opens the child file."""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")


def sh(c):
    subprocess.run(c, shell=True, capture_output=True, text=True)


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


def find(needle, exact=False, timeout=30, last=False):
    end = time.time() + timeout
    while time.time() < end:
        hits = []
        for n in nodes(dump()):
            for v in (n["text"], n["desc"]):
                if not v:
                    continue
                if (v == needle) if exact else (needle in v):
                    hits.append(n)
                    break
        if hits:
            return sorted(hits, key=lambda h: h["y"])[-1] if last else hits[0]
        time.sleep(1.5)
    return None


def tap(needle, settle=5, timeout=30, exact=False, last=False):
    n = find(needle, exact=exact, timeout=timeout, last=last)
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


def main():
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    shot("01-login-filled")
    for attempt in range(3):
        tap("تسجيل الدخول", settle=0, exact=True, last=True)
        time.sleep(8)
        if find("آخر إشعار", timeout=2) or find("بيانات الطفل", timeout=2):
            break
        if find("تسجيل الدخول", timeout=2, exact=True) is None:
            break  # button gone: the call is running
        print("sign-in did not advance, retrying", flush=True)
    for i in range(1, 5):
        time.sleep(1)
        shot("02-load-%02d" % i)
    if find("آخر إشعار", timeout=45) or find("بيانات الطفل", timeout=5):
        time.sleep(1)
        shot("03-loaded")
    else:
        print("home never loaded", flush=True)
        shot("03-loaded-timeout")
    # the child file first, while the rows are still on screen
    if tap("بيانات الطفل", settle=8, timeout=12):
        shot("04-child")
        sh("adb shell input keyevent 4")
        time.sleep(5)
        shot("05-back-home")
    for i in range(3):
        sh("adb shell input swipe 540 1900 540 500 350")
        time.sleep(2)
    time.sleep(1)
    shot("06-bottom")


if __name__ == "__main__":
    main()
