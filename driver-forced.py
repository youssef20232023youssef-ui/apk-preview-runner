#!/usr/bin/env python3
"""Healthy-network retry test: the first home load fails on purpose, the retry must fix it."""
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
        hits = [n for n in nodes(dump())
                if n["text"] and ((n["text"] == needle) if exact else (needle in n["text"]))]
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
    out = (sh("adb logcat -d -s NemoConnect").stdout or "").strip()
    print("---- logcat " + tag + " ----", flush=True)
    print(out[-1500:] if out else "(no NemoConnect lines)", flush=True)


def main():
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    # the forced failure means the first thing home shows is the error state
    if not find("جرّب تاني", timeout=60):
        shot("01-no-error-state")
        logs("no error state")
        return
    shot("01-forced-error-banner")
    sh("adb logcat -c")
    ns = nodes(dump())
    # the banner message itself contains the words "جرّب تاني", so match the label exactly
    retry = next((n for n in reversed(ns) if n["text"].strip() == "جرّب تاني"), None)
    box = next((n for n in ns if n["clickable"] == "true"
                and retry and n["x1"] <= retry["x"] <= n["x2"] and n["y1"] <= retry["y"] <= n["y2"]), None)
    print("retry label at", retry["x"], retry["y"], "text", repr(retry["text"]), flush=True)
    target = box or retry
    if not target:
        shot("02-no-retry-node")
        return
    print("retry box", target["x1"], target["y1"], target["x2"], target["y2"], flush=True)
    sh("adb shell input tap %d %d" % (target["x"], target["y"]))
    time.sleep(1)
    shot("02-one-second-after-tap")
    time.sleep(5)
    shot("03-six-seconds-after-tap")
    logs("after tap")
    time.sleep(10)
    shot("04-sixteen-seconds-after-tap")
    logs("after 16s")


if __name__ == "__main__":
    main()
