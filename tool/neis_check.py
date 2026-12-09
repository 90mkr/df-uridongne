# 나이스 시간표 모양 확인 (결과 코드·건수·교시 번호만 — 응답 본문·열쇠는 적지 않음)
import json, os, urllib.parse, urllib.request
K = os.environ.get("NEIS_KEY", "").strip()
out = {}
def rows(op, q, key=True):
    p = {"Type": "json", "pIndex": 1, "pSize": 1000 if key else 5, **({"KEY": K} if key else {}), **q}
    j = json.loads(urllib.request.urlopen("https://open.neis.go.kr/hub/" + op + "?" + urllib.parse.urlencode(p), timeout=30).read().decode())
    if op not in j:
        return j.get("RESULT", {}).get("CODE"), []
    return j[op][0]["head"][1]["RESULT"]["CODE"], j[op][1]["row"]
for kind, op, sc in [("초", "elsTimetable", "7341045"), ("중", "misTimetable", "7341285"), ("고", "hisTimetable", "7310078")]:
    for key in (True, False):
        try:
            code, r = rows(op, {"ATPT_OFCDC_SC_CODE": "E10", "SD_SCHUL_CODE": sc, "AY": "2026", "GRADE": "3", "CLASS_NM": "1", "TI_FROM_YMD": "20261207", "TI_TO_YMD": "20261211"}, key)
            days = {}
            for x in r:
                days.setdefault(x.get("ALL_TI_YMD"), []).append(x.get("PERIO"))
            out[f"{kind}{'_key' if key else '_nokey'}"] = {"code": code, "n": len(r), "days": {d: sorted(v) for d, v in days.items()}, "cls": sorted({str(x.get("CLASS_NM")) for x in r})}
        except Exception as e:
            out[f"{kind}{'_key' if key else '_nokey'}"] = {"err": type(e).__name__}
open("neis-check.json", "w").write(json.dumps(out, ensure_ascii=False, indent=1))
