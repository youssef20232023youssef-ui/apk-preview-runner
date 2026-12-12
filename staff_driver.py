#!/usr/bin/env python3
"""Walks one of the Nemo staff apps on the emulator and screenshots what it shows.

Nothing here touches product source: it launches the app, taps what is on screen and reads
the view tree. The package, the tab labels and the sign-in button text come from the
environment so the same driver works for Teacher, Admin and Owner.
"""
import os
import re
import subprocess
import time

SHOTS = "shots"
PACKAGE = os.environ.get("PACKAGE", "com.nemo.kids.teacher")
# Credentials come from repository secrets, one pair per app, chosen by package name.
_CREDS = {
    "com.nemo.kids.teacher": (os.environ.get("NEMO_TEACHER_USER", ""), os.environ.get("NEMO_TEACHER_PASS", "")),
    "com.nemo.kids.admin": (os.environ.get("NEMO_ADMIN_USER", ""), os.environ.get("NEMO_ADMIN_PASS", "")),
}
EMAIL, PASSWORD = _CREDS.get(PACKAGE, ("", ""))
BUTTON = os.environ.get("SIGNIN_LABEL", "تسجيل الدخول")
TABS = [t for t in os.environ.get("TABS", "").split(",") if t.strip()]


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
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "text": t.group(1) if t else "", "desc": d.group(1) if d else "",
                    "cls": c.group(1) if c else ""})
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


def texts(ns):
    return [n["text"] for n in ns if n["text"]]


def dismiss_anr():
    """An emulator can throw a 'isn't responding' dialog over the app; clear it and carry on."""
    for _ in range(2):
        ns = nodes(dump())
        hit = None
        for n in ns:
            if n["text"] in ("Wait", "انتظر") or n["desc"] in ("Wait",):
                hit = n
                break
        if not hit:
            return
        print("dismissing a not-responding dialog", flush=True)
        tap(hit)
        time.sleep(3)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    sh("adb shell am force-stop %s" % PACKAGE)
    sh("adb shell am start -W -n %s/.MainActivity" % PACKAGE)
    time.sleep(10)
    dismiss_anr()
    shot("01-launch")
    print("visible:", texts(nodes(dump())), flush=True)

    if wait_for("تسجيل الدخول", timeout=20) is None:
        print("no login screen visible", flush=True)
        return

    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")  # put the keyboard away so the button is visible
    time.sleep(2)
    shot("02-login-filled")

    button = find(nodes(dump()), BUTTON)
    if not button:
        sh("adb shell input swipe 540 1400 540 700 250")
        time.sleep(2)
        button = find(nodes(dump()), BUTTON)
    if button:
        tap(button)
    time.sleep(12)
    shot("03-after-login")
    dismiss_anr()
    # The first screen after sign-in can be the "choose your own password" offer. Photograph it,
    # then take the "later" path so the rest of the app can still be walked.
    later = None
    for n in nodes(dump()):
        if n["text"] in ("بعدين", "Later", "تمام"):
            later = n
            break
    if later:
        shot("03b-password-prompt")
        tap(later)
        time.sleep(6)
        shot("03c-after-later")
    print("after login:", texts(nodes(dump())), flush=True)

    for i, label in enumerate(TABS):
        n = find(nodes(dump()), label, exact=True)
        if not n:
            # The row may be below the fold: scroll once and look again.
            sh("adb shell input swipe 540 1400 540 700 300")
            time.sleep(2)
            n = find(nodes(dump()), label, exact=True)
        if not n:
            print("missing tab", label, flush=True)
            continue
        tap(n)
        # Wait for the screen's own loading row to clear before photographing it.
        end = time.time() + 25
        while time.time() < end:
            if not any("بنجيب" in t or "بندوّر" in t for t in texts(nodes(dump()))):
                break
            time.sleep(2)
        time.sleep(3)
        shot("0%d-tab-%d" % (4 + i, i + 1))
        print("tab", label, "->", texts(nodes(dump()))[:12], flush=True)


if __name__ == "__main__":
    main()
