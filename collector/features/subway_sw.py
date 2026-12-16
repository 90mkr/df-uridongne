"""서울·수도권 지하철 역별 시간표 (대표님 12-11 「서울도 첫 화면에서 지도 앱으로 날려 보내지 말고 전체 시간표를」)

서울·수도권은 실시간 도착(다리 /sw/)만 있어서 홈 카드 아래 줄이 바깥 지도 앱으로 넘어갔다.
대구·대전(subway_dgdj.py)과 같은 길로 수도권 시간표를 받아 둔다 — 실시간 숫자는 그대로, 「전체 시간표」만 이 자료로.

  · 역 순서: kric_routes.json 권역 01 (subway_kric.py)
  · 역 번호: 레일포털 「운영기관_역사_코드정보」 xlsx
  · 시간: KRIC 「열차별 운행시각표」 trainUseInfo/subwayTimetable (평일 8 · 토 7 · 휴일 9)
  · 방향: 같은 열차번호가 다음 역에 더 늦게 오면 D, 앞 역에 더 늦게 오면 U (실시간 상행·내선 = U 와 같은 쪽)
  · 종착: 같은 열차번호가 그 노선에서 가장 늦게 서는 역 (12-16 대표님 「막차 때쯤엔 종점이 다른데 반영이 안 돼 있다」
          — 예전엔 KRIC 자료에 종착 칸이 없어 모든 열차가 노선 끝역행으로 나왔음. 같은 날 같은 열차번호를 노선 전체 역에서 모아 마지막 역을 종착으로)
  · 노선마다 여러 개씩 같이 받음. 역이 많아(700곳 넘음) 한 번에 다 못 받을 수 있어 25분 안에서 끊고, 다음 날 이어서 받는다 (6일 안에 받은 역은 건너뜀)

저장: web/data/subway/sw/<번호>.json + idx.json — 부산·대구와 같은 모양
  idx 열쇠는 「역|노선」, 노선은 줄인 이름(1호선→1, 인천1호선→인천1, 수인분당선→수인분당, 공항철도→공항) — 앱 _lineKey 와 같은 규칙
열쇠: 깃허브 비밀 KRIC_KEY
"""
import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402

KEY = os.environ.get("KRIC_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway")
DIR = os.path.join(OUT, "sw")
CODE_URL = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"
UA = {"User-Agent": "Mozilla/5.0 (needskok collector)"}
KST = timezone(timedelta(hours=9))
BUDGET = 25 * 60  # 초 — 이 안에서 끊고 다음에 이어서
FRESH_DAYS = 6
VER = 2  # 12-16 종착역 고친 판 — 이전 판 파일은 날짜가 새것이어도 다시 받음
CITY_OPS = ("BS", "DG", "GJ", "DJ")  # 도시별 자료(subway_metro·subway_dgdj)가 따로 있는 운영기관
T0 = time.time()


def get(url, timeout=40):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read()


def nm(s):
    n = re.sub(r"\(.*?\)|\s", "", str(s or ""))
    return n[:-1] if len(n) > 2 and n.endswith("역") else n


def line_key(s):
    """노선 이름 줄이기 — 앱(data.dart _lineKey)과 같아야 함"""
    return re.sub(r"\s|선$|철도|호", "", re.sub(r"선$", "", str(s or "").strip()))


_tc = {}
_sample = []


def rows_of(op, ln, stin, day):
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
            time.sleep(1)
    if rows and not _sample:
        _sample.append(rows[0])
        print("  자료 한 줄 예:", json.dumps(rows[0], ensure_ascii=False)[:400])
    _tc[k] = rows if isinstance(rows, list) else []
    return _tc[k]


def times(op, ln, stin, day):
    """{열차번호: (hhmm, 종착역번호)} (자정 넘은 열차는 24시 넘게)"""
    out = {}
    for r in rows_of(op, ln, stin, day):
        if not isinstance(r, dict):
            continue
        t = re.sub(r"\D", "", str(r.get("dptTm") or r.get("arvTm") or ""))[:4]
        if len(t) == 4 and t != "0000":
            if int(t[:2]) < 3:
                t = f"{int(t[:2]) + 24}{t[2:]}"
            out[str(r.get("trnNo", ""))] = (t, str(r.get("tmnStinCd") or r.get("endStinCd") or ""))
    return out


