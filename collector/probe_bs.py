import os, json, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
key = K if "%" in K else urllib.parse.quote(K, safe="")
B = "https://apis.data.go.kr/B551542/trainTime/getTrainTime"
def go(p):
    u = B + "?serviceKey=" + key + "&" + urllib.parse.urlencode(p)
    try:
        d = json.loads(urllib.request.urlopen(u, timeout=30).read().decode())
        b = d.get("body") or (d.get("response") or {}).get("body") or {}
        it = (b.get("items") or {}).get("item") or []
        if isinstance(it, dict): it = [it]
        print("BS", p, "→", len(it), sorted({x.get("updown") for x in it}), [x.get("arrtime") for x in it[:1]], [x.get("arrtime") for x in it[-1:]], {k: v for k, v in b.items() if k != "items"})
    except Exception as e:
        print("BS", p, "ERR", e)
base = dict(act="json", scode="119", day="1", stime="0500", etime="2359")
for ex in [dict(updown="0", enum="999"), dict(updown="0", numOfRows="999"), dict(updown="0", numOfRows="999", pageNo="2"), dict(updown="1", numOfRows="999"), dict(updown="0", enum="10", pageNo="2"), dict(updown="0")]:
    go({**base, **ex})
