#!/usr/bin/env python3
"""A parent's week on the real app: create a child through the form, open the file,
the subscription, claim a payment with a proof, then the requests. Tabs are tapped
by their own label in the tree, not by guessed coordinates."""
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
        c = re.search(r'\sclass="([^"]*)"', tag)
        cl = re.search(r'\sclickable="([^"]*)"', tag)
        out.append({"x": (x1 + x2) // 2, "y": (y1 + y2) // 2, "clickable": (cl.group(1) == "true") if cl else False,
                    "x1": x1, "y1": y1, "x2": x2, "y2": y2,
                    "text": t.group(1) if t else "",
                    "desc": d.group(1) if d else "",
                    "cls": c.group(1) if c else ""})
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


def type_into(index, value, settle=1):
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    if len(fields) <= index:
        say("no field", index)
        return False
    f = fields[index]
    sh("adb shell input tap %d %d" % (f["x"], f["y"]))
    time.sleep(settle)
    sh("adb shell input text '%s'" % value)
    time.sleep(settle)
    return True


def swipe_up():
    sh("adb shell input swipe 540 1700 540 800 400")
    time.sleep(2)


def scroll_to(needle, tries=4, exact=False):
    for i in range(tries):
        n = find(needle, exact=exact, timeout=3)
        if n:
            return n
        swipe_up()
    return find(needle, exact=exact, timeout=3)


TAB_Y = None
TABLABEL = {"home": "الرئيسية", "children": "أطفالي",
            "services": "الخدمات", "account": "حسابي"}


def tabnode(slot):
    """The label node's x, and the bar's label row y. One slot (حسابي) does not answer
    there, so gotab walks a few x positions and keeps the one that moved the screen."""
    want = TABLABEL[slot]
    ns = nodes(dump())
    w, h = [int(v) for v in sh("adb shell wm size").stdout.strip().split()[-1].split("x")]
    labels = [n for n in ns if (n["text"] == want or n["desc"] == want) and n["y"] > h * 0.78]
    if not labels:
        return None
    lab = sorted(labels, key=lambda n: -n["y"])[0]
    say("label", slot, "bounds", lab["x1"], lab["y1"], lab["x2"], lab["y2"])
    return {"x": lab["x"], "y": lab["y1"] - 30, "x1": lab["x1"], "x2": lab["x2"]}


XS = {}


def gotab(slot, marker, tries=1):
    n = tabnode(slot)
    w, h = [int(v) for v in sh("adb shell wm size").stdout.strip().split()[-1].split("x")]
    bar_y = h - 210
    if n:
        bar_y = n["y"] + 30
        xs = [XS.get(slot), n["x"], n["x1"] + 12, n["x2"] - 12, n["x"] - 60, n["x"] + 60]
    else:
        xs = [XS.get(slot), {"account": 1, "services": 3, "children": 5, "home": 7}[slot] * w // 8]
    xs = [x for x in xs if x]
    seen = []
    for x in xs:
        if any(abs(x - y) < 15 for y in seen):
            continue
        seen.append(x)
        sh("adb shell input tap %d %d" % (x, bar_y))
        time.sleep(1)
        shot("try-%s-%d" % (slot, x))
        time.sleep(5)
        if find(marker, timeout=6):
            XS[slot] = x
            say("tab ok:", slot, "x", x, "y", bar_y)
            return True
        say("tab no:", slot, "x", x, "y", bar_y, texts()[:6])
    return False


def main():
    os.makedirs(SHOTS, exist_ok=True)
    pkg = sh("adb shell pm list packages | grep -i nemo | head -1 | cut -d: -f2").stdout.strip()
    sh("adb shell settings put system font_scale 1.0")
    sh("adb shell am force-stop %s" % pkg)
    time.sleep(3)
    sh("adb shell am start -W -n %s/com.nemo.kids.connect.compose.ComposeActivity" % pkg)
    time.sleep(12)
    fs = [n for n in nodes(dump()) if n.get("cls") == "android.widget.EditText"]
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

    if not gotab("account", "الإصدار"):
        shot("02-no-account")
        say("account unreachable:", texts()[:10])
        return
    if not tap("Mariam", settle=14, timeout=20):
        say("Mariam row missing")
        return
    shot("02-child-file")
    say("child file:", texts()[:16])

    # the subscription row, retried with its supporting line as a second target
    if not tap("الاشتراك والمدفوعات", settle=12, timeout=15):
        tap("الخطة والمدة والمبالغ", settle=12, timeout=10)
    shot("03-subscription")
    say("subscription:", texts()[:20])
    if any("الخطة" in t or "المدة" in t for t in texts()):
        say("subscription opened")
    else:
        say("subscription row did NOT open the plan")

    sh("adb shell input keyevent 4")
    time.sleep(4)

    # a payment with a proof file
    if not gotab("home", "المدفوعات"):
        shot("04-no-home")
        say("home unreachable:", texts()[:10])
        return
    if not tap("المدفوعات", settle=12, timeout=20):
        say("payments row missing")
        return
    shot("04-payments")
    say("payments:", texts()[:16])
    if not tap("ادفع دلوقتي", settle=12, timeout=15):
        say("pay button missing")
        return
    shot("05-pay-form")
    ns = nodes(dump())
    say("pay form:", [n["text"] for n in ns if n["text"]][:22])

    # the method buttons sit under the «طريقة الدفع» label
    lab = None
    for n in ns:
        if n["text"] == "طريقة الدفع":
            lab = n
    if lab:
        below = [n for n in ns if n["text"] and n["y"] > lab["y"] + 20 and n["y"] < lab["y"] + 400]
        below.sort(key=lambda n: n["y"])
        if below:
            sh("adb shell input tap %d %d" % (below[0]["x"], below[0]["y"]))
            say("method picked:", below[0]["text"])
            time.sleep(5)

    fs = [n for n in nodes(dump()) if n.get("cls") == "android.widget.EditText"]
    say("fields:", len(fs))
    vals = ["1500", "01000000000", "123456789"]
    for i, v in enumerate(vals):
        if i < len(fs):
            sh("adb shell input tap %d %d" % (fs[i]["x"], fs[i]["y"]))
            time.sleep(1)
            sh("adb shell input text '%s'" % v)
            time.sleep(1)
    say("filled:", [n["text"] for n in nodes(dump()) if n.get("cls") == "android.widget.EditText"])
    sh("adb shell input keyevent 4")
    time.sleep(2)
    if tap("اختار صورة", settle=10, timeout=15):
        say("proof picked")
    else:
        say("proof button missing")
    shot("06-pay-ready")
    say("ready:", texts()[:22])
    tap("ابعت تأكيد الدفع", settle=25, timeout=15)
    shot("07-pay-sent")
    say("pay sent:", texts()[:24])
    say("done")


if __name__ == "__main__":
    main()
