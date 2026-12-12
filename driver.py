#!/usr/bin/env python3
"""Walks the Connect app on an emulator and saves a screenshot of every screen.

Signs in with the staging parent, then visits each tab. Nothing here touches the
product source: it only taps what is on screen and reads the view tree.
"""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")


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
        d = re.search(r'\scontent-desc="([^"]*)"', tag)
        c = re.search(r'\sclass="([^"]*)"', tag)
        out.append(
            {
                "x": (x1 + x2) // 2,
                "y": (y1 + y2) // 2,
                "text": t.group(1) if t else "",
                "desc": d.group(1) if d else "",
                "cls": c.group(1) if c else "",
            }
        )
    return out


def shot(name):
    os.makedirs(SHOTS, exist_ok=True)
    path = os.path.join(SHOTS, name + ".png")
    with open(path, "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", path, flush=True)


def tap(n):
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))


def find(ns, text, exact=True):
    for n in ns:
        if exact and n["text"] == text:
            return n
        if not exact and text in n["text"]:
            return n
    return None


def wait_for(text, timeout=30, exact=True):
    end = time.time() + timeout
    while time.time() < end:
        n = find(nodes(dump()), text, exact)
        if n:
            return n
        time.sleep(1.5)
    return None


def edit_fields():
    return [n for n in nodes(dump()) if "EditText" in n["cls"]]


def type_into(index, value):
    fields = edit_fields()
    if len(fields) <= index:
        print("no field at", index, flush=True)
        return False
    tap(fields[index])
    time.sleep(1.5)
    sh("adb shell input text '%s'" % value)
    time.sleep(1)
    return True


def visit(label, name):
    n = wait_for(label, timeout=15)
    if not n:
        print("missing tab", label, flush=True)
        return
    tap(n)
    time.sleep(3.5)
    shot(name)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    if not wait_for("تسجيل الدخول", timeout=45):
        shot("00-launch")
        print("login screen never appeared", flush=True)
        return
    shot("01-login")

    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    shot("02-login-filled")

    button = find(nodes(dump()), "تسجيل الدخول")
    if button:
        tap(button)
    time.sleep(9)
    shot("03-after-login")

    if wait_for("الرئيسية", timeout=30) is None:
        shot("03b-not-signed-in")
        print("did not reach home", flush=True)
        return

    shot("04-home")
    visit("المدفوعات", "05-payments")
    visit("الطلبات", "06-requests")
    visit("الحساب", "07-account")
    visit("الرئيسية", "08-home-again")

    bell = None
    for n in nodes(dump()):
        if "🔔" in n["text"] or "🔔" in n["desc"]:
            bell = n
            break
    if bell:
        tap(bell)
        time.sleep(3.5)
        shot("09-notifications")


if __name__ == "__main__":
    main()
