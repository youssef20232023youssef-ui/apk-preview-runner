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




def scroll_find(needle, tries=5, exact=False):
    for _ in range(tries):
        n = find(needle, timeout=3, exact=exact)
        if n:
            return n
        sh("adb shell input swipe 540 1800 540 900 400")
        time.sleep(2)
    return None


def scroll_tap(needle, settle=8, exact=False):
    n = scroll_find(needle, exact=exact)
    if not n:
        print("missing after scroll:", needle, flush=True)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(settle)
    return True
def main():
    """Photograph the account screen: top, the end of it, and the change-password form."""
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=90):
        shot("01-never-loaded")
        return
    # The tab label sits inside the glass bar; the text node itself is not always the clickable
    # area, so address the leftmost quarter of the bar at its own height.
    size = sh("adb shell wm size").stdout.strip().split()[-1]
    w, h = [int(v) for v in size.split("x")]
    sh("adb shell input tap %d %d" % (w // 8, h - 260))
    time.sleep(10)
    if not find("تسجيل الخروج", timeout=20) and not find("حساب ولي أمر", timeout=5):
        shot("02b-not-the-account-screen")
        print("texts:", [n["text"] for n in nodes(dump())][:25], flush=True)
        return
    shot("02-account-top")
    for _ in range(3):
        sh("adb shell input swipe 540 1700 540 900 350")
        time.sleep(2)
    shot("03-account-end")
    for _ in range(3):
        sh("adb shell input swipe 540 900 540 1700 350")
        time.sleep(2)
    if tap("غيّر الباسورد", settle=6, timeout=10):
        shot("04-change-password-form")
        for _ in range(3):
            sh("adb shell input swipe 540 1700 540 900 350")
            time.sleep(2)
        shot("05-change-password-end")
    else:
        shot("04-no-change-button")
    print("texts:", [n["text"] for n in nodes(dump())][:40], flush=True)


if __name__ == "__main__":
    main()
