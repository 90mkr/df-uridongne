"""KRIC 도시철도 전체노선정보 열림 확인 (11-30)"""
import os, json, urllib.request, urllib.parse
K = os.environ.get("KRIC_KEY", "").strip()
print("열쇠 길이", len(K))
def get(q):
    u = "https://openapi.kric.go.kr/openapi/trainUseInfo/subwayRouteInfo?" + urllib.parse.urlencode(dict(serviceKey=K, format="json", **q))
    try:
        return urllib.request.urlopen(u, timeout=30).read().decode("utf-8", "replace")
    except Exception as e:
        return "ERR " + str(e)
for w in ["01", "02", "03", "04", "05"]:
    t = get({"mreaWideCd": w})
    try:
        d = json.loads(t); b = d.get("body") or []
        lines = sorted({(x.get("lnCd"), x.get("routNm")) for x in b})
        print(w, "역", len(b), "노선", lines[:30], "| 첫 줄", json.dumps(b[:1], ensure_ascii=False))
        if not b: print("   원문", t[:300])
    except Exception:
        print(w, "원문", t[:300])
