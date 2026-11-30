import os, json, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
key = K if "%" in K else urllib.parse.quote(K, safe="")
B = "https://apis.data.go.kr/B551542/trainTime/getTrainTime"
def go(p):
    u = B + "?serviceKey=" + key + "&" + urllib.parse.urlencode(p)
    try:
        t = urllib.request.urlopen(u, timeout=30).read().decode()
        d = json.loads(t); b = d.get("body", {}); it = (b.get("items") or {}).get("item") or []
        if isinstance(it, dict): it = [it]
        print(p, "→", len(it), "updowns", sorted({x.get("updown") for x in it}), "times", [x.get("arrtime") for x in it[:2]], [x.get("arrtime") for x in it[-1:]], {k: v for k, v in b.items() if k != "items"})
    except Exception as e:
        print(p, "ERR", e)
base = dict(act="json", scode="119", day="1")
for extra in [dict(updown="0", stime="0500", etime="2359", enum="999"), dict(updown="1", stime="0500", etime="2359", enum="999"),
              dict(updown="1", stime="0800", etime="0900"), dict(updown="0", stime="0800", etime="0900", numOfRows="999"),
              dict(updown="1", stime="0800", etime="0900", enum="50"), dict(updown="0", enum="50", stime="0500", etime="0700"),
              dict(updown="상행", stime="0800", etime="0900"), dict(updown="U", stime="0800", etime="0900"), dict(updown="2", stime="0800", etime="0900")]:
    go({**base, **extra})
