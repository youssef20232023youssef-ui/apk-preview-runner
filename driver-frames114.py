#!/usr/bin/env python3
"""Email field at 1.3, then the child card and account after signing in."""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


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
        e = re.search(r'\senabled="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "text": t.group(1) if t else "",
                    "desc": d.group(1) if d else "",
                    "cls": c.group(1) if c else "",
                    "enabled": e.group(1) if e else "true"})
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


def tab(x_eighths, settle=10):
    size = sh("adb shell wm size").stdout.strip().split()[-1]
    w, h = [int(v) for v in size.split("x")]
    sh("adb shell input tap %d %d" % (w * x_eighths // 8, h - BAR_Y))
    time.sleep(settle)


def offline(on):
    sh("adb shell svc wifi %s" % ("disable" if on else "enable"))
    sh("adb shell svc data %s" % ("disable" if on else "enable"))
    time.sleep(5)


def size():
    return sh("adb shell wm size").stdout.strip().split()[-1]


def tab_slot(label, settle=8):
    for n in nodes(dump()):
        if label in (n.get("desc") or ""):
            sh("adb shell input tap %d %d" % (n["x"], n["y"]))
            time.sleep(settle)
            return True
    print("slot not found:", label, flush=True)
    return False

def texts():
    return [n["text"] for n in nodes(dump()) if n["text"]]


def main():
    os.makedirs(SHOTS, exist_ok=True)
    pkg = sh("adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2").stdout.strip()
    sh("adb shell settings put system font_scale 1.0")
    sh("adb shell am force-stop %s" % pkg)
    time.sleep(3)
    sh("adb shell am start -W -n %s/com.nemo.kids.connect.compose.ComposeActivity" % pkg)
    time.sleep(10)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=90):
        shot("00-never-loaded")
        print("LOGIN FAILED", flush=True)
        return
    time.sleep(5)

    tab_slot("حسابي")
    time.sleep(5)
    shot("01-account-before")
    print("account before:", texts()[:16], flush=True)
    if not tap("إضافة طفل", settle=10, timeout=20):
        print("add child row not found", flush=True)
        return
    shot("02-form")
    print("form texts:", texts()[:14], flush=True)
    # adb input text cannot type Arabic, so the created child gets a Latin name on purpose
    type_into(0, "TestTwo")
    print("name field now:", [n["text"] for n in nodes(dump()) if "EditText" in n["cls"]], flush=True)
    if tap("اختار التاريخ", settle=6, timeout=15):
        for label in ("OK", "موافق", "حسناً", "تم"):
            if tap(label, settle=4, timeout=6, exact=True):
                print("date accepted with", label, flush=True)
                break
    sh("adb shell input keyevent 4")
    time.sleep(2)
    tap("ولد", settle=3, timeout=10, exact=True)
    shot("03-form-filled")
    tap("احفظ", settle=16, timeout=15, exact=True)
    shot("04-after-save")
    print("after save:", texts()[:16], flush=True)

    tab_slot("حسابي")
    time.sleep(6)
    shot("05-account-two")
    print("account two:", texts()[:18], flush=True)
    if tap("TestTwo", settle=14, timeout=20):
        shot("06-child-two")
        print("child two texts:", texts()[:18], flush=True)
    else:
        print("second child row not found", flush=True)
    sh("adb shell input keyevent 4")
    time.sleep(4)
    tab_slot("حسابي")
    time.sleep(5)
    if tap("طفل تجربة", settle=14, timeout=20):
        shot("07-child-one")
        print("child one texts:", texts()[:18], flush=True)
    else:
        print("first child row not found", flush=True)
    tab_slot("أطفالي")
    time.sleep(6)
    shot("08-children-tab")
    print("children tab:", texts()[:16], flush=True)
    print("done", flush=True)


if __name__ == "__main__":
    main()
