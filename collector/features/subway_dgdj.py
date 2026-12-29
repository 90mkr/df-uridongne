"""대구·대전 지하철 역별 시간표 (대표님 12-01 「대구는 아직인가요」)

  · 역 순서: kric_routes.json (subway_kric.py, 레일포털 도시철도 전체노선정보)
  · 역 번호: 레일포털 자료실 「운영기관_역사_코드정보_2026.11.01.xlsx」
  · 시간: KRIC 「열차별 운행시각표」 trainUseInfo/subwayTimetable (평일 8 · 토 7 · 휴일 9)
  · 방향·종착: 열차가 실제로 지나는 역을 이어 셈 (collector/subway_trips.py, 12-29) — 예전엔 모두 노선 끝역행으로 적어
    안심에서 끝나는 대구 1호선 열차도 하양행이었고, 끝역은 들어오는 열차까지 떠나는 열차로 셌음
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
import subway_trips as trips  # noqa: E402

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


def rows_of(op, ln, stin, day):
    """시각표 줄들. 세 번 다 못 받으면 None"""
    q = urllib.parse.urlencode({"serviceKey": KEY, "format": "json", "railOprIsttCd": op, "dayCd": day, "lnCd": ln, "stinCd": stin})
    for _ in range(3):
        try:
            return json.loads(get(f"https://openapi.kric.go.kr/openapi/trainUseInfo/subwayTimetable?{q}").decode("utf-8", "replace")).get("body") or []
        except Exception:  # noqa: BLE001
            continue
    return None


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
        stations, idx, skip = {}, {}, False
        for line in kr.get(reg, []):
            if line.get("op") != op:
                continue
            ln = line["ln"]
            order = trips.Order([r["st"] for r in line["routes"]])
            use = {n: code[(op, ln, n)] for r in order.routes for n in r if (op, ln, n) in code}
            tab, bad = {}, []
            for day, dc in (("01", "8"), ("02", "7"), ("03", "9")):
                got = {n: rows_of(op, ln, c, dc) for n, c in use.items()}
                if any(v is None for v in got.values()):
                    bad.append(f"{day} 못 받은 역 있음")
                    break
                rws = [(n, str(r.get("trnNo", "")), r.get("arvTm"), r.get("dptTm")) for n, v in got.items() for r in v if isinstance(r, dict)]
                if not rws:
                    continue
                t = trips.table(rws, order)
                bad += trips.check(f"{city}{ln} {day}", t, order)
                for n, x in t.items():
                    for w, v in x.items():
                        tab.setdefault(n, {})[f"{day}{w}"] = v
            if bad or not tab:
                print(f"  !! {city} {ln}호선: 저장하지 않음", bad[:4])
                skip = True
                continue
            for n, tt in tab.items():
                stations[use[n]] = {"n": n, "l": f"{ln}호선", "tt": tt, "nb": trips.neighbors(order, n)}
                idx[f"{n}|{ln}"] = use[n]
        n = 0
        d = os.path.join(OUT, city)
        os.makedirs(d, exist_ok=True)
        for c, st in stations.items():
            if not st["tt"]:
                continue
            with open(os.path.join(d, f"{c}.json"), "w", encoding="utf-8") as f:
                json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
            n += 1
        if n and not skip:  # 못 받은 노선이 있으면 목록은 예전 것 그대로 (그 노선 역이 목록에서 사라지지 않게)
            with open(os.path.join(d, "idx.json"), "w", encoding="utf-8") as f:
                json.dump(idx, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
        print(f"== {city}: 역 {len(stations)}곳 중 시간표 {n}곳")


if __name__ == "__main__":
    main()
