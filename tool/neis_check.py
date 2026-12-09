# 나이스 열쇠가 살아 있는지만 확인 (결과 코드·건수만 적음 — 응답 본문·열쇠는 적지 않음)
import json, os, urllib.parse, urllib.request
K = os.environ.get("NEIS_KEY", "").strip()
out = {"key_len": len(K)}
for op, q in [("schoolInfo", {"ATPT_OFCDC_SC_CODE": "E10", "SD_SCHUL_CODE": "7310078"}),
              ("mealServiceDietInfo", {"ATPT_OFCDC_SC_CODE": "E10", "SD_SCHUL_CODE": "7341045", "MLSV_FROM_YMD": "20261201", "MLSV_TO_YMD": "20261209"}),
              ("hisTimetable", {"ATPT_OFCDC_SC_CODE": "E10", "SD_SCHUL_CODE": "7310078", "AY": "2026", "GRADE": "1", "TI_FROM_YMD": "20261207", "TI_TO_YMD": "20261209"})]:
    p = {"Type": "json", "pIndex": 1, "pSize": 100, "KEY": K, **q}
    try:
        j = json.loads(urllib.request.urlopen("https://open.neis.go.kr/hub/" + op + "?" + urllib.parse.urlencode(p), timeout=30).read().decode())
        if op in j:
            head = j[op][0]["head"]
            out[op] = {"code": head[1]["RESULT"]["CODE"], "total": head[0]["list_total_count"], "rows": len(j[op][1]["row"])}
        else:
            out[op] = {"code": j.get("RESULT", {}).get("CODE"), "msg": j.get("RESULT", {}).get("MESSAGE", "")[:60]}
    except Exception as e:
        out[op] = {"err": type(e).__name__}
print(json.dumps(out, ensure_ascii=False))
open("neis-check.json", "w").write(json.dumps(out, ensure_ascii=False, indent=1))
