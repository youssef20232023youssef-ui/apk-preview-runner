#!/usr/bin/env python3
"""Signs in, cuts the network, and proves what the payments screen does while it has no money."""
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


def pay_button():
    for n in nodes(dump()):
        if "ادفع دلوقتي" in (n["text"] or ""):
            return n
    return None


def main():
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=90):
        shot("00-never-loaded")
        return
    find("الباقي", timeout=30)
    offline(True)
    sh("adb logcat -c")
    tab(3)
    t0 = time.time()
    if tap("المدفوعات", settle=5, timeout=12):
        shot("01-loading-5s")
        b = pay_button()
        print("button while loading: present=%s enabled=%s" % (bool(b), b and b["enabled"]), flush=True)
        err = find("جرّب تاني", timeout=30)
        print("error appeared after %.1fs" % (time.time() - t0), flush=True)
        shot("02-error")
        b = pay_button()
        print("button while error: present=%s enabled=%s" % (bool(b), b and b["enabled"]), flush=True)
        print("payments texts:", [n["text"] for n in nodes(dump()) if n["text"]][:14], flush=True)
        offline(False)
        time.sleep(4)
        tap("جرّب تاني", settle=10, timeout=20)
        shot("03-after-retry-online")
        print("retry texts:", [n["text"] for n in nodes(dump()) if n["text"]][:14], flush=True)
    print("logcat payments:", flush=True)
    print(sh("adb logcat -d -v brief | grep -E 'NemoTiming|NemoConnect|NemoPay' | tail -20").stdout, flush=True)
    tab(5)
    shot("04-children")
    if tap("طفل تجربة", settle=10, timeout=12):
        shot("05-child")
    tab(3)
    if tap("الطلبات", settle=10, timeout=12):
        shot("06-requests")
    print("done", flush=True)


if __name__ == "__main__":
    main()
