"""역 정보 페이지용 자료 시험 (12-14) — XFER_PROBE 가 켜졌을 때만 돈다."""
import json, os, urllib.parse, urllib.request
if not os.environ.get("XFER_PROBE"):
    raise SystemExit(0)
D = os.environ.get("DATA_GO_KR_KEY", "").strip()
def get(u):
    try:
        return urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=25).read().decode("utf-8", "replace")
    except Exception as e:
        return "ERR " + repr(e)[:100]
for op in ["inout/getFstExit", "facility/getFcElvtr", "facility/getFcRstrm", "facility/getFcEsctr", "facility/getFcWhcllft",
           "facility/getFcNrsrm", "facility/getFcFdrm", "facility/getFcBbyrm", "facility/getFcAtm", "facility/getFcLckr",
           "facility/getFcDsppl", "facility/getFcCvlsvc", "facility/getFcMvwlk", "facility/getFcExit", "inout/getExit", "inout/getExitInfo"]:
    q = urllib.parse.urlencode({"serviceKey": D, "dataType": "JSON", "pageNo": 1, "numOfRows": 1})
    t = get(f"https://apis.data.go.kr/B553766/{op}?{q}")
    try:
        b = json.loads(t)["response"]["body"]
        print("== OK", op, "total", b.get("totalCount"), json.dumps(b["items"]["item"][0], ensure_ascii=False)[:900])
    except Exception:
        print("== X ", op, t[:120].replace("\n", " "))
