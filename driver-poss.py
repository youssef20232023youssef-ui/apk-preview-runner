#!/usr/bin/env python3
"""Signs in, opens the payments screen, photographs it, then the pay placeholder and back."""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")


def sh(c):
    r = subprocess.run(c, shell=True, capture_output=True, text=True)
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


def find(needle, exact=False, timeout=30, last=False):
    end = time.time() + timeout
    while time.time() < end:
        hits = []
        for n in nodes(dump()):
            for v in (n["text"], n["desc"]):
                if v and ((v == needle) if exact else (needle in v)):
                    hits.append(n)
                    break
        if hits:
            return sorted(hits, key=lambda h: h["y"])[-1] if last else hits[0]
        time.sleep(1)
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


BAR_Y = 230


def tab(x_eighths, settle=9):
    size = sh("adb shell wm size").stdout.strip().split()[-1]
    w, h = [int(v) for v in size.split("x")]
    sh("adb shell input tap %d %d" % (w * x_eighths // 8, h - BAR_Y))
    time.sleep(settle)


def offline(on):
    sh("adb shell svc wifi %s" % ("disable" if on else "enable"))
    sh("adb shell svc data %s" % ("disable" if on else "enable"))
    time.sleep(4)


def main():
    """The possibilities: a wrong password, a narrow screen, and the server unreachable."""
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, "wrongpassword123")
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=12, exact=True, last=True)
    shot("01-wrong-password")
    print("after wrong password:", [n["text"] for n in nodes(dump())][:12], flush=True)

    sh("adb shell wm size 480x960")
    sh("adb shell wm density 160")
    time.sleep(4)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if find("أهلاً", timeout=90):
        find("الباقي", timeout=30)
        shot("02-narrow-home")
        size = sh("adb shell wm size").stdout.strip().split()[-1]
        w, h = [int(v) for v in size.split("x")]
        sh("adb shell input tap %d %d" % (w // 8, h - 120))
        time.sleep(8)
        shot("03-narrow-account")
    else:
        shot("02-narrow-never-loaded")

    sh("adb shell wm size reset")
    sh("adb shell wm density reset")
    time.sleep(5)
    offline(True)
    tab(3)
    shot("04-offline-services")
    tab(5)
    shot("05-offline-children")
    tab(1)
    shot("06-offline-account")
    print("offline texts:", [n["text"] for n in nodes(dump())][:20], flush=True)
    offline(False)
    print("done", flush=True)


if __name__ == "__main__":
    main()
