"""전기차 충전소 자료 모으기 (충전소 담당 방만 고침).

환경부(한국환경공단) 전기자동차 충전소 정보 API(공공데이터포털 15076352)의 getChargerInfo 로
동네(regions.json)가 속한 시도의 충전기를 모두 받아, 동네 범위(+약 3km)에 드는 충전소만
web/data/charger/<동네id>.json 으로 저장한다.

    EV_KEY / DATA_GO_KR_KEY   공공데이터포털 열쇠 (EV_KEY 가 비면 DATA_GO_KR_KEY)

저장 모양 (용량을 줄이려 짧은 이름):
    s: [{i 충전소ID, n 이름, a 주소, d 상세위치, y, x, b 운영기관, tel 운영기관 전화, t 이용시간,
         p 주차 무료(1/0), l 이용 제한 설명(없으면 ""), k 시설 구분, z 시도코드,
         c: [[충전기ID, 충전기 종류, kW, 상태, 상태 바뀐 시각], …]}]
    live: 충전소ID로 실시간 상태를 받을 수 있는지 (앱이 이 값을 보고 부르는 방식을 고름)

충전기 상태: 1 통신이상 · 2 충전대기(빈 충전기) · 3 충전 중 · 4 운영중지 · 5 점검 중 · 9 상태 미확인
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

KEY = (os.environ.get("EV_KEY") or os.environ.get("DATA_GO_KR_KEY") or "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DATA = os.path.join(ROOT, "web", "data")
OUT = os.path.join(DATA, "charger")
KST = timezone(timedelta(hours=9))
BASE = "https://apis.data.go.kr/B552584/EvCharger/getChargerInfo"
MARGIN = 0.03  # 동네 범위 밖으로 약 3km 더

SIDO = {
    "서울": "11", "부산": "26", "대구": "27", "인천": "28", "광주": "29", "대전": "30", "울산": "31",
    "세종": "36", "경기": "41", "강원": "51", "충북": "43", "충남": "44", "전북": "52", "전남": "46",
    "경북": "47", "경남": "48", "제주": "50",
    # 12-12 김부장: 광주(29)·전남(46)이 「전남광주통합특별시」로 합쳐진 뒤 0줄 — 상가정보처럼 새 번호 12 로도 받아 봄
    "전남광주": "12",
}

KIND = {
    "A0": "공공시설", "B0": "주차시설", "C0": "휴게시설", "D0": "관광시설", "E0": "상업시설",
    "F0": "차량정비시설", "G0": "기타시설", "H0": "공동주택", "I0": "근린생활시설", "J0": "교육문화시설",
}

calls = 0


def key_param():
    # 「인코딩」 열쇠(%가 들어 있음)는 그대로, 「디코딩」 열쇠는 주소용으로 바꿔서
    return KEY if "%" in KEY else urllib.parse.quote(KEY, safe="")


def get(params):
    global calls
    url = f"{BASE}?serviceKey={key_param()}&" + urllib.parse.urlencode({**params, "dataType": "JSON"})
    for tryn in range(4):
        try:
            calls += 1
            with urllib.request.urlopen(url, timeout=60) as r:
                raw = r.read().decode("utf-8", "replace")
            return json.loads(raw)
        except Exception as e:
            if tryn == 3:
                print("  충전소 API 오류:", str(e)[:200])
                return None
            time.sleep(3 * (tryn + 1))


def body(j):
    """응답 모양이 여러 가지라 모두 받는다: {response:{header,body}} · {header,body} · {items,totalCount}"""
    x = j
    if isinstance(x, dict) and isinstance(x.get("response"), dict):
        x = x["response"]
    if isinstance(x, dict) and isinstance(x.get("body"), dict):
        x = x["body"]
    return x


def head_msg(j):
    x = j.get("response", j) if isinstance(j, dict) else {}
    h = x.get("header", x) if isinstance(x, dict) else {}
    return f"{h.get('resultCode', '')} {h.get('resultMsg', '')}".strip() if isinstance(h, dict) else ""


def items(j):
    x = body(j)
    if isinstance(x, dict):
        x = x.get("items")
    if isinstance(x, dict):
        x = x.get("item")
    if isinstance(x, list):
        return x
    if isinstance(x, dict):
        return [x]
    return []


def total(j):
    x = body(j)
    try:
        return int(x.get("totalCount", 0))
    except Exception:
        return 0


def fetch_sido(zcode):
    rows, page = [], 1
    while True:
        j = get({"pageNo": page, "numOfRows": 9999, "zcode": zcode})
        if j is None:
            break
        got = items(j)
        rows += got
        t = total(j)
        if not got:
            print("  응답:", head_msg(j) or str(j)[:200])
        print(f"  시도 {zcode} {page}쪽: {len(got)}줄 (모두 {t})")
        if not got or len(rows) >= t or page >= 40:
            break
        page += 1
        time.sleep(0.5)
    return rows


def num(v):
    try:
        return float(str(v).strip())
    except Exception:
        return None


def to_int(v, default=0):
    try:
        return int(float(str(v).strip()))
    except Exception:
        return default


def stations_from(rows):
    st = {}
    for r in rows:
        if str(r.get("delYn", "N")).upper() == "Y":
            continue
        sid = str(r.get("statId", "")).strip()
        y, x = num(r.get("lat")), num(r.get("lng"))
        if not sid or y is None or x is None or not (33 < y < 39 and 124 < x < 132):
            continue
        s = st.get(sid)
        if s is None:
            limit = ""
            if str(r.get("limitYn", "N")).upper() == "Y":
                limit = (str(r.get("limitDetail") or "").strip() or "이용 제한")
            loc = str(r.get("location") or "").strip()
            s = st[sid] = {
                "i": sid,
                "n": str(r.get("statNm") or "").strip(),
                "a": str(r.get("addr") or "").strip(),
                "d": "" if loc in ("null", "None") else loc,
                "y": round(y, 6),
                "x": round(x, 6),
                "b": str(r.get("busiNm") or r.get("bnm") or "").strip(),
                "tel": str(r.get("busiCall") or "").strip(),
                "t": str(r.get("useTime") or "").strip(),
                "p": 1 if str(r.get("parkingFree", "")).upper() == "Y" else 0,
                "l": limit,
                "k": KIND.get(str(r.get("kind") or "").strip(), ""),
                "z": str(r.get("zcode") or "").strip(),
                "g": str(r.get("zscode") or "").strip(),
                "c": [],
            }
        s["c"].append([
            str(r.get("chgerId", "")).strip(),
            str(r.get("chgerType", "")).strip().zfill(2),
            to_int(r.get("output"), 0),
            to_int(r.get("stat"), 9),
            str(r.get("statUpdDt") or "").strip(),
        ])
    for s in st.values():
        s["c"].sort(key=lambda c: c[0])
    return st


def check_live(sample, zcode):
    """충전소ID 하나만 골라 받을 수 있는지 시험 (앱이 실시간 상태를 이렇게 부름)."""
    if not sample:
        return False
    j = get({"pageNo": 1, "numOfRows": 50, "zcode": zcode, "statId": sample})
    got = items(j) if j else []
    ok = bool(got) and all(str(r.get("statId", "")) == sample for r in got)
    print(f"  충전소ID로 받기 시험({sample}): {'됨' if ok else '안 됨'} · {len(got)}줄")
    return ok


SGG = os.path.join(OUT, "sgg")
NAT_FRESH_DAYS = 3
NAT_BUDGET = 20 * 60  # 초 — 넘으면 다음 번에 이어서 (앱 제작이 스크립트 하나를 30분에 끊으므로 그 안에서 멈춤, 12-12)


def national(now):
    """12-11 대표님 「이런 게 있으면 안 되는데」: 서울 길음처럼 모아 둔 동네가 아니면 앱이 시군구 전체를 바로 불렀는데,
    큰 구는 다리에서 시간이 넘어 「자료를 모으고 있어요」만 떴다 → 전국 시도를 모두 받아 시군구별 파일로 미리 저장.
    web/data/charger/sgg/<시군구 5자리>.json (모양은 동네 파일과 같음). 시도마다 3일에 한 번, 한 번에 35분 안에서 이어 받음."""
    os.makedirs(SGG, exist_ok=True)
    mark_path = os.path.join(SGG, "_done.json")
    try:
        mark = json.load(open(mark_path, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        mark = {}
    t0 = time.time()
    today = datetime.now(KST)
    for name, zcode in SIDO.items():
        last = mark.get(zcode, "")
        try:
            if last and (today - datetime.strptime(last, "%Y-%m-%d %H:%M").replace(tzinfo=KST)).days < NAT_FRESH_DAYS:
                continue
        except Exception:  # noqa: BLE001
            pass
        if time.time() - t0 > NAT_BUDGET:
            print("  전국 충전소: 시간이 다 돼 다음에 이어서")
            break
        print(f"[전국 {name}] 충전기 받는 중")
        st = stations_from(fetch_sido(zcode))
        if not st:
            continue
        live = check_live(next(iter(st)), zcode)
        by = {}
        for v in st.values():
            g = v.get("g", "")
            if len(g) >= 5:
                by.setdefault(g[:5], []).append(v)
        for g, mine in by.items():
            mine.sort(key=lambda v: v["n"])
            out = {"sgg": g, "updated": now, "live": live, "count": len(mine), "chargers": sum(len(v["c"]) for v in mine), "s": mine}
            with open(os.path.join(SGG, f"{g}.json"), "w", encoding="utf-8") as f:
                json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        print(f"  {name}: 시군구 {len(by)}곳 · 충전소 {len(st)}곳")
        mark[zcode] = now
        with open(mark_path, "w", encoding="utf-8") as f:
            json.dump(mark, f, ensure_ascii=False, indent=1)
    write_index()


def write_index():
    """12-28 전국 점검(카카오 행정구역 찾기가 막혀 93곳 충전소 0곳): 앱이 카카오 없이도 시군구를 고르도록
    시군구마다 충전소가 놓인 범위 [서, 남, 동, 북] 을 _index.json 으로 남김 (멀리 잘못 찍힌 점은 앞뒤 2%씩 뺌)"""
    idx = {}
    for fn in sorted(os.listdir(SGG)):
        if not fn.endswith(".json") or fn.startswith("_"):
            continue
        try:
            s = json.load(open(os.path.join(SGG, fn), encoding="utf-8")).get("s") or []
        except Exception:  # noqa: BLE001
            continue
        xs = sorted(v["x"] for v in s if isinstance(v.get("x"), (int, float)))
        ys = sorted(v["y"] for v in s if isinstance(v.get("y"), (int, float)))
        if len(xs) < 1:
            continue
        cut = len(xs) // 50
        lo, hi = cut, len(xs) - 1 - cut
        idx[fn[:-5]] = [round(xs[lo], 4), round(ys[lo], 4), round(xs[hi], 4), round(ys[hi], 4)]
    with open(os.path.join(SGG, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(idx, f, ensure_ascii=False, separators=(",", ":"))
    print(f"  시군구 범위표 {len(idx)}곳")


def _fresh(path, days):
    try:
        u = json.load(open(path, encoding="utf-8")).get("updated", "")
        return (datetime.now(KST) - datetime.strptime(u, "%Y-%m-%d %H:%M").replace(tzinfo=KST)).days < days
    except Exception:  # noqa: BLE001
        return False


def main():
    if not KEY:
        print("충전소 열쇠(EV_KEY·DATA_GO_KR_KEY)가 없어 이번에는 건너뜁니다.")
        return 0
    reg = json.load(open(os.path.join(DATA, "regions.json"), encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)
    now = datetime.now(KST).strftime("%Y-%m-%d %H:%M")
    # 12-12 김부장: 전국 시군구 파일을 매일 이어 받으려고 하루 3번 실행에 넣음 →
    # 미리 모은 동네 파일(인천)은 지금처럼 일주일에 한 번만 (매번 다시 올리면 저장소가 금방 커짐)
    force = os.environ.get("CHARGER_AREAS") == "1" or not os.environ.get("FEATURES")
    for s in reg.get("sido", []):
        zcode = SIDO.get(str(s.get("name", ""))[:2])
        areas = [a for a in s.get("areas", []) if a.get("bbox")]
        if not zcode or not areas:
            continue
        if not force and all(_fresh(os.path.join(OUT, f"{a['id']}.json"), 6) for a in areas):
            print(f"[{s['name']}] 동네 파일이 6일 안 것이라 건너뜀")
            continue
        print(f"[{s['name']}] 충전기 받는 중")
        st = stations_from(fetch_sido(zcode))
        if not st:
            print("  받은 충전소가 없어 저장하지 않음")
            continue
        live = check_live(next(iter(st)), zcode)
        for a in areas:
            w, so, e, n = a["bbox"]
            w, so, e, n = w - MARGIN, so - MARGIN, e + MARGIN, n + MARGIN
            mine = [v for v in st.values() if w <= v["x"] <= e and so <= v["y"] <= n]
            if not mine:
                continue
            mine.sort(key=lambda v: v["n"])
            out = {"area_id": a["id"], "updated": now, "live": live, "count": len(mine), "chargers": sum(len(v["c"]) for v in mine), "s": mine}
            with open(os.path.join(OUT, f"{a['id']}.json"), "w", encoding="utf-8") as f:
                json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
            print(f"  {a['name']}: 충전소 {len(mine)}곳 · 충전기 {out['chargers']}대")
    national(now)
    print(f"끝 · 충전소 API 조회 {calls}번")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # 다른 기능에 영향 없게
        print("충전소 모으기 실패:", e)
        sys.exit(0)
