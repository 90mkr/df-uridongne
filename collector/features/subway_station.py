"""역 정보 페이지 자료 — 역 안 화장실·엘리베이터·수유실·물품보관함·ATM·빠른 하차 (대표님 12-14 「전부 시작」)

  · 서울교통공사 (공공데이터포털 B553766, DATA_GO_KR_KEY) — 1~8호선 역. 12-14 시험에서 바로 받아짐
      facility/getFcRstrm 화장실 · getFcElvtr 엘리베이터 · getFcNrsrm 수유실 · getFcLckr 물품보관함 · getFcAtm ATM
      inout/getFstExit 빠른 하차 (방향별 몇-몇 칸이 엘리베이터·에스컬레이터와 가까운지)
  · 전국(철도산업정보센터 KRIC 역 편의시설)은 레일포털 활용 신청이 승인되면 같은 파일에 더함 (12-14: 「등록되지 않은 서비스키」)
  · 주 1회 (시설은 자주 안 바뀜)

저장 파일  web/data/subway/station_info.json
  {"updated", "src", "st": {"강남": {"wc": [...], "ev": [...], "nr": [...], "lk": [...], "atm": [...], "fx": [...]}}}
"""
import json
import os
import re
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway", "station_info.json")
API = "https://apis.data.go.kr/B553766/"
KST = timezone(timedelta(hours=9))


def nm(s):
    s = re.sub(r"\(.*?\)", "", s or "").replace(" ", "").strip()
    return s[:-1] if len(s) > 2 and s.endswith("역") else s


def fetch(op):
    out, page = [], 1
    while page < 40:
        q = urllib.parse.urlencode({"serviceKey": KEY, "dataType": "JSON", "pageNo": page, "numOfRows": 500})
        for t in range(3):
            try:
                req = urllib.request.Request(f"{API}{op}?{q}", headers={"User-Agent": "Mozilla/5.0 (needskok collector)"})
                body = json.loads(urllib.request.urlopen(req, timeout=40).read().decode("utf-8", "replace"))["response"]["body"]
                break
            except Exception as e:  # noqa: BLE001
                print("  !! 다시", op, page, repr(e)[:80])
                time.sleep(3 + t * 3)
        else:
            return out
        items = (body.get("items") or {}).get("item") or []
        if isinstance(items, dict):
            items = [items]
        out += items
        if len(items) < 500 or len(out) >= int(body.get("totalCount") or 0):
            return out
        page += 1
    return out


def v(x):
    return ("" if x is None else str(x)).strip()


def flr(g, f):  # 지하 B1 → B1, 지상 1 → 1층
    f = v(f)
    if not f:
        return ""
    return f if f.upper().startswith("B") else f"{f}층"


def main():
    if not KEY:
        print("DATA_GO_KR_KEY 없음 — 건너뜀")
        return
    st = {}

    def put(name, k, row):
        n = nm(name)
        if n:
            lst = st.setdefault(n, {}).setdefault(k, [])
            if row not in lst:
                lst.append(row)

    for r in fetch("facility/getFcRstrm"):
        put(r.get("stnNm"), "wc", {"ln": v(r.get("lineNm")), "in": v(r.get("gateInoutSe")) == "내부", "fl": v(r.get("stnFlr")),
                                   "at": v(r.get("dtlPstn")), "ex": v(r.get("vcntEntrcNo")), "kind": v(r.get("rstrmInfo")),
                                   "wh": v(r.get("whlchrAcsPsbltyYn")) == "Y"})
    for r in fetch("facility/getFcElvtr"):
        put(r.get("stnNm"), "ev", {"ln": v(r.get("lineNm")), "at": v(r.get("dtlPstn")), "ex": v(r.get("vcntEntrcNo")),
                                   "out": v(r.get("mngNo")).startswith("외부"),
                                   "fr": flr(r.get("bgngFlrGrndUdgdSe"), r.get("bgngFlr")), "to": flr(r.get("endFlrGrndUdgdSe"), r.get("endFlr")),
                                   "ok": v(r.get("oprtngSitu")) in ("", "M")})
    for r in fetch("facility/getFcNrsrm"):
        put(r.get("stnNm"), "nr", {"ln": v(r.get("lineNm")), "fl": v(r.get("stnFlr")), "ex": v(r.get("exitNo")),
                                   "in": "내" in v(r.get("gateInoutSe") or r.get("gateInotSe")), "hr": v(r.get("utztnHr")), "tel": v(r.get("operInstTelno"))})
    for r in fetch("facility/getFcLckr"):
        put(r.get("stnNm"), "lk", {"ln": v(r.get("lineNm")), "at": v(r.get("lckrDtlLocNm")), "n": r.get("lckrCnt") or 0})
    for r in fetch("facility/getFcAtm"):
        put(r.get("stnNm"), "atm", {"ln": v(r.get("lineNm")), "fl": v(r.get("stnFlr")), "at": v(r.get("dtlPstn")), "hr": v(r.get("utztnPsbltyHr"))})
    for r in fetch("inout/getFstExit"):
        put(r.get("stnNm"), "fx", {"ln": v(r.get("lineNm")), "dir": v(r.get("drtnInfo")), "door": v(r.get("qckgffVhclDoorNo")),
                                   "fac": v(r.get("plfmCmgFac"))})
    n = len(st)
    print("== 역 정보:", n, "역", {k: sum(len(x.get(k, [])) for x in st.values()) for k in ("wc", "ev", "nr", "lk", "atm", "fx")})
    if n < 50:
        print("== 너무 적어 기존 파일 그대로")
        return
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"updated": datetime.now(KST).strftime("%Y-%m-%d %H:%M"), "src": "서울교통공사 편의시설·빠른하차 (공공데이터포털)", "st": st},
                  f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main()
