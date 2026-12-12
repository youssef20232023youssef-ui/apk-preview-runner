#!/usr/bin/env python3
"""Signs in, photographs home through the whole load (burst), then scrolls to the bottom."""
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
        c = re.search(r'\sclass="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "text": t.group(1) if t else "", "cls": c.group(1) if c else ""})
    return out


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def tap_text(text, settle=4, timeout=25):
    end = time.time() + timeout
    while time.time() < end:
        n = next((x for x in nodes(dump()) if x["text"] == text), None)
        if n:
            sh("adb shell input tap %d %d" % (n["x"], n["y"]))
            time.sleep(settle)
            return True
        time.sleep(1.5)
    print("missing:", text, flush=True)
    return False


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
    tap_text("تسجيل الدخول", settle=0, timeout=25)
    # burst: catches the skeleton, then the loaded screen
    for i in range(1, 16):
        time.sleep(1)
        shot("02-load-%02d" % i)
    # scroll home to the very bottom so the last row sits above the tab bar
    for i in range(2):
        sh("adb shell input swipe 540 1900 540 600 400")
        time.sleep(2)
        shot("03-scroll-%d" % (i + 1))
    sh("adb shell input swipe 540 1900 540 600 400")
    time.sleep(3)
    shot("03-bottom")
    # back stack: open the child file, then back out to home
    if tap_text("بيانات الطفل", settle=6, timeout=12):
        shot("04-child")
        sh("adb shell input keyevent 4")
        time.sleep(4)
        shot("05-back-home")


if __name__ == "__main__":
    main()
