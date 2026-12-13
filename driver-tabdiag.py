#!/usr/bin/env python3
"""One question: why does the tab bar not move when it is tapped? The bar's own
clickable box is known from the tree (63,2099)-(302,2284) for حسابي. Try each way of
pressing it and read the screen after every press."""
import os
import re
import subprocess
import time

SHOTS = "shots"
EMAIL = os.environ.get("NEMO_EMAIL", "nemo.identity.hub+handoff01@gmail.com")
PASSWORD = os.environ.get("NEMO_PASSWORD", "NemoTest2026")
T0 = time.time()


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


def say(*a):
    print("[%5.1fs]" % (time.time() - T0), *a, flush=True)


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
        cl = re.search(r'\sclickable="([^"]*)"', tag)
        cs = re.search(r'\sclass="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2, "x1": x1, "y1": y1,
                    "x2": x2, "y2": y2,
                    "text": t.group(1) if t else "", "desc": d.group(1) if d else "",
                    "clickable": (cl.group(1) == "true") if cl else False,
                    "cls": cs.group(1) if cs else ""})
    return out


def shot(name):
    with open(os.path.join(SHOTS, name + ".png"), "wb") as f:
        subprocess.run("adb exec-out screencap -p", shell=True, stdout=f)
    say("shot", name)


def texts():
    return [n["text"] for n in nodes(dump()) if n["text"]]


def find(needle, exact=False, timeout=25, last=False):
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


def tap(needle, settle=6, timeout=25, exact=False, last=False):
    n = find(needle, exact=exact, timeout=timeout, last=last)
    if not n:
        say("missing:", needle)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(settle)
    return True


def type_into(index, value):
    fields = [n for n in nodes(dump()) if "EditText" in (n.get("text") or "") or False]
    fields = [n for n in nodes(dump()) if n.get("cls", "") .find("EditText") >= 0]
    if len(fields) <= index:
        return False
    f = fields[index]
    sh("adb shell input tap %d %d" % (f["x"], f["y"]))
    time.sleep(1)
    sh("adb shell input text '%s'" % value)
    time.sleep(1)
    return True


def home():
    return any("أهلاً" in t for t in texts())


def main():
    os.makedirs(SHOTS, exist_ok=True)
    pkg = sh("adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2").stdout.strip()
    sh("adb shell settings put system font_scale 1.0")
    sh("adb shell am force-stop %s" % pkg)
    time.sleep(3)
    sh("adb shell am start -W -n %s/com.nemo.kids.connect.compose.ComposeActivity" % pkg)
    time.sleep(12)
    # the two login fields are the only EditTexts on the screen
    fs = [n for n in nodes(dump()) if n.get("cls") == "android.widget.EditText"]
    say("fields on login:", len(fs))
    if len(fs) >= 2:
        for i, v in enumerate((EMAIL, PASSWORD)):
            sh("adb shell input tap %d %d" % (fs[i]["x"], fs[i]["y"]))
            time.sleep(1)
            sh("adb shell input text '%s'" % v)
            time.sleep(1)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=80):
        shot("00-login-failed")
        say("LOGIN FAILED")
        return
    time.sleep(5)
    shot("01-home")

    # the bar's clickable box, read from the tree
    ns = nodes(dump())
    box = None
    for n in ns:
        if n["text"] == "حسابي" or n["desc"] == "حسابي":
            say("label حسابي", n["x1"], n["y1"], n["x2"], n["y2"])
            for b in ns:
                if b["clickable"] and b["y1"] > 1900 and b["x1"] <= n["x"] <= b["x2"]:
                    if box is None or (b["x2"] - b["x1"]) < (box["x2"] - box["x1"]):
                        box = b
    if not box:
        say("no clickable box under the bar")
        shot("02-no-box")
        return
    say("bar box", box["x1"], box["y1"], box["x2"], box["y2"], "centre", box["x"], box["y"])
    cx = box["x"]
    cy = (box["y1"] + box["y2"]) // 2

    # A: the plain tap that has been failing
    sh("adb shell input tap %d %d" % (cx, cy))
    time.sleep(6)
    say("A tap centre:", texts()[:3], "home?", home())
    shot("02-A-tap")
    if not home():
        say("A worked")
        return

    # B: the same point, held 150 ms
    sh("adb shell input swipe %d %d %d %d 150" % (cx, cy, cx, cy))
    time.sleep(6)
    say("B press 150ms:", texts()[:3], "home?", home())
    shot("03-B-press150")
    if not home():
        say("B worked")
        return

    # C: held 500 ms
    sh("adb shell input swipe %d %d %d %d 500" % (cx, cy, cx, cy))
    time.sleep(6)
    say("C press 500ms:", texts()[:3], "home?", home())
    shot("04-C-press500")
    if not home():
        say("C worked")
        return

    # D: the top edge of the box, above the labels
    sh("adb shell input tap %d %d" % (cx, box["y1"] + 30))
    time.sleep(6)
    say("D top edge:", texts()[:3], "home?", home())
    shot("05-D-top")
    if not home():
        say("D worked")
        return

    # E: the bottom edge, inside the box but under the visible card
    sh("adb shell input tap %d %d" % (cx, box["y2"] - 8))
    time.sleep(6)
    say("E bottom edge:", texts()[:3], "home?", home())
    shot("06-E-bottom")
    if not home():
        say("E worked")
        return

    # F: does a content row take a tap at all on this build?
    tap("بيانات الطفل", settle=8, timeout=12)
    say("F content row:", texts()[:4])
    shot("07-F-content")
    sh("adb shell input keyevent 4")
    time.sleep(3)

    # G: another tab, in case only this slot is dead
    for label in ("أطفالي", "الخدمات"):
        n = None
        for m in nodes(dump()):
            if m["text"] == label or m["desc"] == label:
                n = m
        if n:
            sh("adb shell input tap %d %d" % (n["x"], (box["y1"] + box["y2"]) // 2))
            time.sleep(6)
            say("G", label, texts()[:3], "home?", home())
            shot("08-G-" + ("children" if label == "أطفالي" else "services"))
    say("done")


if __name__ == "__main__":
    main()
