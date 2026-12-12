#!/usr/bin/env python3
"""Finishes the half-done unban: the account is BANNED, the unban screen is filled, tap the button."""
import ban_driver as bd


def main():
    bd.sh("adb shell am force-stop %s" % bd.PACKAGE)
    bd.sh("adb shell am start -W -n %s/.MainActivity" % bd.PACKAGE)
    import time
    time.sleep(10)
    bd.dismiss_anr()
    bd.shot("01-launch")
    if not bd.find("تسجيل الدخول", exact=True, timeout=20):
        print("no login screen", flush=True)
        return
    bd.type_field(0, bd.EMAIL)
    bd.type_field(1, bd.PASSWORD)
    b = bd.find("تسجيل الدخول", exact=True, timeout=10)
    if b:
        bd.tap(b)
    time.sleep(10)
    n = bd.find("تمام", exact=True, timeout=8)
    if n:
        bd.tap(n)
        time.sleep(4)
    if not bd.open_parent():
        bd.shot("02-parent-missing")
        return
    bd.shot("02-parent-banned")
    n = bd.find_last("فك الحظر")
    if not n:
        print("no unban button", flush=True)
        bd.shot("03-no-unban-button")
        return
    bd.tap(n)
    time.sleep(2)
    bd.type_field(0, bd.REASON)
    bd.shot("03-unban-form")
    b = bd.find_last("أكّد فك الحظر")
    if b:
        bd.tap(b)
    time.sleep(3)
    if not bd.find("تأكيد", exact=True, timeout=15):
        print("no step-up prompt", flush=True)
        bd.shot("04-stepup-missing")
        return
    bd.type_field(0, bd.PASSWORD)
    b = bd.find("تأكيد", exact=True, timeout=10)
    if b:
        bd.tap(b)
    time.sleep(8)
    bd.shot("05-after-unban")
    if bd.open_parent():
        bd.shot("06-parent-after")


if __name__ == "__main__":
    main()
