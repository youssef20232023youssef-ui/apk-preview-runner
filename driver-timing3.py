#!/usr/bin/env python3
"""Signs in, opens the payments screen, photographs it, then the pay placeholder and back."""
import os
import re
import subprocess
import time

SHOTS = "shots"
PKG = os.environ.get("PACKAGE", "com.nemo.kids.connect")
ACTIVITY = "com.nemo.kids.connect.compose.ComposeActivity"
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


def fill_login():
    """Fill the two fields and prove they hold the values before pressing the button."""
    for attempt in range(3):
        if not find("تسجيل الدخول", timeout=60):
            print("no login screen (attempt %d)" % attempt, flush=True)
            time.sleep(5)
            continue
        type_into(0, EMAIL)
        type_into(1, PASSWORD)
        time.sleep(1)
        texts = " ".join(n["text"] for n in nodes(dump()))
        if EMAIL.split("@")[0] in texts:
            sh("adb shell input keyevent 4")
            time.sleep(1)
            return tap("دخول", settle=0, exact=True, last=True)
        print("fields did not hold the email (attempt %d)" % attempt, flush=True)
        time.sleep(3)
    return False


def main():
    """Three cold starts, each measured: the launcher's own total time and the app's call log."""
    os.makedirs(SHOTS, exist_ok=True)
    for k in range(1, 4):
        print("==== cold start %d ====" % k, flush=True)
        sh("adb shell am force-stop %s" % PKG)
        time.sleep(4)
        sh("adb logcat -c")
        out = sh("adb shell am start -W -n %s/%s" % (PKG, ACTIVITY))
        print((out.stdout or "").strip(), flush=True)
        time.sleep(6)
        fill_login()
        if not find("بيانات الطفل", timeout=150):
            shot("0%d-home-never-loaded" % k)
            print("home never loaded on cold start %d" % k, flush=True)
        else:
            shot("0%d-home-loaded" % k)
        print("---- NemoTiming %d ----" % k, flush=True)
        print((sh("adb logcat -d -s NemoTiming").stdout or "(none)")[-2500:], flush=True)


if __name__ == "__main__":
    main()
