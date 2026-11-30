import os, urllib.request, urllib.parse, re
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
key = K if "%" in K else urllib.parse.quote(K, safe="")
def go(base, path, p):
    u = base + path + "?serviceKey=" + key + "&" + urllib.parse.urlencode(p)
    try:
        t = urllib.request.urlopen(u, timeout=30).read().decode()
    except urllib.error.HTTPError as e:
        t = f"HTTP {e.code} " + e.read().decode()[:300]
    except Exception as e:
        t = "ERR " + str(e)
    print("BSBUS", path, p, "→", t[:1800].replace("\n", " "))
    return t
B = "https://apis.data.go.kr/6260000/BusanBIMS/"
t = go(B, "busStopList", dict(bstopnm="동래래미안", numOfRows=5, pageNo=1))
ids = re.findall(r"<bstopid>(\d+)</bstopid>", t)
if ids:
    go(B, "stopArrByBstopid", dict(bstopid=ids[0]))
    go(B, "stopArrByBstopid", dict(bstopid=ids[0], _type="json"))
T = "https://apis.data.go.kr/1613000/BusSttnInfoInqireService/getCrdntPrxmtSttnList"
go(T, "", dict(gpsLati="35.2066", gpsLong="129.0865", numOfRows=3, pageNo=1, _type="json"))
