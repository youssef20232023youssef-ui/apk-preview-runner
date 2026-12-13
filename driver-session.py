#!/usr/bin/env python3
"""Signs in, opens the payments screen, photographs it, then the pay placeholder and back."""
import os
import re
import subprocess
import time

SHOTS = "shots"
ACTIVITY = "com.nemo.kids.connect.compose.ComposeActivity"
PKG = (subprocess.run("adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2", shell=True, capture_output=True, text=True).stdout.strip() or "com.nemo.kids.connect.debug")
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


def main():
    """Sign in, then change the display size mid-session: the parent must still be signed in."""
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=90):
        shot("01-never-loaded")
        return
    find("الباقي", timeout=30)
    shot("01-signed-in")
    pid_before = sh("adb shell pidof %s" % PKG).stdout.strip()
    print("pid before resize:", pid_before, flush=True)
    sh("adb logcat -c")
    sh("adb shell wm size 720x1280")
    time.sleep(8)
    sh("adb shell am start -W -n %s/%s" % (PKG, ACTIVITY))
    time.sleep(8)
    shot("02-after-resize")
    pid_after = sh("adb shell pidof %s" % PKG).stdout.strip()
    print("pid after resize:", pid_after, "same=" + str(pid_before == pid_after and pid_before != ""), flush=True)
    print("logcat after resize:", flush=True)
    sh("adb logcat -d > /tmp/lc_s.txt")
    print(sh("grep -n -A 60 'FATAL EXCEPTION' /tmp/lc_s.txt | head -90").stdout, flush=True)
    print(sh("grep -n -E 'AndroidRuntime|has died|Force finishing|nemo.kids' /tmp/lc_s.txt | head -20").stdout, flush=True)
    still = find("أهلاً", timeout=25)
    print("still signed in after resize:", bool(still), flush=True)
    if not still:
        print("texts:", [n["text"] for n in nodes(dump())][:10], flush=True)
    sh("adb shell wm size reset")
    time.sleep(6)
    shot("03-after-reset")
    print("still signed in after reset:", bool(find("أهلاً", timeout=25)), flush=True)
    sh("adb shell am force-stop %s" % PKG)
    time.sleep(3)
    sh("adb shell am start -W -n %s/%s" % (PKG, ACTIVITY))
    time.sleep(12)
    shot("04-cold-start")
    print("signed in after cold start:", bool(find("أهلاً", timeout=30)), flush=True)
    print("pid after cold start:", sh("adb shell pidof %s" % PKG).stdout.strip(), flush=True)
    sh("adb logcat -d > /tmp/lc_c.txt")
    print("cold start crash:", sh("grep -n -A 40 'FATAL EXCEPTION' /tmp/lc_c.txt | head -60").stdout, flush=True)


if __name__ == "__main__":
    main()
