#!/usr/bin/env python3
"""앱스토어 커넥트에 아이폰 스크린샷 올리기 (12-06) — store/ios/*.png 를 이름 순서대로
한국어 「iOS 앱 버전」(제출 준비 중)의 6.9인치(APP_IPHONE_67) 칸에 넣는다. 있던 스크린샷은 지우고 새로 올림."""
import glob, hashlib, json, os, time, urllib.request, urllib.parse
import jwt

KID, ISS = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
KEY = open(os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{KID}.p8")).read()
APP = "6843362080"


def api(method, path, body=None, full=None):
    tok = jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                     KEY, algorithm="ES256", headers={"kid": KID, "typ": "JWT"})
    url = full or "https://api.appstoreconnect.apple.com/v1/" + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print("오류", e.code, e.read().decode()[:1000])
        raise


vers = api("GET", f"apps/{APP}/appStoreVersions?filter[platform]=IOS")["data"]
ver = [v for v in vers if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")][0]
print("버전", ver["attributes"]["versionString"], ver["attributes"]["appStoreState"])
locs = api("GET", f"appStoreVersions/{ver['id']}/appStoreVersionLocalizations")["data"]
loc = [l for l in locs if l["attributes"]["locale"].startswith("ko")][0]
sets = api("GET", f"appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
st = [s for s in sets if s["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"]
if st:
    st = st[0]
    for sc in api("GET", f"appScreenshotSets/{st['id']}/appScreenshots")["data"]:
        api("DELETE", f"appScreenshots/{sc['id']}")
else:
    st = api("POST", "appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
        "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
for f in sorted(glob.glob("store/ios/*.png")):
    b = open(f, "rb").read()
    sc = api("POST", "appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(b)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": st["id"]}}}}})["data"]
    for op in sc["attributes"]["uploadOperations"]:
        part = b[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], method=op["method"], data=part, headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    api("PATCH", f"appScreenshots/{sc['id']}", {"data": {"type": "appScreenshots", "id": sc["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(b).hexdigest()}}})
    print("올림", f)
print("스크린샷 올리기 끝")
