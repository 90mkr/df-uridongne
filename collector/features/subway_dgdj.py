"""대구·대전 지하철 역별 시간표 (대표님 12-01 「대구는 아직인가요」)

  · 역 순서: kric_routes.json (subway_kric.py, 레일포털 도시철도 전체노선정보)
  · 역 번호: 레일포털 자료실 「운영기관_역사_코드정보_2026.11.01.xlsx」
  · 시간: KRIC 「열차별 운행시각표」 trainUseInfo/subwayTimetable (평일 8 · 토 7 · 휴일 9)
  · 방향: 같은 열차번호가 다음 역에 더 늦게 오면 번호 큰 쪽(D), 아니면 U
  · 열쇠는 깃허브 비밀(KRIC_KEY)에만. 주 1회 (시간표는 자주 안 바뀜)

저장: web/data/subway/<dg|dj>/<역번호>.json + idx.json — 부산·광주(subway_metro.py)와 같은 모양이라 앱이 그대로 읽는다
"""
import json
import os
import re
import sys
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402

KEY = os.environ.get("KRIC_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway")
CODE_URL = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"
CITIES = {"dg": ("DG", "03"), "dj": ("DJ", "05")}  # 폴더: (운영기관, KRIC 권역)
UA = {"User-Agent": "Mozilla/5.0 (needskok collector)"}


def get(url, timeout=40):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read()


def nm(s):
    n = re.sub(r"\(.*?\)|\s", "", str(s or ""))
    return n[:-1] if len(n) > 2 and n.endswith("역") else n


_tc = {}


def times(op, ln, stin, day):
    """{열차번호: hhmm} (자정 넘은 열차는 24시 넘게)"""
    k = (op, ln, stin, day)
    if k in _tc:
        return _tc[k]
    q = urllib.parse.urlencode({"serviceKey": KEY, "format": "json", "railOprIsttCd": op, "dayCd": day, "lnCd": ln, "stinCd": stin})
    rows = []
    for _ in range(3):
        try:
            rows = json.loads(get(f"https://openapi.kric.go.kr/openapi/trainUseInfo/subwayTimetable?{q}").decode("utf-8", "replace")).get("body") or []
            break
        except Exception:  # noqa: BLE001
            continue
    out = {}
    for r in rows:
        t = re.sub(r"\D", "", str(r.get("dptTm") or r.get("arvTm") or ""))[:4]
        if len(t) == 4 and t != "0000":
            if int(t[:2]) < 3:
                t = f"{int(t[:2]) + 24}{t[2:]}"
            out[str(r.get("trnNo", ""))] = t
    _tc[k] = out
    return out


def main():
    if not KEY:
        print("KRIC_KEY 없음 — 건너뜀")
        return
    try:
        kr = json.load(open(os.path.join(OUT, "kric_routes.json"), encoding="utf-8"))["regions"]
    except Exception:  # noqa: BLE001
        print("kric_routes.json 없음 — subway_kric 먼저")
        return
    rows = next(iter(sheets(get(CODE_URL, 60)).values()))
    ix = {h: i for i, h in enumerate(rows[0])}
    code = {}  # (op, ln, 역이름) → 역번호
    for r in rows[1:]:
        try:
            code[(r[ix["RAIL_OPR_ISTT_CD"]], r[ix["LN_CD"]], nm(r[ix["STIN_NM"]]))] = r[ix["STIN_CD"]]
        except (IndexError, KeyError):
            continue
    for city, (op, reg) in CITIES.items():
        stations, idx = {}, {}
        for line in kr.get(reg, []):
            if line.get("op") != op:
                continue
            ln = line["ln"]
            for route in line["routes"]:
                names = [nm(n) for n in route["st"]]
                codes = [code.get((op, ln, n)) for n in names]
                for i, (n, c) in enumerate(zip(names, codes)):
                    if not c:
                        continue
                    st = stations.setdefault(c, {"n": n, "l": f"{ln}호선", "tt": {}, "nb": [names[i - 1] if i else "", names[i + 1] if i + 1 < len(names) else ""]})
                    idx[f"{n}|{ln}"] = c
                    for day, dc in (("01", "8"), ("02", "7"), ("03", "9")):
                        here = times(op, ln, c, dc)
                        if not here:
                            continue
                        nxt = times(op, ln, codes[i + 1], dc) if i + 1 < len(codes) and codes[i + 1] else {}
                        prv = times(op, ln, codes[i - 1], dc) if i and codes[i - 1] else {}
                        for trn, t in here.items():
                            if trn in nxt and nxt[trn] >= t:
                                d, dest = "D", names[-1]
                            elif trn in prv and prv[trn] >= t:
                                d, dest = "U", names[0]
                            elif i + 1 == len(names):
                                d, dest = "U", names[0]  # 끝역에서 떠나는 열차는 반대로
                            elif i == 0:
                                d, dest = "D", names[-1]
                            else:
                                continue
                            st["tt"].setdefault(f"{day}{d}", []).append([t, dest])
        n = 0
        d = os.path.join(OUT, city)
        os.makedirs(d, exist_ok=True)
        for c, st in stations.items():
            if not st["tt"]:
                continue
            for k in st["tt"]:
                st["tt"][k] = [list(x) for x in sorted({tuple(x) for x in st["tt"][k]})]
            with open(os.path.join(d, f"{c}.json"), "w", encoding="utf-8") as f:
                json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
            n += 1
        if n:
            with open(os.path.join(d, "idx.json"), "w", encoding="utf-8") as f:
                json.dump(idx, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
        print(f"== {city}: 역 {len(stations)}곳 중 시간표 {n}곳")


if __name__ == "__main__":
    main()
