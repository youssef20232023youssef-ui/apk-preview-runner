#!/usr/bin/env python3
"""Retry proof with logcat: hostname reachability, a logged tap, and the state after it."""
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


def nodes(xml):
    out = []
    for tag in re.findall(r"<node[^>]*>", xml):
        b = re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', tag)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        t = re.search(r'\stext="([^"]*)"', tag)
        c = re.search(r'\sclass="([^"]*)"', tag)
        cl = re.search(r'\sclickable="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2,
                    "x1": x1, "y1": y1, "x2": x2, "y2": y2,
                    "text": t.group(1) if t else "",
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
            for v in (n["text"],):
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


def logs(tag):
    r = sh("adb logcat -d -s NemoConnect")
    out = (r.stdout or "").strip()
    print("---- logcat " + tag + " ----", flush=True)
    print(out[-2000:] if out else "(no NemoConnect lines)", flush=True)
    return out


def reachable():
    r = sh("adb shell ping -c1 -W3 script.google.com")
    out = (r.stdout or "") + (r.stderr or "")
    print("ping script.google.com:", out.strip().replace("\n", " | ")[:200], flush=True)
    return "1 received" in out or "1 packets received" in out


def net(down):
    sh("adb root")
    time.sleep(2)
    sh("adb shell cmd connectivity airplane-mode %s" % ("enable" if down else "disable"))
    sh("adb shell svc wifi %s" % ("disable" if down else "enable"))
    sh("adb shell svc data %s" % ("disable" if down else "enable"))


def tap_retry(label):
    # tap the clickable box that wraps the retry text, not the text node itself
    xml = dump()
    ns = nodes(xml)
    retry = next((n for n in ns if "جرّب" in n["text"]), None)
    if not retry:
        print("no retry text on screen", flush=True)
        return False
    box = next((n for n in ns if n["clickable"] == "true"
                and n["x1"] <= retry["x"] <= n["x2"] and n["y1"] <= retry["y"] <= n["y2"]), None)
    target = box or retry
    print("retry text", retry["x"], retry["y"], "box", target["x1"], target["y1"], target["x2"], target["y2"], flush=True)
    sh("adb shell input tap %d %d" % (target["x"], target["y"]))
    print("tapped", target["x"], target["y"], flush=True)
    return True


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
    shot("01-offline-banner")
    sh("adb logcat -c")
    tap_retry("offline")
    time.sleep(4)
    shot("02-offline-after-tap")
    logs("after offline tap")
    net(False)
    time.sleep(6)
    for _ in range(4):
        if reachable():
            break
        sh("adb shell cmd connectivity airplane-mode disable")
        sh("adb shell svc wifi enable")
        sh("adb shell svc data enable")
        time.sleep(8)
    time.sleep(3)
    shot("03-network-back-banner-still-there")
    sh("adb logcat -c")
    tap_retry("online")
    time.sleep(6)
    shot("04-online-after-tap")
    logs("after online tap")
    time.sleep(8)
    shot("05-online-after-14s")


if __name__ == "__main__":
    main()
