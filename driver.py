#!/usr/bin/env python3
"""Walks every screen of the Connect app on an emulator and screenshots each one.

Nothing here touches the product source: it taps what is on screen and reads the view tree.
"""
import os
import re
import subprocess
import time

SHOTS = "shots"
PKG = "com.nemo.kids.connect"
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


def find_desc(ns, desc):
    for n in ns:
        if n["desc"] == desc:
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


def relaunch():
    sh("adb shell am force-stop " + PKG)
    sh("adb shell am start -n %s/.MainActivity" % PKG)
    time.sleep(7)


def type_into(index, value):
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    if len(fields) <= index:
        print("no field at", index, flush=True)
        return False
    tap(fields[index])
    time.sleep(1.5)
    sh("adb shell input text '%s'" % value)
    time.sleep(1)
    return True


def tap_text(text, settle=6, timeout=25):
    n = wait_for(text, timeout=timeout)
    if not n:
        print("missing:", text, flush=True)
        return False
    tap(n)
    time.sleep(settle)
    return True


def back_home():
    sh("adb shell input keyevent 4")
    time.sleep(3)


def send_one_request():
    """Fills the request form and sends it, so the flow is exercised, not just displayed."""
    tap_text("استئذان مبكر", settle=2, timeout=10)
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    if not fields:
        print("no details field", flush=True)
        return
    tap(fields[-1])
    time.sleep(1.5)
    sh("adb shell input text 'automated-check-1212'")
    time.sleep(1)
    shot("10a-request-filled")
    if tap_text("ابعت الطلب", settle=20, timeout=20):
        shot("10b-request-sent")
        sh("adb shell input keyevent 4")
        time.sleep(2)
        sh("adb shell input swipe 540 1500 540 500 500")
        time.sleep(3)
        sh("adb shell input swipe 540 1500 540 900 500")
        time.sleep(3)
        shot("10c-requests-list")


def main():
    os.makedirs(SHOTS, exist_ok=True)
    if not wait_for("تسجيل الدخول", timeout=45):
        shot("00-launch")
        print("login screen never appeared", flush=True)
        return
    shot("01-login")

    # ---- activation screen: sign in with an account that was never activated
    verify_email = os.environ.get("NEMO_VERIFY_EMAIL", "")
    if os.environ.get("NEMO_ACTIVATION_SHOT") == "1" and verify_email:
        type_into(0, verify_email)
        type_into(1, os.environ.get("NEMO_VERIFY_PASSWORD", "NemoTest2026"))
        shot("04a-unverified-login")
        if tap_text("تسجيل الدخول", settle=18):
            shot("04-activation")
        relaunch()

    # ---- the register form, photographed but not submitted
    if False:
        if tap_text("إنشاء حساب جديد", settle=4):
            stamp = time.strftime("%H%M%S")
            type_into(0, "Test")
            type_into(1, "Parent")
            type_into(2, "nemo.identity.hub+act%s@gmail.com" % stamp)
            type_into(3, "01000000099")
            type_into(4, "NemoTest2026")
            type_into(5, "NemoTest2026")
            shot("02b-create-filled")
            if tap_text("سجّل وكمل للتفعيل", settle=18):
                shot("04-activation")
        relaunch()

    # ---- the three screens that hang off the login screen
    if tap_text("إنشاء حساب جديد"):
        shot("02-create-account")
    relaunch()
    if wait_for("تسجيل الدخول", timeout=30):
        if tap_text("نسيت الباسورد؟"):
            shot("03-forgot")
    relaunch()
    if wait_for("تسجيل الدخول", timeout=30):
        type_into(0, EMAIL)
        if tap_text("مستلمتش كود التفعيل؟", settle=9):
            shot("04-activation")

    # ---- sign in
    relaunch()
    if not wait_for("تسجيل الدخول", timeout=30):
        print("login screen gone", flush=True)
        return
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    shot("05-login-filled")
    if not tap_text("تسجيل الدخول", settle=22):
        return
    shot("06-home")

    # ---- child file
    if tap_text("بيانات الطفل", settle=18):
        shot("07-child")
        back_home()

    # ---- notifications from the bell
    bell = find_desc(nodes(dump()), "الإشعارات")
    if bell:
        tap(bell)
        time.sleep(16)
        shot("08-notifications")
        back_home()

    # ---- the three tabs
    for label, name in (("المدفوعات", "09-payments"), ("الطلبات", "10-requests"), ("الحساب", "11-account")):
        if tap_text(label, settle=22):
            shot(name)
            if label == "الطلبات":
                send_one_request()
            if label == "الحساب":
                if tap_text("إضافة طفل", settle=10):
                    shot("12-add-child")
                    back_home()

    # ---- back to the start
    if tap_text("الرئيسية", settle=20):
        shot("13-home-final")


if __name__ == "__main__":
    main()
