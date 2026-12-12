#!/usr/bin/env python3
"""Drives the Admin app from the UI to ban and then unban one parent account.

Every step is a tap a person would make: sign in, أولياء, search, open the file, حظر الحساب,
type a reason, confirm with the step-up password, then the same again for فك الحظر.
The screenshots are the evidence; the API check afterwards is separate.
"""
import os
import re
import subprocess
import time

SHOTS = "shots"
PACKAGE = "com.nemo.kids.admin"
EMAIL = os.environ.get("NEMO_ADMIN_USER", "")
PASSWORD = os.environ.get("NEMO_ADMIN_PASS", "")
TARGET = os.environ.get("TARGET_EMAIL", "nemo.identity.hub+verify01@gmail.com")
SEARCH = os.environ.get("TARGET_SEARCH", "verify01")
REASON = "team test, lifted right away"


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
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "text": t.group(1) if t else "", "cls": c.group(1) if c else ""})
    return out


def shot(name):
    os.makedirs(SHOTS, exist_ok=True)
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    print("shot", name, flush=True)


def tap(n):
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(1.5)


def find(text, exact=True, timeout=25):
    end = time.time() + timeout
    while time.time() < end:
        for n in nodes(dump()):
            if (exact and n["text"] == text) or (not exact and text in n["text"]):
                return n
        time.sleep(1.5)
    return None


def type_field(index, value):
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    if len(fields) <= index:
        print("no field", index, flush=True)
        return False
    tap(fields[index])
    sh("adb shell input text '%s'" % value.replace(" ", "%s"))
    time.sleep(1)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    return True


def dismiss_anr():
    for _ in range(2):
        n = find("Wait", exact=True, timeout=1) or find("انتظر", exact=True, timeout=1)
        if not n:
            return
        print("dismissing a not-responding dialog", flush=True)
        tap(n)


def find_last(text, timeout=20):
    """The title and the button can share a label; the button is the one further down."""
    end = time.time() + timeout
    while time.time() < end:
        hits = [n for n in nodes(dump()) if n["text"] == text]
        if hits:
            return max(hits, key=lambda n: n["y"])
        time.sleep(1.5)
    return None


def open_parent():
    """From the parents list: search for the account and open its file."""
    n = find("أولياء", exact=True, timeout=30)
    if n:
        tap(n)
    time.sleep(2)
    type_field(0, SEARCH)
    b = find("ابحث", exact=True, timeout=10)
    if b:
        tap(b)
    row = find(TARGET, exact=True, timeout=20)
    if not row:
        print("target row not found", flush=True)
        return False
    tap(row)          # the tap lands on the card, which opens the file
    time.sleep(3)
    return find("ملف ولي الأمر", exact=True, timeout=20) is not None


def step_up():
    """The admin's step-up prompt wants the account password."""
    time.sleep(2)
    if not find("تأكيد", exact=True, timeout=15):
        print("no step-up prompt", flush=True)
        return False
    type_field(0, PASSWORD)
    b = find("تأكيد", exact=True, timeout=10)
    if b:
        tap(b)
    time.sleep(6)
    return True


def main():
    os.makedirs(SHOTS, exist_ok=True)
    sh("adb shell am force-stop %s" % PACKAGE)
    sh("adb shell am start -W -n %s/.MainActivity" % PACKAGE)
    time.sleep(10)
    dismiss_anr()
    shot("01-launch")

    if not find("تسجيل الدخول", exact=True, timeout=20):
        print("no login screen", flush=True)
        return
    type_field(0, EMAIL)
    type_field(1, PASSWORD)
    b = find("تسجيل الدخول", exact=True, timeout=10)
    if b:
        tap(b)
    time.sleep(10)
    n = find("تمام", exact=True, timeout=8)
    if n:
        tap(n)
        time.sleep(4)
    shot("02-signed-in")

    if not open_parent():
        shot("03-parent-missing")
        return
    shot("03-parent-before")

    # ---- ban ----
    n = find("حظر الحساب", exact=True, timeout=10)
    if not n:
        print("no ban button", flush=True)
        shot("04-no-ban-button")
        return
    tap(n)
    time.sleep(2)
    type_field(0, REASON)
    shot("04-ban-form")
    b = find("أكّد الحظر", exact=True, timeout=10)
    if b:
        tap(b)
    if not step_up():
        shot("05-stepup-failed")
        return
    shot("05-after-ban")

    # ---- back into the file, it should now offer فك الحظر ----
    if not open_parent():
        shot("06-parent-missing-after-ban")
        return
    shot("06-parent-banned")
    n = find_last("فك الحظر")
    if not n:
        print("no unban button", flush=True)
        return
    tap(n)
    time.sleep(2)
    type_field(0, REASON)
    shot("07-unban-form")
    b = find_last("أكّد فك الحظر")
    if b:
        tap(b)
    if not step_up():
        shot("08-stepup-failed")
        return
    shot("08-after-unban")

    if open_parent():
        shot("09-parent-after")


if __name__ == "__main__":
    main()
