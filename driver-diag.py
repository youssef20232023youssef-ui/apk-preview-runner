#!/usr/bin/env python3
"""Diagnoses the banner retry: dumps the node attributes, taps it by bounds, and reports what changed."""
import os
import re
import subprocess
import time

SHOTS = "shots"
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


def raw_nodes(xml):
    return re.findall(r"<node[^>]*>", xml)


def nodes(xml):
    out = []
    for tag in raw_nodes(xml):
        b = re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', tag)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        t = re.search(r'\stext="([^"]*)"', tag)
        d = re.search(r'\scontent-desc="([^"]*)"', tag)
        c = re.search(r'\sclass="([^"]*)"', tag)
        cl = re.search(r'\sclickable="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "x1": x1, "y1": y1, "x2": x2, "y2": y2,
                    "text": t.group(1) if t else "",
                    "desc": d.group(1) if d else "",
                    "cls": c.group(1) if c else "",
                    "clickable": cl.group(1) if cl else "?"})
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


def net(down):
    sh("adb root")
    time.sleep(2)
    sh("adb shell cmd connectivity airplane-mode %s" % ("enable" if down else "disable"))
    sh("adb shell svc wifi %s" % ("disable" if down else "enable"))
    sh("adb shell svc data %s" % ("disable" if down else "enable"))


def main():
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("آخر إشعار", timeout=60):
        shot("01-never-loaded")
        return
    net(True)
    time.sleep(2)
    sh("adb shell input swipe 540 700 540 1900 600")
    time.sleep(14)
    shot("01-offline-error")
    xml = dump()
    print("---- nodes containing جرّب ----", flush=True)
    for n in nodes(xml):
        if "جرّب" in n["text"] or "جرّب" in n["desc"]:
            print("NODE", n, flush=True)
    print("---- clickable nodes on screen ----", flush=True)
    for n in nodes(xml):
        if n["clickable"] == "true":
            print("CLICKABLE", n["cls"], repr(n["text"]), repr(n["desc"]), n["x1"], n["y1"], n["x2"], n["y2"], flush=True)
    target = None
    for n in nodes(dump()):
        if "جرّب" in n["text"]:
            target = n
            break
    if target:
        sh("adb shell input tap %d %d" % (target["x"], target["y"]))
        time.sleep(1)
        shot("02-after-tap-1s")
        time.sleep(6)
        shot("03-after-tap-7s")
        print("tapped at", target["x"], target["y"], flush=True)
    # try the geometric centre of the clickable row instead
    for n in nodes(dump()):
        if n["clickable"] == "true" and n["y1"] > 300 and n["y1"] < 900:
            sh("adb shell input tap %d %d" % ((n["x1"] + n["x2"]) // 2, (n["y1"] + n["y2"]) // 2))
            print("tapped clickable node at", n["x1"], n["y1"], n["x2"], n["y2"], flush=True)
            break
    time.sleep(4)
    shot("04-after-clickable-tap")
    net(False)
    time.sleep(6)
    sh("adb shell input keyevent 4")
    time.sleep(2)


if __name__ == "__main__":
    main()
