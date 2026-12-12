#!/usr/bin/env python3
"""Signs in, opens the payments screen, photographs it, then the pay placeholder and back."""
import os
import re
import subprocess
import time

SHOTS = "shots"
PKG = os.environ.get("PACKAGE", "com.nemo.kids.connect")
ACTIVITY = "com.nemo.kids.connect.compose.ComposeActivity"
PKG = os.environ.get("PACKAGE", "com.nemo.kids.connect")
ACTIVITY = "com.nemo.kids.connect.compose.ComposeActivity"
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


def by_tag(tag, timeout=20):
    """Address a control by its testTag, which Compose exposes as resource-id."""
    end = time.time() + timeout
    while time.time() < end:
        for n in nodes(dump()):
            if tag in (n.get("res") or ""):
                return n
        time.sleep(1)
    return None


def type_tag(tag, value):
    n = by_tag(tag)
    if not n:
        print("missing tag", tag, flush=True)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(1)
    sh("adb shell input text '%s'" % value)
    time.sleep(2)
    now = by_tag(tag, timeout=5)
    ok = now is not None and value in (now.get("text") or "")
    print("typed", tag, "ok" if ok else "FAILED", repr((now or {}).get("text")), flush=True)
    return ok


def tap_tag(tag, settle=8):
    n = by_tag(tag)
    if not n:
        # the form scrolls; bring the control into view and look again
        sh("adb shell input swipe 540 1700 540 900 400")
        time.sleep(2)
        n = by_tag(tag, timeout=8)
    if not n:
        print("missing tag after scroll", tag, flush=True)
        return False
    sh("adb shell input tap %d %d" % (n["x"], n["y"]))
    time.sleep(settle)
    return True


def main():
    """Launch with the debug prefill extra, open the form, press the real submit."""
    os.makedirs(SHOTS, exist_ok=True)
    type_into(0, EMAIL)
    type_into(1, PASSWORD)
    sh("adb shell input keyevent 4")
    time.sleep(1)
    tap("دخول", settle=0, exact=True, last=True)
    if not find("أهلاً", timeout=120):
        shot("01-never-loaded"); return
    if not tap("الخدمات", settle=10, timeout=20):
        shot("02-no-services"); return
    if not tap("المدفوعات", settle=15, timeout=15):
        shot("03-no-payments"); return
    if not tap("ادفع دلوقتي", settle=10, timeout=15):
        shot("04-no-pay-button"); return
    shot("04-form-prefilled")
    # the proof still goes through the real upload path; only typing was skipped
    for _ in range(3):
        if find("اختار صورة", timeout=2):
            break
        sh("adb shell input swipe 540 1700 540 900 400")
        time.sleep(2)
    if tap("اختار صورة", settle=14, timeout=10):
        shot("05-proof-uploaded")
    else:
        shot("05-no-proof-button")
    for _ in range(3):
        if find("ابعت تأكيد الدفع", timeout=2):
            break
        sh("adb shell input swipe 540 1700 540 900 400")
        time.sleep(2)
    if tap("ابعت تأكيد الدفع", settle=20, timeout=10):
        shot("06-after-submit")
    else:
        shot("06-no-submit-button")
    print("texts:", [n["text"] for n in nodes(dump())][:30], flush=True)
    print("---- NemoPay ----", flush=True)
    print((sh("adb logcat -d -s NemoPay").stdout or "(none)")[-1500:], flush=True)


if __name__ == "__main__":
    main()
