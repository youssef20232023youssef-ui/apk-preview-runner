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


TAB = {"home": 1, "children": 3, "services": 5, "account": 7}


def tabxy(eighths, settle=8):
    w, h = [int(v) for v in size().split("x")]
    sh("adb shell input tap %d %d" % (w * eighths // 8, h - 180))
    time.sleep(settle)


def gotab(slot, marker, tries=3):
    for i in range(tries):
        tabxy(TAB[slot], settle=8)
        if find(marker, timeout=8):
            print("tab ok:", slot, i + 1, flush=True)
            return True
        # fall back to the accessibility slot, which sometimes lands when coordinates do not
        tab_slot({"home": "الرئيسية", "children": "أطفالي", "services": "الخدمات", "account": "حسابي"}[slot], settle=6)
        if find(marker, timeout=6):
            print("tab ok by desc:", slot, flush=True)
            return True
        print("tab retry:", slot, [t for t in texts()][:6], flush=True)
    return False


def main():
    os.makedirs(SHOTS, exist_ok=True)
    pkg = sh("adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2").stdout.strip()
    sh("adb shell settings put system font_scale 1.0")
    sh("adb shell am force-stop %s" % pkg)
    time.sleep(3)
    sh("adb shell am start -W -n %s/com.nemo.kids.connect.compose.ComposeActivity" % pkg)
    time.sleep(12)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=90):
        shot("00-login-failed")
        print("LOGIN FAILED", flush=True)
        return
    time.sleep(6)
    shot("01-home")

    if not gotab("account", "إضافة طفل"):
        shot("02-no-account")
        print("account unreachable:", [t for t in texts()][:12], flush=True)
        return
    shot("02-account")
    if not tap("إضافة طفل", settle=10, timeout=20):
        print("add-child row missing", flush=True)
        return
    shot("03-form")
    print("form:", texts()[:14], flush=True)
    type_into(0, "Mariam")
    print("name field:", [n["text"] for n in nodes(dump()) if "EditText" in n["cls"]], flush=True)
    if tap("اختار التاريخ", settle=6, timeout=15):
        for label in ("OK", "موافق", "حسناً", "تم"):
            if tap(label, settle=4, timeout=6, exact=True):
                print("date ok with", label, flush=True)
                break
    sh("adb shell input keyevent 4")
    time.sleep(2)
    tap("بنت", settle=3, timeout=10, exact=True)
    shot("04-form-filled")
    tap("احفظ", settle=20, timeout=15, exact=True)
    shot("05-after-save")
    print("after save:", texts()[:18], flush=True)

    if gotab("children", "Mariam") or find("Mariam", timeout=5):
        time.sleep(2)
        shot("06-children")
        print("children:", texts()[:16], flush=True)
        if tap("Mariam", settle=16, timeout=20):
            shot("07-child-file")
            print("child file:", texts()[:18], flush=True)
            if tap("الاشتراك والمدفوعات", settle=14, timeout=15):
                shot("08-subscription")
                print("subscription:", texts()[:20], flush=True)
            sh("adb shell input keyevent 4")
            time.sleep(4)
    else:
        shot("06-no-mariam")
        print("new child not listed:", [t for t in texts()][:14], flush=True)

    if gotab("services", "الطلبات"):
        time.sleep(2)
        if tap("الطلبات", settle=12, timeout=20):
            shot("09-requests")
            print("requests:", texts()[:18], flush=True)
            if tap("إذن غياب", settle=12, timeout=20):
                shot("10-absence-form")
                print("absence form:", texts()[:22], flush=True)
    if gotab("account", "إضافة طفل"):
        time.sleep(3)
        shot("11-account")
    print("done", flush=True)


if __name__ == "__main__":
    main()