def fresh(path):
    try:
        st = json.load(open(path, encoding="utf-8"))
        u = st.get("u", "")
        if st.get("v") != VER:
            return False
        return u and datetime.now(KST).date() - datetime.strptime(u, "%Y-%m-%d").date() < timedelta(days=FRESH_DAYS)
    except Exception:  # noqa: BLE001
        return False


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
    code, cname = {}, {}  # (op, ln, 역이름) → 역번호 · (op, 역번호) → 역이름
    for r in rows[1:]:
        try:
            op, ln, stin, sn = r[ix["RAIL_OPR_ISTT_CD"]], r[ix["LN_CD"]], r[ix["STIN_CD"]], nm(r[ix["STIN_NM"]])
        except (IndexError, KeyError):
            continue
        code[(op, ln, sn)] = stin
        cname[(op, stin)] = sn
    os.makedirs(DIR, exist_ok=True)
    idx_path = os.path.join(DIR, "idx.json")
    try:
        idx = json.load(open(idx_path, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        idx = {}
    today = datetime.now(KST).strftime("%Y-%m-%d")
    done = skipped = 0
    stopped = False
    # 12-15 전국 점검: 부산 동해선(일광 등)·부산김해경전철·대구 대경선은 도시 자료(bs·dg)에 없어 「다음 열차 없음」 —
    #   도시 운영기관(부산교통공사·대구·광주·대전) 노선이 아닌 것은 권역 밖이라도 같은 시간표(KRIC)로 받아 sw 에 넣음.
    #   앱은 도시 자료에 없으면 sw 에서 다시 찾는다. 적은 수라 먼저 받는다 (수도권 25분 예산에 밀리지 않게)
    others = [x for rk, ls in kr.items() if rk != "01" for x in ls if x.get("op") not in CITY_OPS]
    for line in others + kr.get("01", []):
        if stopped:
            break
        op, ln = line.get("op", ""), line.get("ln", "")
        lk = line_key(line.get("name") or ln)
        # 이 노선에 다시 받을 역이 있으면 노선 전체 역을 먼저 받아 열차번호별 종착역을 셈 (12-16)
        allst = [(nm(n), code.get((op, ln, nm(n)))) for r in line.get("routes", []) for n in r.get("st", [])]
        allst = [(n, c) for n, c in dict.fromkeys(allst) if c]
        need = any(not fresh(os.path.join(DIR, re.sub(r"[^A-Za-z0-9_]", "", f"{op}_{ln}_{c}") + ".json")) for _, c in allst)
        ends = {}
        if need and time.time() - T0 < BUDGET:
            # 한 노선 역들을 미리 여러 개씩 같이 받아 둠 (하나씩 받으면 25분에 240곳뿐이라, 12-11)
            todo = [(op, ln, c, dc) for _, c in allst for dc in ("8", "7", "9") if (op, ln, c, dc) not in _tc]
            with ThreadPoolExecutor(6) as ex:
                list(ex.map(lambda a: rows_of(*a), todo))
            for dc in ("8", "7", "9"):
                e = {}
                for n, c in allst:
                    for trn, (t, _) in times(op, ln, c, dc).items():
                        if trn and (trn not in e or t > e[trn][0]):
                            e[trn] = (t, n)
                ends[dc] = e
        for route in line.get("routes", []):
            if stopped:
                break
            names = [nm(n) for n in route.get("st", [])]
            codes = [code.get((op, ln, n)) for n in names]
            for i, (n, c) in enumerate(zip(names, codes)):
                if not c:
                    continue
                fname = re.sub(r"[^A-Za-z0-9_]", "", f"{op}_{ln}_{c}")
                path = os.path.join(DIR, f"{fname}.json")
                key = f"{n}|{lk}"
                if fresh(path):
                    idx.setdefault(key, fname)
                    skipped += 1
                    continue
                if time.time() - T0 > BUDGET:
                    stopped = True
                    break
                st = {"n": n, "l": line.get("name") or ln, "u": today, "v": VER, "tt": {},
                      "nb": [names[i - 1] if i else "", names[i + 1] if i + 1 < len(names) else ""]}
                for day, dc in (("01", "8"), ("02", "7"), ("03", "9")):
                    here = times(op, ln, c, dc)
                    if not here:
                        continue
                    nxt = times(op, ln, codes[i + 1], dc) if i + 1 < len(codes) and codes[i + 1] else {}
                    prv = times(op, ln, codes[i - 1], dc) if i and codes[i - 1] else {}
                    end_of = ends.get(dc, {})
                    for trn, (t, tmn) in here.items():
                        if tmn and tmn == c:
                            continue  # 이 역에서 끝나는 열차는 떠나지 않음
                        last = end_of.get(trn)
                        if last and last[1] == n and last[0] <= t:
                            continue  # 이 역이 종착 (들어와서 끝나는 열차)
                        if trn in nxt and nxt[trn][0] >= t:
                            d, dest = "D", names[-1]
                        elif trn in prv and prv[trn][0] >= t:
                            d, dest = "U", names[0]
                        elif i + 1 == len(names):
                            d, dest = "U", names[0]
                        elif i == 0:
                            d, dest = "D", names[-1]
                        else:
                            continue
                        if tmn and cname.get((op, tmn)):
                            dest = cname[(op, tmn)]
                        elif last and last[0] > t:
                            j = names.index(last[1]) if last[1] in names else -1
                            # 같은 노선 안 역이면 방향이 맞을 때만 (열차번호를 다시 쓰는 노선 대비) · 갈래 밖 역(다른 갈래 끝)은 그대로
                            if j < 0 or (j > i if d == "D" else j < i):
                                dest = last[1]
                        st["tt"].setdefault(f"{day}{d}", []).append([t, dest])
                if not st["tt"]:
                    continue
                for k in st["tt"]:
                    st["tt"][k] = [list(x) for x in sorted({tuple(x) for x in st["tt"][k]})]
                with open(path, "w", encoding="utf-8") as f:
                    json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
                idx[key] = fname
                done += 1
    # 12-11: 목록을 폴더에 있는 파일 전부로 다시 맞춤 — 여러 번 나눠 받거나 다른 자료 갱신과 겹치면서
    # 파일은 787곳인데 목록은 247곳뿐이라 길음·정릉 같은 역이 「시간표 준비 중」으로 나오던 것
    for fn in sorted(os.listdir(DIR)):
        if not fn.endswith(".json") or fn == "idx.json":
            continue
        try:
            st = json.load(open(os.path.join(DIR, fn), encoding="utf-8"))
        except Exception:  # noqa: BLE001
            continue
        if st.get("n") and st.get("tt"):
            idx.setdefault(f"{st['n']}|{line_key(st.get('l', ''))}", fn[:-5])
    with open(idx_path, "w", encoding="utf-8") as f:
        json.dump(idx, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    print(f"== sw(수도권·광역): 새로 받은 역 {done}곳 · 아직 새것이라 건너뜀 {skipped}곳 · 목록 {len(idx)}곳" + (" · 시간이 다 돼 다음에 이어서" if stopped else ""))


if __name__ == "__main__":
    main()
