"""부산·광주 지하철 시각표 API 확인 (11-30)"""
import os, json, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
def get(base, q):
    u = base + "?" + urllib.parse.urlencode(dict(serviceKey=K, **q))
    try:
        return urllib.request.urlopen(u, timeout=20).read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return f"HTTP {e.code} " + e.read().decode("utf-8", "replace")[:200]
    except Exception as e:
        return "ERR " + str(e)
B = "https://apis.data.go.kr/B551542/trainTime/getTrainTime"
t = get(B, dict(act="json", scode="101", day="1", updown="0", stime="0800", etime="0900", enum="5"))
print("부산 샘플 하행", get(B, dict(act="json", scode="101", day="1", updown="1", stime="0800", etime="0830", enum="2"))[:500])
names = {}
codes = list(range(95, 135)) + list(range(201, 244)) + list(range(301, 318)) + list(range(401, 415))
for c in codes:
    t = get(B, dict(act="json", scode=str(c), day="1", updown="0", stime="0700", etime="2300", enum="1"))
    try:
        d = json.loads(t)
        items = (d.get("response") or d).get("body", {}).get("items", {})
        it = items.get("item") if isinstance(items, dict) else items
        if isinstance(it, list): it = it[0] if it else None
        if it: names[c] = [it.get("sname"), it.get("line")]
        else:
            t2 = get(B, dict(act="json", scode=str(c), day="1", updown="1", stime="0500", etime="2359", enum="1"))
            d = json.loads(t2); items = (d.get("response") or d).get("body", {}).get("items", {})
            it = items.get("item") if isinstance(items, dict) else items
            if isinstance(it, list): it = it[0] if it else None
            if it: names[c] = [it.get("sname"), it.get("line")]
    except Exception:
        if c in (95, 201): print("부산 원문", c, t[:300])
print("BUSAN_MAP", json.dumps(names, ensure_ascii=False))
G = "https://apis.data.go.kr/B551232/grtcTimetable/timetable"
for q in [dict(), dict(_type="json"), dict(type="json"), dict(pageNo=1, numOfRows=5, type="json")]:
    t = get(G, q)
    print("광주", q, "→", t[:1500].replace("\n", " "))
