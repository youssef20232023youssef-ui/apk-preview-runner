#!/usr/bin/env python3
"""Taps through the Compose auth screens and screenshots each one."""
import os
import re
import subprocess
import time

SHOTS = "shots"


def sh(cmd):
    subprocess.run(cmd, shell=True, capture_output=True, text=True)


def dump():
    for _ in range(3):
        sh("adb shell uiautomator dump /sdcard/ui.xml")
        sh("adb pull /sdcard/ui.xml /tmp/ui.xml")
        try:
            with open("/tmp/ui.xml", encoding="utf-8") as f:
                return f.read()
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
        out.append({
            "x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
            "text": t.group(1) if t else "",
            "cls": c.group(1) if c else "",
        })
    return out


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def tap_text(text, settle=4, timeout=15):
    end = time.time() + timeout
    while time.time() < end:
        n = next((x for x in nodes(dump()) if x["text"] == text), None)
        if n:
            sh("adb shell input tap %d %d" % (n["x"], n["y"]))
            time.sleep(settle)
            return True
        time.sleep(1)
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


def back():
    sh("adb shell input keyevent 4")
    time.sleep(2)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    shot("01-login")

    if tap_text("إنشاء حساب جديد", settle=5):
        shot("02-create-account")
        back()

    if tap_text("نسيت الباسورد؟", settle=5):
        shot("03-forgot")
        back()

    type_into(0, "nemo.identity.hub+verify01@gmail.com")
    back()
    if tap_text("مستلمتش كود التفعيل؟", settle=10):
        shot("04-activation")


if __name__ == "__main__":
    main()
