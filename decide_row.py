#!/usr/bin/env python3
"""Decide a payment through the API, as a second admin client would.

The point is not the decision: it is that the app on the emulator is holding the same row open
on its reject screen while somebody else decides it. Then the confirm is refused for the true
reason, with the network perfectly fine.
"""
import base64, hashlib, hmac, json, os, sys, time, urllib.request, uuid

URL = ("https://script.google.com/macros/s/"
       "AKfycbyJI-sNXhLFeqq84cKKS6PCdYKKg35buydGL0kmdKwDgm_WhyW5kSPVIWhaGmC8Fu_0/exec")
APP = "admin"
VC = 28


def post(body):
    req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def login():
    user = os.environ.get("NEMO_ADMIN_USER") or ""
    pw = os.environ.get("NEMO_ADMIN_PASS") or ""
    if not user or not pw:
        print("DECIDE_ABORT no admin credential in the environment")
        sys.exit(2)
    # The app's own door for staff: one field takes the username or the email, plus a device name.
    r = post({"action": "staff.login", "apiVersion": 1,
              "client": {"app": APP, "versionCode": VC, "platform": "android", "lang": "ar"},
              "payload": {"username": user, "password": pw, "device": "harness"}})
    if not r.get("ok"):
        print("DECIDE_ABORT staff.login " + json.dumps(r.get("error") or {}))
        sys.exit(2)
    d = r["data"]
    return d["token"], d["sessionKey"]


def signed(action, payload, tok, key):
    ps = json.dumps(payload, separators=(",", ":"), ensure_ascii=False)
    rid, ts, nonce = str(uuid.uuid4()), str(int(time.time() * 1000)), str(uuid.uuid4())
    mat = "\n".join([action, rid, ts, nonce, hashlib.sha256(ps.encode()).hexdigest()])
    sig = base64.b64encode(hmac.new(key.encode(), mat.encode(), hashlib.sha256).digest()).decode()
    return post({"action": action, "apiVersion": 1, "requestId": rid, "token": tok, "ts": ts,
                 "nonce": nonce, "sig": sig,
                 "client": {"app": APP, "versionCode": VC, "platform": "android", "lang": "ar"},
                 "payload": json.loads(ps), "payloadStr": ps})


if __name__ == "__main__":
    pid = sys.argv[1]
    print("DECIDE_START " + time.strftime("%H:%M:%S", time.gmtime()) + "Z")
    tok, key = login()
    r = signed("admin.payments.review",
               {"paymentId": pid, "decision": "REJECT", "rejectReasonCode": "WRONG_AMOUNT"},
               tok, key)
    print("DECIDE_END " + time.strftime("%H:%M:%S", time.gmtime()) + "Z")
    print("DECIDE_RESULT " + ("OK " + json.dumps(r.get("data"), ensure_ascii=False)
                             if r.get("ok") else json.dumps(r.get("error") or {})))
