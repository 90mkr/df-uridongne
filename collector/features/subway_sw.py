"""서울·수도권 지하철 역별 시간표 (대표님 12-11 「서울도 첫 화면에서 지도 앱으로 날려 보내지 말고 전체 시간표를」)

서울·수도권은 실시간 도착(다리 /sw/)만 있어서 홈 카드 아래 줄이 바깥 지도 앱으로 넘어갔다.
대구·대전(subway_dgdj.py)과 같은 길로 수도권 시간표를 받아 둔다 — 실시간 숫자는 그대로, 「전체 시간표」만 이 자료로.

  · 역 순서: kric_routes.json 권역 01 (subway_kric.py)
  · 역 번호: 레일포털 「운영기관_역사_코드정보」 xlsx
  · 시간: KRIC 「열차별 운행시각표」 trainUseInfo/subwayTimetable (평일 8 · 토 7 · 휴일 9)
  · 방향: 같은 열차번호가 다음 역에 더 늦게 오면 D, 앞 역에 더 늦게 오면 U (실시간 상행·내선 = U 와 같은 쪽)
  · 12-29 대표님 「인천1호선이 왜 계양행으로」: 회사가 나눠 운영하는 노선을 끝까지 이어 셈 → collector/subway_trips.py
          (남태령행·온수행·지축행처럼 회사 경계를 종점으로 적던 것, 경계 역 한쪽 방향이 빠지던 것, 1호선 서울역~청량리·신분당선 대부분이 빠지던 것,
           급행이 지나치는 역에 급행을 적던 것, 2호선 내·외선이 실시간 정보와 반대이던 것)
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
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402
import subway_trips as trips  # noqa: E402

KEY = os.environ.get("KRIC_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway")
DIR = os.path.join(OUT, "sw")
CODE_URL = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"
UA = {"User-Agent": "Mozilla/5.0 (needskok collector)"}
KST = timezone(timedelta(hours=9))
BUDGET = 25 * 60  # 초 — 이 안에서 끊고 다음에 이어서
FRESH_DAYS = 6
VER = 3  # 12-29 회사 경계를 이은 판 (2 = 12-16 종착역 고친 판) — 이전 판 파일은 날짜가 새것이어도 다시 받음
CITY_OPS = ("BS", "DG", "GJ", "DJ")  # 도시별 자료(subway_metro·subway_dgdj)가 따로 있는 운영기관
T0 = time.time()
ALIAS = {("총신대입구", "7"): "이수"}  # 지도에는 이수역(7호선)으로 나옴 — 시간표를 못 찾던 것 (12-29)
# 01-01 전국 점검: 역번호 표(CODE_URL, 2026.11.01 판)보다 늦게 생긴 역은 번호가 없어 노선을 다시 받아도 시간표를 안 물어봄
#   (동해선 북울산 12-31 개통 → 울산 북구 「낮인데 다음 열차 없음」 지속). 같은 노선 번호가 차례로 붙으므로
#   (개운포 K131 · 태화강 K132) 이어지는 번호로 물어봄. 표에 생기면 표 값을 씀. 틀린 번호면 자료가 안 오거나
#   trips.check 에서 걸려 저장되지 않고 sw_tried.json 에 적힘 (해가 없음)
HAND_CODE = {("KR", "K6", "북울산"): "K133"}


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
_fail = set()  # 세 번 다 못 받은 (운영기관, 선, 역, 요일) — 하나라도 있으면 그 노선은 이번에 저장하지 않음 (끊긴 노선 = 틀린 종착)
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
    else:
        _fail.add(k)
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


def one_line_old(line, code, cname, idx, today):
    """응암 순환이 있는 6호선 — 역 순서에서 바로 옆 역과 견줘 방향을 정하는 예전 방식"""
    done = skipped = 0
    op, ln = line.get("op", ""), line.get("ln", "")
    lk = line_key(line.get("name") or ln)
    names = [nm(n) for n in line["routes"][0]["st"]]
    codes = [code.get((op, ln, n)) for n in names]
    path = lambda c: os.path.join(DIR, re.sub(r"[^A-Za-z0-9_]", "", f"{op}_{ln}_{c}") + ".json")
    if all(fresh(path(c)) for c in codes if c):
        return 0, len(codes)
    with ThreadPoolExecutor(6) as ex:
        list(ex.map(lambda a: rows_of(*a), [(op, ln, c, dc) for c in codes if c for dc in ("8", "7", "9")]))
    if any(f[:2] == (op, ln) for f in _fail):
        print(f"  !! {lk}: 다 못 받아 그대로 둠")
        return 0, 0
    ends = {}
    for dc in ("8", "7", "9"):
        e = {}
        for n, c in zip(names, codes):
            for trn, (t, _) in (times(op, ln, c, dc) if c else {}).items():
                if trn and (trn not in e or t > e[trn][0]):
                    e[trn] = (t, n)
        ends[dc] = e
    for i, (n, c) in enumerate(zip(names, codes)):
        if not c:
            continue
        st = {"n": n, "l": line.get("name") or ln, "u": today, "v": VER, "tt": {},
              "nb": [names[i - 1] if i else "", names[i + 1] if i + 1 < len(names) else ""]}
        for day, dc in (("01", "8"), ("02", "7"), ("03", "9")):
            here = times(op, ln, c, dc)
            nxt = times(op, ln, codes[i + 1], dc) if i + 1 < len(codes) and codes[i + 1] else {}
            prv = times(op, ln, codes[i - 1], dc) if i and codes[i - 1] else {}
            for trn, (t, _) in here.items():
                last = ends[dc].get(trn)
                if last and last[1] == n and last[0] <= t:
                    continue
                if trn in nxt and nxt[trn][0] >= t:
                    d, dest = "D", names[-1]
                elif (trn in prv and prv[trn][0] >= t) or i + 1 == len(names):
                    d, dest = "U", names[0]
                elif i == 0:
                    d, dest = "D", names[-1]
                else:
                    continue
                if last and last[0] > t:
                    j = names.index(last[1])
                    if j > i if d == "D" else j < i:
                        dest = last[1]
                st["tt"].setdefault(f"{day}{d}", []).append([t, dest])
        if not st["tt"]:
            continue
        for k in st["tt"]:
            st["tt"][k] = [list(x) for x in sorted({tuple(x) for x in st["tt"][k]})]
        with open(path(c), "w", encoding="utf-8") as f:
            json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
        idx[f"{n}|{lk}"] = os.path.basename(path(c))[:-5]
        done += 1
    return done, skipped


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
    for k, v in HAND_CODE.items():
        if k not in code:
            code[k] = v
            cname.setdefault((k[0], v), k[2])
            print(f"  역번호 표에 없는 새 역 {k[2]} ({k[0]} {k[1]}) → {v} 로 물어봄")
    os.makedirs(DIR, exist_ok=True)
    idx_path = os.path.join(DIR, "idx.json")
    try:
        idx = json.load(open(idx_path, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        idx = {}
    today = datetime.now(KST).strftime("%Y-%m-%d")
    # 12-31 전국 점검: 새로 생긴 역(동해선 북울산, 12-31 개통)은 노선 나머지가 다 새것이라 「열에 아홉」 규칙에 걸려
    #   노선째 건너뛰어 6일 넘게 시간표가 안 생김 → 「받아 봤는데 자료가 없던 역」만 따로 적어 두고,
    #   그 기록이 없는 새 역이 있으면 노선을 다시 받음 (도라산처럼 원래 자료 없는 역은 한 번 받아 본 뒤 적혀서 매번 다시 받지 않음)
    tried_path = os.path.join(OUT, "sw_tried.json")
    try:
        tried = json.load(open(tried_path, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        tried = {}

    def tried_fresh(p):
        u = tried.get(os.path.basename(p), "")
        try:
            return bool(u) and datetime.now(KST).date() - datetime.strptime(u, "%Y-%m-%d").date() < timedelta(days=FRESH_DAYS)
        except ValueError:
            return False

    done = skipped = 0
    stopped = False
    # 12-15 전국 점검: 부산 동해선(일광 등)·부산김해경전철·대구 대경선은 도시 자료(bs·dg)에 없어 「다음 열차 없음」 —
    #   도시 운영기관(부산교통공사·대구·광주·대전) 노선이 아닌 것은 권역 밖이라도 같은 시간표(KRIC)로 받아 sw 에 넣음.
    #   앱은 도시 자료에 없으면 sw 에서 다시 찾는다. 적은 수라 먼저 받는다 (수도권 25분 예산에 밀리지 않게)
    others = [x for rk, ls in kr.items() if rk != "01" for x in ls if x.get("op") not in CITY_OPS]
    lines = others + kr.get("01", [])
    seen = set()
    for line in lines:
        if stopped or time.time() - T0 > BUDGET:
            stopped = True
            break
        me = (line.get("op", ""), line.get("ln", ""))
        if me in seen:
            continue
        fam = trips.family_of(*me)
        seen |= set(fam)
        if me in trips.SKIP:
            d, s2 = one_line_old(line, code, cname, idx, today)
            done, skipped = done + d, skipped + s2
            continue
        # 같은 노선의 모든 회사 구간을 한 줄로
        routes, lname = [], line.get("name") or me[1]
        for f in fam:
            for x in lines:
                if (x.get("op"), x.get("ln")) == f:
                    routes += trips.fix_routes(*f, [r.get("st", []) for r in x.get("routes", [])])
        if not any(routes):
            continue
        order = trips.Order(routes)
        # 역마다 번호 (두 회사 표에 다 있으면 둘 다 — 자료가 있는 쪽을 씀)
        cand = {n: [(op, ln, code[(op, ln, n)]) for op, ln in fam if (op, ln, n) in code] for n in dict.fromkeys(x for r in order.routes for x in r)}
        nocode = [n for n, cs in cand.items() if not cs]
        if nocode:
            print(f"  ? {lname}: 역번호 표에 없는 역 {nocode[:6]} — 시간표를 못 물어봄 (새 역이면 HAND_CODE 에 더하기)")
        paths = {n: [os.path.join(DIR, re.sub(r"[^A-Za-z0-9_]", "", "_".join(c)) + ".json") for c in cs] for n, cs in cand.items() if cs}
        # 자료가 원래 없는 역(도라산 등)이 섞여 있어 열에 아홉이 새것이면 새것으로 봄 (노선째 한 번에 저장하므로 섞이지 않음)
        if all(any(fresh(p) or tried_fresh(p) for p in ps) for ps in paths.values()) or (
            sum(any(fresh(p) for p in ps) for ps in paths.values()) >= len(paths) * 0.9
            and all(any(fresh(p) or tried_fresh(p) or os.path.exists(p) for p in ps) for ps in paths.values())
        ):
            skipped += len(paths)
            continue
        todo = [(*c, dc) for cs in cand.values() for c in cs for dc in ("8", "7", "9") if (*c, dc) not in _tc]
        with ThreadPoolExecutor(6) as ex:
            list(ex.map(lambda a: rows_of(*a) if time.time() - T0 < BUDGET + 180 else _fail.add(a), todo))
        lost = [f for f in _fail if f[:2] in fam]
        if lost:
            print(f"  !! {lname} {fam}: {len(lost)}건 못 받음 — 노선이 끊기면 종착이 틀리므로 이번엔 그대로 둠", lost[:4])
            continue
        use, tab, bad = {}, {}, []
        for n, cs in cand.items():
            for c in cs:
                if any(_tc.get((*c, dc)) for dc in ("8", "7", "9")):
                    use[n] = c
                    break
        for day, dc in (("01", "8"), ("02", "7"), ("03", "9")):
            rws = [(n, str(r.get("trnNo", "")), r.get("arvTm"), r.get("dptTm")) for n, c in use.items() for r in _tc.get((*c, dc), []) if isinstance(r, dict)]
            if not rws:
                continue
            t = trips.table(rws, order)
            bad += trips.check(f"{lname} {day}", t, order)
            for n, d in t.items():
                for w, v in d.items():
                    tab.setdefault(n, {})[f"{day}{w}"] = v
        for n, ps in paths.items():
            if n not in tab:
                for p in ps:
                    tried[os.path.basename(p)] = today
        if bad:
            print(f"  !! {lname}: 이상한 시간표라 저장하지 않음 ({len(bad)}건)", bad[:5])
            continue
        # 지난번에 있던 역이 통째로 비거나 열차가 크게 줄면 자료가 덜 온 것 → 그대로 둠 (끝역 하나만 비어도 종착이 틀림)
        gone, was, now = [], 0, 0
        for n, ps in paths.items():
            for p in ps:
                try:
                    o = json.load(open(p, encoding="utf-8"))
                except Exception:  # noqa: BLE001
                    continue
                if o.get("v") != VER or not o.get("tt"):
                    continue
                was += sum(map(len, o["tt"].values()))
                now += sum(map(len, tab.get(n, {}).values()))
                if n not in tab:
                    gone.append(n)
        if gone or (was and now < was * 0.85):
            print(f"  !! {lname}: 자료가 덜 옴 (빈 역 {gone[:5]} · 열차 {was} → {now}) — 그대로 둠")
            continue
        lk = line_key(lname)
        for n, tt in tab.items():
            fname = re.sub(r"[^A-Za-z0-9_]", "", "_".join(use[n]))
            st = {"n": n, "l": lname, "u": today, "v": VER, "tt": tt, "nb": trips.neighbors(order, n)}
            with open(os.path.join(DIR, f"{fname}.json"), "w", encoding="utf-8") as f:
                json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
            idx[f"{n}|{lk}"] = fname
            if (n, lk) in ALIAS:
                idx[f"{ALIAS[(n, lk)]}|{lk}"] = fname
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
    with open(tried_path, "w", encoding="utf-8") as f:
        json.dump(tried, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    if done:  # 같은 시간표를 쓰는 곳도 바로 맞춤: 동네 파일(st_*.json) · 3D 운행표(run)
        here = os.path.dirname(os.path.abspath(__file__))
        subprocess.run([sys.executable, os.path.join(here, "subway.py"), "--sw"], check=False)
        subprocess.run([sys.executable, os.path.join(here, "subway_run.py")], check=False)
    print(f"== sw(수도권·광역): 새로 받은 역 {done}곳 · 아직 새것이라 건너뜀 {skipped}곳 · 목록 {len(idx)}곳" + (" · 시간이 다 돼 다음에 이어서" if stopped else ""))


if __name__ == "__main__":
    main()
