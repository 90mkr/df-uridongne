# 국가교통정보센터 열쇠 확인 (12-10) — 결과 수·이름·영상 주소 모양만 적음, 열쇠는 적지 않음
import json, os, urllib.parse, urllib.request, time
K = os.environ.get("ITS_KEY", "").strip()
print("key_len", len(K))
def get(path, q):
    q = {"apiKey": K, **q}
    u = "https://openapi.its.go.kr:9443/" + path + "?" + urllib.parse.urlencode(q)
    try:
        r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0 needzkok"}), timeout=40)
        return r.status, r.read().decode("utf-8", "replace")
    except Exception as e:
        return "ERR", repr(e)[:300]
box = {"minX": 126.55, "maxX": 126.80, "minY": 37.33, "maxY": 37.50}  # 송도·인천 남부
for typ in ("ex", "its"):
    for ct in ("4", "1"):
        st, b = get("cctvInfo", {"type": typ, "cctvType": ct, "getType": "json", **box})
        print("cctv", typ, ct, st, len(b))
        try:
            j = json.loads(b); d = j.get("response", j).get("data", [])
            if isinstance(d, dict): d = [d]
            print("  count", len(d))
            for x in d[:4]:
                url = x.get("cctvurl", "")
                print("  -", x.get("cctvname"), x.get("coordx"), x.get("coordy"), x.get("cctvformat"), url[:45] + "…", len(url))
            if d and ct == "4":
                u = d[0]["cctvurl"]
                try:
                    r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=20)
                    body = r.read(300).decode("utf-8", "replace")
                    print("  play", r.status, r.headers.get("Content-Type"), r.headers.get("Access-Control-Allow-Origin"), body[:120].replace("\n", " | "))
                except Exception as e:
                    print("  play ERR", repr(e)[:200])
        except Exception as e:
            print("  parse", repr(e)[:200], b[:200])
# 전국 한 번에 몇 개?
st, b = get("cctvInfo", {"type": "all", "cctvType": "4", "getType": "json", "minX": 124, "maxX": 132, "minY": 33, "maxY": 39})
try:
    d = json.loads(b)["response"]["data"]; print("nation all", len(d), len(b))
except Exception as e:
    print("nation", st, len(b), b[:200])
# 돌발
st, b = get("eventInfo", {"type": "all", "eventType": "all", "getType": "json", **box})
print("event", st, len(b), b[:600])
