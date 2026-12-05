#!/usr/bin/env python3
"""아이폰 배포 서명 (12-06) — 등록된 개발 기기가 없어서 자동 서명이 안 되므로
제작할 때마다 앱스토어 커넥트 키로 배포용 인증서·프로필을 잠깐 만들고, 끝나면 지운다.
  python3 tool/ios_sign.py make   → 인증서·프로필 만들어 키체인에 넣고 $GITHUB_ENV 에 이름 기록
  python3 tool/ios_sign.py clean  → 이번에 만든 프로필·인증서 지우기
"""
import base64, json, os, subprocess, sys, time, pathlib, urllib.request
import jwt  # pyjwt

KID, ISS = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
KEY = pathlib.Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{KID}.p8"
BUNDLE = "kr.designfeel.dongne"
PROFILE = "dongne appstore ci"
W = pathlib.Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "sign"
W.mkdir(parents=True, exist_ok=True)
STATE = W / "state.json"


def api(method, path, body=None):
    tok = jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                     KEY.read_text(), algorithm="ES256", headers={"kid": KID, "typ": "JWT"})
    req = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/" + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print("앱스토어 커넥트 응답 오류:", e.code, e.read().decode()[:800])
        raise


def sh(*a):
    subprocess.run(a, check=True)


def make():
    # 같은 이름의 지난 프로필이 남아 있으면 지움
    for p in api("GET", "profiles?filter[name]=" + urllib.parse.quote(PROFILE))["data"]:
        api("DELETE", f"profiles/{p['id']}")
    key, csr = W / "dist.key", W / "dist.csr"
    sh("openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", str(key), "-out", str(csr),
       "-subj", "/CN=dongne ci/O=Won O Park/C=KR")
    csr_txt = "".join(l for l in csr.read_text().splitlines() if "-----" not in l)
    cert = api("POST", "certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": csr_txt}}})["data"]
    der = W / "dist.cer"
    der.write_bytes(base64.b64decode(cert["attributes"]["certificateContent"]))
    pem = W / "dist.pem"
    sh("openssl", "x509", "-inform", "DER", "-in", str(der), "-out", str(pem))
    p12 = W / "dist.p12"
    sh("openssl", "pkcs12", "-export", "-legacy", "-inkey", str(key), "-in", str(pem), "-out", str(p12), "-passout", "pass:ci")
    kc = str(W / "ci.keychain-db")
    sh("security", "create-keychain", "-p", "ci", kc)
    sh("security", "set-keychain-settings", "-lut", "3600", kc)
    sh("security", "unlock-keychain", "-p", "ci", kc)
    sh("security", "import", str(p12), "-k", kc, "-P", "ci", "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    sh("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", "ci", kc)
    cur = subprocess.run(["security", "list-keychains", "-d", "user"], capture_output=True, text=True).stdout.split()
    sh("security", "list-keychains", "-d", "user", "-s", kc, *[c.strip('"') for c in cur])
    bid = api("GET", "bundleIds?filter[identifier]=" + BUNDLE)["data"]
    bid = [b for b in bid if b["attributes"]["identifier"] == BUNDLE][0]["id"]
    prof = api("POST", "profiles", {"data": {"type": "profiles", "attributes": {"name": PROFILE, "profileType": "IOS_APP_STORE"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
                          "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})["data"]
    d = pathlib.Path.home() / "Library/MobileDevice/Provisioning Profiles"
    d.mkdir(parents=True, exist_ok=True)
    (d / f"{prof['attributes']['uuid']}.mobileprovision").write_bytes(base64.b64decode(prof["attributes"]["profileContent"]))
    STATE.write_text(json.dumps({"cert": cert["id"], "profile": prof["id"]}))
    print("배포 서명 준비 끝 — 인증서", cert["id"], "프로필", PROFILE)


def clean():
    if not STATE.exists():
        return
    s = json.loads(STATE.read_text())
    for kind in ("profiles", "certificates"):
        i = s["profile" if kind == "profiles" else "cert"]
        try:
            api("DELETE", f"{kind}/{i}")
        except Exception:
            pass
    print("이번에 만든 인증서·프로필 지움")


import urllib.parse  # noqa: E402
{"make": make, "clean": clean}[sys.argv[1]]()
