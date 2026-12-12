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



def scroll_find(needle, tries=5, exact=False):
    """Find a node, scrolling the form up when it is below the fold."""
    for _ in range(tries):
        n = find(needle, timeout=3, exact=exact)
        if n:
            return n
        sh("adb shell input swipe 540 1800 540 900 400")
        time.sleep(2)
    return None


def scroll_tap(needle, settle=8, exact=False):
    n = scroll_find(needle, exact=exact)
    if not n:
        print("missing after scroll:", needle, flush=True)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(settle)
    return True


def main():
    """Signs in, opens payments, fills the claim form, uploads the asset proof, submits."""
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=120):
        shot("01-never-loaded")
        return
    if not tap("الخدمات", settle=10, timeout=20):
        shot("02-no-services"); return
    if not tap("المدفوعات", settle=15, timeout=15):
        shot("03-no-payments"); return
    shot("03-payments")
    if not tap("ادفع دلوقتي", settle=8, timeout=15):
        shot("04-no-pay-button"); return
    shot("04-form")
    if scroll_tap("اختار صورة", settle=14):
        shot("05-proof-uploaded")
    else:
        shot("05-no-proof-button")
    fields = [n for n in nodes(dump()) if "EditText" in n["cls"]]
    print("fields:", len(fields), flush=True)
    # Fill by what each field currently holds, not by position: the amount is prefilled from the
    # server, and a tap on the wrong index silently leaves a required field empty.
    def fill_field(want, value):
        """Type into the first empty field and verify it took, retrying a few times."""
        for attempt in range(4):
            fields_now = [n for n in nodes(dump()) if "EditText" in n["cls"]]
            empty = [f for f in fields_now if not (f["text"] or "").strip()]
            if not empty:
                print("no empty field left for", want, flush=True)
                return False
            f = empty[0]
            sh("adb shell input tap %d %d" % (f["x"], f["y"]))
            time.sleep(1)
            sh("adb shell input text '%s'" % value)
            time.sleep(2)
            after = [n for n in nodes(dump()) if "EditText" in n["cls"]]
            if any(value in (n["text"] or "") for n in after):
                print("filled", want, flush=True)
                return True
            print("retry", want, "attempt", attempt + 1, flush=True)
        return False

    fill_field("sender", "01000000000")
    fill_field("reference", "SAMPLE-0001")
    print("values:", [(n["text"] or "") for n in nodes(dump()) if "EditText" in n["cls"]], flush=True)
    # No BACK here: with no keyboard up it leaves the form, which is how an earlier run ended
    # back on the payments screen with nothing submitted.
    time.sleep(2)
    shot("06-form-filled")
    if scroll_tap("ابعت تأكيد الدفع", settle=18):
        shot("07-after-submit")
    else:
        shot("07-no-submit-button")
    print("texts:", [n["text"] for n in nodes(dump())][:25], flush=True)
    print("---- NemoPay ----", flush=True)
    print((sh("adb logcat -d -s NemoPay").stdout or "(none)")[-1500:], flush=True)


if __name__ == "__main__":
    main()
