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
    """The clickable box behind a tab label. The label node itself reaches below the
    bar's rounded card, so its centre is not a coordinate the bar accepts."""
    want = TABLABEL[slot]
    ns = nodes(dump())
    w, h = [int(v) for v in sh("adb shell wm size").stdout.strip().split()[-1].split("x")]
    labels = [n for n in ns if (n["text"] == want or n["desc"] == want) and n["y"] > h * 0.78]
    if not labels:
        return None
    lab = sorted(labels, key=lambda n: -n["y"])[0]
    say("label", slot, "bounds", lab["x1"], lab["y1"], lab["x2"], lab["y2"])
    boxes = [n for n in ns if n["clickable"] and n["y1"] > h * 0.78
             and n["x1"] <= lab["x"] <= n["x2"]]
    if boxes:
        box = sorted(boxes, key=lambda n: (n["x2"] - n["x1"]) * (n["y2"] - n["y1"]))[0]
        say("box", slot, "bounds", box["x1"], box["y1"], box["x2"], box["y2"])
        return {"x": box["x"], "y": box["y"], "y1": box["y1"], "y2": box["y2"]}
    return lab


def gotab(slot, marker, tries=2):
    for i in range(tries):
        n = tabnode(slot)
        if n:
            global TAB_Y
            cands = []
            if n.get("y2") and n.get("y1"):
                span = n["y2"] - n["y1"]
                cands = [n["y1"] + span * k // 4 for k in (1, 2, 3)]
            if TAB_Y is not None:
                cands = [TAB_Y] + [y for y in cands if abs(y - TAB_Y) > 8]
            else:
                cands = [n["y"]] + cands
            for y in cands:
                sh("adb shell input tap %d %d" % (n["x"], y))
                say("tap", slot, "at", n["x"], y)
                time.sleep(6)
                if find(marker, timeout=7):
                    TAB_Y = y
                    say("tab ok:", slot, "try", i + 1, "y", y)
                    return True
        else:
            w, h = [int(v) for v in sh("adb shell wm size").stdout.strip().split()[-1].split("x")]
            x = {"account": 1, "services": 3, "children": 5, "home": 7}[slot] * w // 8
            for y in (h - 200, h - 260):
                sh("adb shell input tap %d %d" % (x, y))
                say("tap", slot, "by coordinate", x, y)
                time.sleep(6)
                if find(marker, timeout=7):
                    say("tab ok by coordinate:", slot)
                    return True
        say("tab retry:", slot, texts()[:8])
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
    if not find("أهلاً", timeout=80):
        shot("00-login-failed")
        say("LOGIN FAILED")
        return
    time.sleep(5)
    shot("01-home")
    say("home:", texts()[:10])

    # 1. حسابي -> إضافة طفل -> the form
    if not gotab("account", "إضافة طفل"):
        shot("02-no-account")
        say("account unreachable:", texts()[:14])
        return
    shot("02-account")
    if not tap("إضافة طفل", settle=10, timeout=20):
        say("add-child row missing")
        return
    shot("03-form")
    say("form:", texts()[:14])
    type_into(0, "Mariam")
    say("name field:", [n["text"] for n in nodes(dump()) if "EditText" in n["cls"]])
    if tap("اختار التاريخ", settle=6, timeout=15):
        for label in ("OK", "موافق", "حسناً", "تم", "حفظ"):
            if tap(label, settle=4, timeout=5, exact=True):
                say("date ok with", label)
                break
    sh("adb shell input keyevent 4")
    time.sleep(2)
    tap("بنت", settle=3, timeout=8, exact=True)
    shot("04-form-filled")
    say("form filled:", [n["text"] for n in nodes(dump()) if "EditText" in n["cls"]])
    tap("احفظ", settle=18, timeout=15, exact=True)
    shot("05-after-save")
    say("after save:", texts()[:18])

    # 2. the new child listed in أطفالي, then the child's file
    if gotab("children", "Mariam"):
        time.sleep(2)
        shot("06-children")
        say("children:", texts()[:16])
        if tap("Mariam", settle=14, timeout=20):
            shot("07-child-file")
            say("child file:", texts()[:20])
            if tap("الاشتراك والمدفوعات", settle=14, timeout=15):
                shot("08-subscription")
                say("subscription:", texts()[:20])
            sh("adb shell input keyevent 4")
            time.sleep(4)
    else:
        shot("06-no-mariam")
        say("new child not listed:", texts()[:16])

    # 3. a payment claim with a proof file
    if gotab("home", "المدفوعات"):
        if tap("المدفوعات", settle=12, timeout=20):
            shot("09-payments")
            say("payments:", texts()[:16])
            if tap("ادفع دلوقتي", settle=12, timeout=15):
                shot("10-pay-form")
                say("pay form:", texts()[:22])
                n = find("طريقة الدفع", timeout=3)
                if n:
                    sh("adb shell input tap %d %d" % (n["x"], n["y"] + 140))
                    time.sleep(4)
                type_into(0, "1500")
                type_into(1, "01000000000")
                type_into(2, "123456789")
                say("pay fields:", [n["text"] for n in nodes(dump()) if "EditText" in n["cls"]])
                if tap("اختار صورة", settle=8, timeout=15):
                    say("proof picked")
                shot("11-pay-ready")
                tap("ابعت تأكيد الدفع", settle=25, timeout=15)
                shot("12-pay-sent")
                say("pay sent:", texts()[:20])

    # 4. the requests: an absence notice and an early pickup
    if gotab("home", "الطلبات"):
        if tap("الطلبات", settle=12, timeout=20):
            shot("13-requests")
            say("requests:", texts()[:18])
            if tap("إذن غياب", settle=10, timeout=15):
                shot("14-absence-form")
                say("absence form:", texts()[:22])
                sh("adb shell input keyevent 4")
                time.sleep(3)
            if tap("اطلب خروج بدري", settle=10, timeout=15) or tap("استئذان", settle=10, timeout=10):
                shot("15-early-form")
                say("early form:", texts()[:22])
                sh("adb shell input keyevent 4")
                time.sleep(3)

    # 5. حسابي one more time, and the version it carries
    if gotab("account", "الإصدار"):
        shot("16-account")
        say("account:", texts()[:20])
    say("done")


if __name__ == "__main__":
    main()
