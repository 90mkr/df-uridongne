import os, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
key = K if "%" in K else urllib.parse.quote(K, safe="")
def go(path, p):
    u = "https://apis.data.go.kr/6260000/BusanBims/" + path + "?serviceKey=" + key + "&" + urllib.parse.urlencode(p)
    try:
        t = urllib.request.urlopen(u, timeout=30).read().decode()
    except urllib.error.HTTPError as e:
        t = f"HTTP {e.code} " + e.read().decode()[:300]
    except Exception as e:
        t = "ERR " + str(e)
    print("BSBUS", path, p, "→", t[:1500].replace("\n", " "))
    return t
import re
t = go("busStopList", dict(bstopnm="동래래미안", numOfRows=5, pageNo=1, _type="json"))
ids = re.findall(r"<bstopid>(\d+)</bstopid>", t) or re.findall(r'"bstopid":"?(\d+)', t)
if ids:
    go("stopArrByBstopid", dict(bstopid=ids[0], _type="json"))
go("busStopList", dict(bstopnm="명륜", numOfRows=3, pageNo=1))
