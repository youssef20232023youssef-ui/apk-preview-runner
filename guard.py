#!/usr/bin/env python3
"""Harness guard: prove the app is in front and drawing its own text before any frame counts."""
import re
import subprocess
import sys
import time


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


def foreground():
    """Every package named in the focus lines. The focus line can still name the launcher for a
    frame after the app draws, so the marker text is the primary proof and this is the second."""
    out = sh("adb shell dumpsys window | grep -m4 -E 'mCurrentFocus|mFocusedApp'").stdout or ""
    pkgs = re.findall(r"([A-Za-z0-9_.]+)/[A-Za-z0-9_.$]+", out)
    return pkgs, out.strip()


def dump_text():
    for _ in range(3):
        sh("adb shell uiautomator dump /sdcard/ui.xml")
        sh("adb pull /sdcard/ui.xml /tmp/guard-ui.xml")
        try:
            xml = open("/tmp/guard-ui.xml", encoding="utf-8").read()
            return " ".join(t for t in re.findall(r'\stext="([^"]*)"', xml) if t.strip())
        except FileNotFoundError:
            time.sleep(1)
    return ""


def main():
    marker = sys.argv[1]
    wait = int(sys.argv[2]) if len(sys.argv) > 2 else 60
    end = time.time() + wait
    pkgs = []
    seen = ""
    while time.time() < end:
        pkgs, focus = foreground()
        seen = dump_text()
        if any(p.startswith("com.nemo") for p in pkgs) and marker in seen:
            print("HARNESS OK: foreground %s, marker %r present" % (pkgs, marker), flush=True)
            return 0
        time.sleep(3)
    print("HARNESS FAILURE: foreground %r, marker %r absent" % (pkgs, marker), flush=True)
    print("text on screen: %r" % seen[:300], flush=True)
    print("focus: %s" % foreground()[1], flush=True)
    crash = sh("adb logcat -d -b crash | tail -30").stdout or "(empty)"
    print("crash buffer: %s" % crash[-1200:], flush=True)
    return 2


if __name__ == "__main__":
    sys.exit(main())
