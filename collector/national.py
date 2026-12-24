"""니즈콕 전국 자료 만들기 (본부 방만 고침) — 깃허브 자동 제작에서 돈다.

카카오 자료는 저장하면 안 되므로(카카오 정책: 실시간 호출만) 공공데이터로만 만든다.
  1) 소상공인 상가(상권)정보  → 전국 가게 바탕 + 동네 나누기 (시군구, 큰 곳은 행정동 묶음으로 더 나눔)
  2) K-apt 단지 목록·기본정보 → 아파트 단지 (좌표는 브이월드 지오코더, 없으면 같은 건물 가게 좌표)
  3) 지방행정 인허가          → 전화번호 (상호·주소로 맞추기)

    DATA_GO_KR_KEY  공공데이터포털 키      VWORLD_KEY  브이월드 키 (없으면 건너뜀)
    SIDO            이번에 만들 시도 코드 (쉼표, 비우면 전국)
    OUT             결과 폴더 (기본 web/data)

결과 (동네 id = 'k' + 시군구 코드 [+ '_' + 번호], 연수구는 예전처럼 'songdo')
    <OUT>/regions.json         동네 목록 (모두 ready)
    <OUT>/<동네>.json          가게
    <OUT>/apt_<동네>.json      아파트 단지
"""
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
VKEY = os.environ.get("VWORLD_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("OUT") or os.path.join(ROOT, "web", "data")
KST = timezone(timedelta(hours=9))
NOW = datetime.now(KST).strftime("%Y-%m-%d %H:%M")

SIDO = [  # 소상공인 시도 코드, 짧은 이름 (앱 동네 고르기 순서)
    ("11", "서울"), ("28", "인천"), ("41", "경기"), ("26", "부산"), ("27", "대구"), ("12", "전남광주"), ("29", "전남광주"), ("46", "전남광주"),
    ("30", "대전"), ("31", "울산"), ("36", "세종"), ("51", "강원"), ("42", "강원"), ("43", "충북"), ("44", "충남"), ("52", "전북"), ("45", "전북"),
    ("47", "경북"), ("48", "경남"), ("50", "제주"),
]
SPLIT = 15000  # 한 동네 가게가 이보다 많으면 행정동 묶음으로 나눈다 (파일 크기·앱 속도)

# 소상공인 업종 소분류 코드 → 앱 전화번호부 분야 (앞자리가 맞으면 그 분야)
CAT_RULES = [
    ("cafe", ("I212", "I21001", "I21008")),
    ("ricecake", ("I21002", "G20509")),
    ("food", ("I2",)),
    ("cvs", ("G20405",)),  # 편의점 따로 (12-10 대표님)
    ("mart", ("G20404", "G20499", "G20503", "G20505", "G20506", "G20507", "G20504")),
    ("pharm", ("G21501",)),
    ("hosp", ("Q101", "Q102")),
    ("acad", ("P1",)),
    ("laundry", ("S209",)),
    ("hair", ("S207",)),
    ("flower", ("G21901",)),
    ("repair", ("S206", "S205", "S201", "S202")),
    ("hardware", ("G210", "M11201")),
    ("realty", ("L10203",)),
    ("car", ("S203", "G202")),
    ("pet", ("M11101", "G22001", "S20704")),
]


def cat_of(code):
    for cat, pre in CAT_RULES:
        if code.startswith(pre):
            return cat
    return None


calls = Counter()


def get_json(url, tries=4, timeout=90):
    for t in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 yogikok"})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read().decode("utf-8", "replace")
            return json.loads(raw)
        except urllib.error.HTTPError as e:
            body = e.read(300).decode("utf-8", "replace")
            if e.code in (401, 403) or "LIMITED" in body:
                print("  !! 막힘", e.code, body[:160])
                return None
            time.sleep(2 * (t + 1))
        except Exception as e:  # 잠깐 끊기면 쉬었다 다시
            if t == tries - 1:
                print("  !! 오류", repr(e)[:160])
                return None
            time.sleep(2 * (t + 1))
    return None


def dg(path, **q):
    calls[path.split("/")[0]] += 1
    q = {"serviceKey": KEY, **q}
    return get_json(f"https://apis.data.go.kr/{path}?" + urllib.parse.urlencode(q))


# ---------------- 1) 소상공인 상가정보 ----------------

def sdsc_page(code, page):
    j = dg("B553077/api/open/sdsc2/storeListInDong", divId="ctprvnCd", key=code, numOfRows=1000, pageNo=page, type="json")
    if not j or "body" not in j:
        return None, 0
    return j["body"].get("items") or [], int(j["body"].get("totalCount") or 0)


def sdsc_rect_page(rect, page):
    j = dg("B553077/api/open/sdsc2/storeListInRectangle", minx=f"{rect[0]:.4f}", miny=f"{rect[1]:.4f}", maxx=f"{rect[2]:.4f}", maxy=f"{rect[3]:.4f}",
           numOfRows=1000, pageNo=page, type="json")
    if not j or "body" not in j:
        return None, 0
    return j["body"].get("items") or [], int(j["body"].get("totalCount") or 0)


# 12-10: 광주·전남이 「전남광주통합특별시」로 합쳐진 뒤 시도 번호(29·46·12)로는 한 곳도 안 나옴 → 지도 네모 칸으로 훑어 받는다
SIDO_BOX = {"전남광주": (125.95, 33.85, 127.95, 35.55)}


def sdsc_box(name, box, step=0.1):
    seen, out = set(), []
    x0, y0, x1, y1 = box
    cells = []
    y = y0
    while y < y1:
        x = x0
        while x < x1:
            cells.append((x, y, min(x + step, x1), min(y + step, y1)))
            x += step
        y += step

    def cell(r):
        first, total = sdsc_rect_page(r, 1)
        items = list(first or [])
        for p in range(2, math.ceil(total / 1000) + 1):
            more, _ = sdsc_rect_page(r, p)
            items += more or []
        return items

    with ThreadPoolExecutor(8) as ex:
        for items in ex.map(cell, cells):
            for it in items:
                k = it.get("bizesId")
                if k and k not in seen:
                    seen.add(k)
                    out.append(it)
    print(f"  상가(네모 칸 {len(cells)}개로) {len(out):,}곳")
    return out


def sdsc_sido(code):
    first, total = sdsc_page(code, 1)
    if not first:
        return []
    pages = math.ceil(total / 1000)
    out = list(first)
    with ThreadPoolExecutor(8) as ex:
        for items, _ in ex.map(lambda p: sdsc_page(code, p), range(2, pages + 1)):
            if items is None:
                print("  !! 한 쪽 못 받음")
                continue
            out += items
    print(f"  상가 {len(out):,}/{total:,}곳 ({pages}쪽)")
    return out


def shop_of(it):
    c = cat_of(it.get("indsSclsCd") or "")
    if (not c or c == "acad") and re.search(r"헬스|피트니스|휘트니스|필라테스|요가|댄스|무용|발레|복싱|권투|주짓수|격투", (it.get("indsSclsNm") or "") + " " + (it.get("bizesNm") or "")):  # 헬스·운동 따로 — 헬스·필라테스·요가·댄스·복싱·주짓수 (12-10 대표님)
        c = "gym"
    nm0 = it.get("bizesNm") or ""
    if "다이소" in nm0:  # 다이소·올리브영·문구점 따로 (12-10 대표님)
        c = "daiso"
    elif "올리브영" in nm0:
        c = "olive"
    elif "문구" in (it.get("indsSclsNm") or "") or "문구" in nm0 or "문방구" in nm0:
        c = "stationery"
    if not c:
        return None
    try:
        x, y = float(it["lon"]), float(it["lat"])
    except Exception:
        return None
    name = (it.get("bizesNm") or "").strip()
    br = (it.get("brchNm") or "").strip()
    # 이미 「…점」으로 끝나면 지점명을 뒤에 또 붙이지 않음 (12-19 「CU송도앰코점 코리아」)
    if br and br not in name and not name.endswith("점"):
        name = f"{name} {br}"
    # 이름이 가려진(***) 가게는 찾기·전화가 안 돼 뺌 (12-19 수정 지시서 1-2)
    if not name or "***" in name:
        return None
    # 전자담배 가게가 편의점 업종으로 들어오는 것 (12-19 「송도전자담배」)
    if c == "cvs" and re.search(r"담배|베이프|vape", name, re.I):
        return None
    return {
        "id": it.get("bizesId", ""),
        "n": name,
        "c": [c],
        "s": (it.get("indsSclsNm") or "").strip(),
        "a": (it.get("rdnmAdr") or it.get("lnoAdr") or "").strip(),
        "t": "",
        "y": round(y, 6),
        "x": round(x, 6),
        "_g": it.get("signguCd", ""),
        "_gn": it.get("signguNm", ""),
        "_d": it.get("adongCd", ""),
        "_dn": it.get("adongNm", ""),
        "_l": (it.get("ldongCd") or "")[:10],
    }


def pct(vals, p):
    v = sorted(vals)
    return v[min(len(v) - 1, max(0, int(len(v) * p)))]


def bbox_of(shops):
    xs, ys = [s["x"] for s in shops], [s["y"] for s in shops]
    pad = 0.004
    return [round(pct(xs, 0.005) - pad, 4), round(pct(ys, 0.005) - pad, 4), round(pct(xs, 0.995) + pad, 4), round(pct(ys, 0.995) + pad, 4)]


def split_dongs(dongs, limit):
    """행정동 [(코드, 이름, 가게 수, x, y)] 를 가까운 것끼리 묶어 limit 이하로 나눈다 (긴 쪽으로 반씩 자르기)."""
    n = sum(d[2] for d in dongs)
    if n <= limit or len(dongs) < 2:
        return [dongs]
    xs, ys = [d[3] for d in dongs], [d[4] for d in dongs]
    axis = 3 if (max(xs) - min(xs)) * 0.88 > (max(ys) - min(ys)) else 4
    dongs = sorted(dongs, key=lambda d: d[axis])
    acc, cut = 0, 1
    for i, d in enumerate(dongs):
        acc += d[2]
        if acc >= n / 2:
            cut = max(1, min(len(dongs) - 1, i + 1))
            break
    return split_dongs(dongs[:cut], limit) + split_dongs(dongs[cut:], limit)


def short_dong(nm):
    nm = re.sub(r"제?\d+(\.\d+)?(가)?동$", "", nm)
    nm = re.sub(r"(동|읍|면)$", "", nm) if len(nm) > 2 else nm
    return nm


def center_of(shops):
    """동네 가운데 = 가게들의 가운데값 (12-12 김부장: 네모 칸 한가운데로 잡으니 제주시 연동·통영처럼
    바다나 산 위가 되어 「동네만 고른」 사람에게 화장실·주유소가 0곳으로 보였다)"""
    ys, xs = sorted(s["y"] for s in shops), sorted(s["x"] for s in shops)
    return round(ys[len(ys) // 2], 5), round(xs[len(xs) // 2], 5)


def build_regions(sido_name, shops):
    by_g = defaultdict(list)
    for s in shops:
        by_g[s["_g"]].append(s)
    regions = []
    for g, lst in sorted(by_g.items()):
        gn = Counter(s["_gn"] for s in lst).most_common(1)[0][0]
        if g == "28185":  # 연수구는 예전 id 그대로 (앱에 저장된 단지·자료와 이어짐)
            parts = [("songdo", "송도/연수", lst)]
        else:
            dmap = defaultdict(list)
            for s in lst:
                dmap[s["_d"]].append(s)
            dongs = [(d, Counter(s["_dn"] for s in v).most_common(1)[0][0], len(v), sum(s["x"] for s in v) / len(v), sum(s["y"] for s in v) / len(v)) for d, v in dmap.items()]
            groups = split_dongs(dongs, SPLIT)
            if len(groups) == 1:
                parts = [(f"k{g}", gn, lst)]
            else:
                parts = []
                used = set()  # 같은 구 안에서 이름이 겹치지 않게 (서초구 서초 ×2 → 둘째는 양재 등, 멍냥캐슬 방 11-29)
                for i, grp in enumerate(groups, 1):
                    codes = {d[0] for d in grp}
                    nm = ""
                    for d in sorted(grp, key=lambda d: -d[2]):
                        if short_dong(d[1]) not in used:
                            nm = short_dong(d[1])
                            break
                    nm = nm or f"{short_dong(max(grp, key=lambda d: d[2])[1])} {i}"
                    used.add(nm)
                    parts.append((f"k{g}_{i}", f"{gn} {nm}", [s for s in lst if s["_d"] in codes]))
        for rid, name, ps in parts:
            bb = bbox_of(ps)
            regions.append({
                "id": rid, "name": name, "gu": gn,
                "lat": center_of(ps)[0], "lng": center_of(ps)[1],
                "bbox": bb, "zoom": 13, "ready": True, "collect": True, "updated": NOW, "count": len(ps),
                "_g": g, "_dongs": sorted({s["_d"] for s in ps}), "_ldongs": Counter(s["_l"] for s in ps), "_shops": ps,
            })
    return regions


# ---------------- 2) 아파트 (K-apt) ----------------

def kapt_list_sigungu(g):
    out, page = [], 1
    while True:
        j = dg("1613000/AptListService4/getSigunguAptList4", sigunguCode=g, pageNo=page, numOfRows=1000, _type="json")
        if not j:
            return None
        body = (j.get("response") or {}).get("body") or {}
        items = body.get("items") or []
        if isinstance(items, dict):
            items = items.get("item") or []
        if isinstance(items, dict):
            items = [items]
        out += items
        if len(out) >= int(body.get("totalCount") or 0) or not items:
            return out
        page += 1


KAPT_CACHE = {}


def kapt_basis(code):
    if code in KAPT_CACHE:
        return KAPT_CACHE[code]
    j = dg("1613000/AptBasisInfoServiceV5/getAphusBassInfoV5", kaptCode=code, _type="json")
    it = (((j or {}).get("response") or {}).get("body") or {}).get("item") if j else None
    KAPT_CACHE[code] = it if isinstance(it, dict) else None
    return KAPT_CACHE[code]


GEO = {}


# 12-09: 브이월드가 느리게 끊기면 전국 자료가 5시간 반 제한에 걸려 통째로 날아갔음 →
#   한 번 부르기 15초, 시작 뒤 VW_HOURS(기본 3.5시간)가 지나면 더 부르지 않고 찾은 것만으로 마무리 (좌표 저장본이 쌓여 다음 번에 이어서)
T0 = time.time()
VW_DEADLINE = T0 + float(os.environ.get("VW_HOURS") or 3.5) * 3600


def vworld(addr, kind="road"):
    if not VKEY or not addr:
        return None
    if addr in GEO:
        return GEO[addr]
    if time.time() > VW_DEADLINE:
        return None  # 시간 넘김: 저장하지 않고 다음 번에
    calls["vworld"] += 1
    q = {"service": "address", "request": "getcoord", "version": "2.0", "crs": "epsg:4326", "address": addr, "format": "json", "type": kind, "key": VKEY}
    j = get_json("https://api.vworld.kr/req/address?" + urllib.parse.urlencode(q), tries=2, timeout=15)
    if j is None:
        return None  # 끊김: 실패로 적지 않음
    try:
        p = j["response"]["result"]["point"]
        GEO[addr] = (float(p["y"]), float(p["x"]))
    except Exception:
        GEO[addr] = None
        # 12-09: 왜 못 찾는지 보이게 — 처음 몇 건은 브이월드 답 그대로 남김
        if calls["vworld_fail_log"] < 8:
            calls["vworld_fail_log"] += 1
            print("  브이월드 못 찾음:", kind, addr[:40], "→", json.dumps(j.get("response", j), ensure_ascii=False)[:200])
    return GEO[addr]


# 12-09: 브이월드가 해외(깃허브 자동 작업) 접속을 끊어서, 디자인필 서버(한국)의 「DF 위치 중계」 플러그인으로 대신 묻는다
#   (중계는 처음 쓴 브이월드 열쇠만 받게 묶여 있음). DF_GEO_RELAY 가 비면 예전처럼 직접 묻는다.
RELAY = os.environ.get("DF_GEO_RELAY") or ""


def relay_fill(pairs):
    """(주소, road|parcel) 목록을 40개씩 중계로 물어 GEO 에 채운다. 끊긴 것은 비워 두고 다음 번에."""
    todo = [p for p in dict.fromkeys(pairs) if p[0] and p[0] not in GEO]
    print(f"  중계로 위치 찾기 {len(todo):,}건")
    shown = [0]

    def one(chunk):
        if time.time() > VW_DEADLINE:
            return
        body = json.dumps({"key": VKEY, "items": [{"a": a[6:] if t == "place" else a, "t": t} for a, t in chunk]}).encode()
        res = None
        for t in range(3):
            try:
                req = urllib.request.Request(RELAY, data=body, headers={"Content-Type": "application/json", "User-Agent": "Mozilla/5.0 needzkok"})
                with urllib.request.urlopen(req, timeout=150) as r:
                    res = json.loads(r.read().decode("utf-8", "replace")).get("r", [])
                break
            except Exception as e:
                if t == 2:
                    if shown[0] < 5:
                        shown[0] += 1
                        print("  !! 중계 오류", repr(e)[:160])
                    return
                time.sleep(3 * (t + 1))
        calls["relay"] += 1
        calls["vworld"] += len(chunk)
        for (a, _), v in zip(chunk, res or []):
            if isinstance(v, list):
                GEO[a] = (float(v[0]), float(v[1]))
            elif isinstance(v, dict) and "p" in v:
                # 장소 검색: 같은 시군구 주소인 첫 결과만 (엉뚱한 지역 같은 이름 공원 막기)
                sgg = a.split()[1] if len(a.split()) > 2 else ""
                hit = next((r for r in v["p"] if sgg and sgg in (r[3] or "")), None)
                GEO[a] = (float(hit[0]), float(hit[1])) if hit else None
            elif v is None:
                GEO[a] = None
            elif isinstance(v, dict) and shown[0] < 5:
                shown[0] += 1
                print("  브이월드 답:", a[:30], v)

    chunks = [todo[i:i + 40] for i in range(0, len(todo), 40)]
    with ThreadPoolExecutor(4) as ex:
        list(ex.map(one, chunks))


def clean_road(a):
    """도로명주소 뒤 괄호·건물 이름·층수를 떼고 「… 로/길 번호」까지만."""
    a = re.sub(r"\(.*?\)", "", a or "").strip()
    # 12-09: 「인천타워대로54번길 19」가 「…대로54」에서 잘리던 것 고침 — 번호 뒤가 띄어쓰기·쉼표·끝일 때만
    m = re.match(r"(.*?(?:로|길)\s*(?:지하\s*)?\d+(?:-\d+)?)(?=\s|,|$)", a)
    return (m.group(1) if m else a).strip()


def clean_lot(a):
    """지번 주소 뒤 「어울림공원」「일원」 같은 글을 떼고 「… 동/리/가 (산)번지」까지만."""
    a = re.sub(r"\(.*?\)", "", a or "").strip()
    m = re.match(r"(.*?(?:동|리|가|로)\d*가?\s+(?:산\s*)?\d+(?:-\d+)?)(?=\s|,|$|번지)", a)
    return (m.group(1) if m else a).strip()


def road_key(a):
    """도로명주소에서 「시군구 도로명 건물번호」만 (동·호·괄호 빼고)."""
    a = re.sub(r"\(.*?\)", "", a or "")
    a = re.sub(r"(로|길)\s+(\d+번?[가-힣]*길)", r"\1\2", a)
    w = a.split()
    gu = w[1] if len(w) > 1 else ""
    m = re.search(r"(\S+(?:로|길))\s+(\d+(?:-\d+)?)", a)
    return f"{gu} {m.group(1)} {m.group(2)}" if m else ""


def kapt_all():
    out, page = [], 1
    while True:
        j = dg("1613000/AptListService4/getTotalAptList4", pageNo=page, numOfRows=1000, _type="json")
        if not j:
            return None if not out else out
        body = (j.get("response") or {}).get("body") or {}
        items = body.get("items") or []
        if isinstance(items, dict):
            items = items.get("item") or []
        if isinstance(items, dict):
            items = [items]
        out += items
        if len(out) >= int(body.get("totalCount") or 0) or not items:
            return out
        page += 1


def build_apts(regions, bld):
    """전국 단지를 한 번에 — 좌표(브이월드, 없으면 같은 건물 가게) → 법정동으로 동네, 못 찾으면 가장 가까운 동네."""
    lst = kapt_all()
    if lst is None:
        print("  K-apt 단지 목록 막힘 (활용신청 필요) — 아파트 건너뜀")
        return None
    print(f"  K-apt 단지 {len(lst):,}곳")
    reg_of_ldong = {}
    for r in regions:
        for ld, n in r["_ldongs"].items():
            if n > reg_of_ldong.get(ld, ("", 0))[1]:
                reg_of_ldong[ld] = (r["id"], n)
    with ThreadPoolExecutor(6) as ex:  # 기본정보 미리 (지난번 받아 둔 건 건너뜀)
        list(ex.map(lambda it: kapt_basis(it.get("kaptCode")), [it for it in lst if it.get("kaptCode") not in KAPT_CACHE]))
    todo = sorted({((KAPT_CACHE.get(it.get("kaptCode")) or {}).get("doroJuso") or "").strip() for it in lst} - set(GEO) - {""})
    if VKEY:
        with ThreadPoolExecutor(6) as ex:
            list(ex.map(vworld, todo))
    apts = defaultdict(list)
    miss = 0
    for it in lst:
        code = it.get("kaptCode")
        b = KAPT_CACHE.get(code) or {}
        road = (b.get("doroJuso") or "").strip()
        yx = GEO.get(road) or bld.get(road_key(road))
        if not yx:
            miss += 1
            continue
        bjd = str(it.get("bjdCode") or b.get("bjdCode") or "")
        rid = reg_of_ldong.get(bjd, (None, 0))[0]
        if not rid:
            near = [r for r in regions if r["bbox"][0] <= yx[1] <= r["bbox"][2] and r["bbox"][1] <= yx[0] <= r["bbox"][3]]
            if not near:  # 이번에 만든 시도 밖 (시도만 골라 돌릴 때)
                continue
            rid = min(near, key=lambda r: (r["lat"] - yx[0]) ** 2 + (r["lng"] - yx[1]) ** 2)["id"]
        kind = (b.get("codeAptNm") or "").strip()
        apts[rid].append({"id": code, "n": (it.get("kaptName") or b.get("kaptName") or "").strip(), "k": "" if kind in ("", "아파트") else kind,
                          "a": road or (b.get("kaptAddr") or "").strip(), "t": (b.get("kaptTel") or "").strip(),
                          "h": int(b.get("kaptdaCnt") or 0), "y": round(yx[0], 6), "x": round(yx[1], 6)})
    got = sum(len(v) for v in apts.values())
    print(f"  아파트 {got:,}단지 (좌표 못 찾음 {miss})")
    # 좌표를 거의 못 찾았으면 (11-26: 브이월드 0건 → 229개 동네가 빈 목록으로 덮임) 이번엔 아무것도 쓰지 않는다
    if got < len(lst) * 0.3:
        print(f"  !! 좌표 찾은 단지가 너무 적음 ({got:,}/{len(lst):,}) — 기존 아파트 파일 그대로 둠")
        return None
    return apts


# ---------------- 3) 인허가 전화번호 ----------------
# 공공데이터포털 「행정안전부_○○ 조회서비스」 (업종마다 활용신청). 영업 중인 곳의 전화번호를 상호·도로명주소로 가게에 붙인다.
LICENSES = ["general_restaurants", "rest_cafes", "bakeries", "instant_food_processors", "livestock_retail",
            "beauty_salons", "barber_shops", "laundries", "public_baths", "building_sanitation",
            "pharmacies", "clinics", "hospitals", "optical_shops", "postpartum_care",
            "animal_hospitals", "pet_grooming", "animal_boarding",
            "fitness_centers", "martial_arts_dojo", "golf_practice_ranges", "karaoke_rooms", "pc_bangs"]


def norm_name(t):
    t = re.sub(r"\(.*?\)|주식회사|\(주\)|㈜|유한회사", "", t or "")
    return re.sub(r"[\s·\-_.,&]", "", t).lower()


LIC_UNTIL = [0.0]  # 인허가 전화번호 받기 마감 시각 (12-10: 응답이 막히면 5시간 내내 여기서 멈춰 전국 자료가 11-25 뒤로 한 번도 못 바뀜)


def lic_page(svc, page):
    if LIC_UNTIL[0] and time.time() > LIC_UNTIL[0]:
        return None, 0
    calls[svc] += 1
    q = {"serviceKey": KEY, "pageNo": page, "numOfRows": 100, "returnType": "json"}
    j = get_json(f"https://apis.data.go.kr/1741000/{svc}/info?" + urllib.parse.urlencode(q), tries=2, timeout=30)
    if not j:
        return None, 0
    body = (j.get("response") or {}).get("body") or {}
    items = (body.get("items") or {})
    items = items.get("item") if isinstance(items, dict) else items
    if isinstance(items, dict):
        items = [items]
    return items or [], int(body.get("totalCount") or 0)


def license_index():
    """도로명주소(도로명+번호) → [(상호, 전화)]  (영업 중이고 전화가 있는 곳만)"""
    idx = defaultdict(list)
    LIC_UNTIL[0] = time.time() + float(os.environ.get("LIC_MIN") or 40) * 60
    for svc in LICENSES:
        if time.time() > LIC_UNTIL[0]:
            print(f"  인허가: 시간 다 씀 — {svc}부터 건너뜀 (가게는 전화번호 없이 그대로 만듦, 번호는 누를 때 카카오로 찾음)")
            break
        first, total = lic_page(svc, 1)
        if first is None:
            print(f"  인허가 {svc}: 막힘 (활용신청 필요)")
            continue
        pages = math.ceil(total / 100)
        n = 0

        def take(items):
            nonlocal n
            for it in items or []:
                if (it.get("SALS_STTS_CD") or "") not in ("01", "1", "") and "영업" not in (it.get("SALS_STTS_NM") or ""):
                    continue
                tel = re.sub(r"[^0-9-]", "", it.get("TELNO") or "")
                if len(re.sub(r"\D", "", tel)) < 8:
                    continue
                k = road_key(it.get("ROAD_NM_ADDR") or "")
                if k:
                    idx[k].append((norm_name(it.get("BPLC_NM")), tel))
                    n += 1
        take(first)
        with ThreadPoolExecutor(8) as ex:
            for items, _ in ex.map(lambda p: lic_page(svc, p), range(2, pages + 1)):
                take(items)
        print(f"  인허가 {svc}: {total:,}건 중 전화 {n:,}")
    return idx


def add_phones(shops, idx):
    hit = 0
    for s in shops:
        cands = idx.get(road_key(s["a"]))
        if not cands:
            continue
        n = norm_name(s["n"])
        n1 = norm_name(s["n"].split(" ")[0])
        for nm, tel in cands:
            if nm and (nm == n or (len(n1) >= 2 and (n1 in nm or nm in n))):
                s["t"] = tel
                hit += 1
                break
    return hit


# ---------------- 4) 공중화장실 (행정안전부 공중화장실정보) ----------------
# 2025-02부터 원천에서 좌표가 빠짐 → 도로명주소를 브이월드로 좌표로 바꾸고(없으면 같은 건물 가게 좌표), 동네별 toilet_<동네>.json


# ---------------- 카카오 위치 찾기 (12-10, 브이월드로 못 찾은 화장실) ----------------
KKEY = os.environ.get("KAKAO_REST_KEY", "").strip()


def _kakao(path, q):
    calls["kakao"] += 1
    try:
        req = urllib.request.Request("https://dapi.kakao.com/v2/local/search/" + path + "?" + urllib.parse.urlencode(q), headers={"Authorization": "KakaoAK " + KKEY})
        with urllib.request.urlopen(req, timeout=10) as r:
            return (json.load(r).get("documents") or [])
    except Exception:
        return []


def kakao_addr(a):
    for d in _kakao("address.json", {"query": a, "size": 1})[:1]:
        try:
            return (float(d["y"]), float(d["x"]))
        except Exception:
            pass
    return None


def kakao_place(q, gu):
    """「시도 시군구 공원이름」 — 결과 주소가 같은 시군구일 때만 씀"""
    for d in _kakao("keyword.json", {"query": q, "size": 3}):
        if gu and gu not in (d.get("address_name") or ""):
            continue
        try:
            return (float(d["y"]), float(d["x"]))
        except Exception:
            pass
    return None


def toilet_all():
    first, total = None, 0
    def page(n):
        calls["toilet"] += 1
        q = {"serviceKey": KEY, "pageNo": n, "numOfRows": 100, "returnType": "json"}
        j = get_json("https://apis.data.go.kr/1741000/public_restroom_info_v2/info_v2?" + urllib.parse.urlencode(q), tries=4)
        body = (((j or {}).get("response") or {}).get("body") or {})
        items = (body.get("items") or {})
        items = items.get("item") if isinstance(items, dict) else items
        return (items if isinstance(items, list) else ([items] if items else [])), int(body.get("totalCount") or 0)
    # 12-09: 공공데이터 하루 호출 한도(1,000번) 때문에, 받은 원본을 저장해 한 달 동안 다시 씀
    keep = ("MNG_NO", "RSTRM_NM", "SE_NM", "LCTN_ROAD_NM_ADDR", "LCTN_LOTNO_ADDR", "MALE_TOILT_CNT", "MALE_URNL_CNT",
            "FEMALE_TOILT_CNT", "MALE_FRDBL_TOILT_CNT", "FEMALE_FRDBL_TOILT_CNT", "DIAP_EXCHCON_EN", "EMRGNCBLL_INSTL_YN",
            "RSTRM_ENTRAN_CCTV_INSTL_EN", "OPN_HR", "OPN_HR_DTL", "MNG_INST_NM", "TELNO")
    cache = os.path.join(OUT, "_toilet_raw.json")
    try:
        c = json.load(open(cache, encoding="utf-8"))
        # 12-09 대표님: 화장실은 잘 안 바뀌니 한 번 받으면 한 달 동안 그대로 쓴다
        if time.time() - c.get("t", 0) < 30 * 86400 and c.get("items") and c.get("full"):  # 12-10: 다 받은 저장본만
            print(f"  화장실 원본 저장본 사용 {len(c['items']):,}곳")
            return c["items"]
    except Exception:
        c = None
    first, total = page(1)
    if not total:
        print("  화장실 자료 못 받음")
        return (c or {}).get("items") or []
    out = list(first)
    pages = list(range(2, math.ceil(total / 100) + 1))
    miss_pages = []
    with ThreadPoolExecutor(6) as ex:
        for n, (items, _) in zip(pages, ex.map(page, pages)):
            out += items
            if not items:
                miss_pages.append(n)
    # 12-10: 중간에 끊긴 쪽(매번 3천 곳쯤 빠짐)은 천천히 한 번 더
    for n in miss_pages:
        time.sleep(1)
        out += page(n)[0]
    # 그래도 빠진 곳은 예전 저장본에서 채움 (관리번호 기준)
    have = {it.get("MNG_NO") for it in out}
    out += [it for it in ((c or {}).get("items") or []) if it.get("MNG_NO") not in have]
    print(f"  화장실 {len(out):,}/{total:,}곳")
    if len(out) > total * 0.9:
        dump("_toilet_raw.json", {"t": time.time(), "full": len(out) >= total * 0.99, "items": [{k: it.get(k) for k in keep if it.get(k) not in (None, "")} for it in out]})
    return out


def num(v):
    try:
        return int(float(v or 0))
    except Exception:
        return 0


def build_toilets(regions, bld):
    lst = toilet_all()
    if not lst:
        return None
    # 12-09: 위치를 못 찾던 화장실이 전국 53,590곳 중 43,246곳(81%) — 도로명 그대로만 찾아서.
    #   ① 도로명 그대로 ② 괄호·건물 이름 뗀 도로명 ③ 지번 주소 순으로 찾는다 (공원 화장실은 지번만 있는 곳이 많음)
    def tries_of(it):
        road = (it.get("LCTN_ROAD_NM_ADDR") or "").strip()
        lot = (it.get("LCTN_LOTNO_ADDR") or "").strip()
        out = []
        if road:
            out.append((road, "road"))
            c = clean_road(road)
            if c and c != road:
                out.append((c, "road"))
        if lot:
            out.append((clean_lot(lot), "parcel"))
        return out

    global VW_DEADLINE  # 시간은 화장실 위치 찾기를 시작할 때부터 셈
    VW_DEADLINE = time.time() + float(os.environ.get("VW_HOURS") or 3.5) * 3600

    use_relay = bool(VKEY and RELAY)

    def find(it):
        pq = place_query(it)
        for a, kind in tries_of(it) + ([pq] if pq else []):
            yx = GEO.get(a) or (bld.get(road_key(a)) if kind == "road" else None)
            if yx:
                return yx
            if VKEY and not use_relay and kind != "place":
                yx = vworld(a, kind)
                if yx:
                    return yx
        return None

    PLACE_WORD = re.compile(r"공원|유원지|광장|해수욕장|해변|수변|둘레길|등산로|약수터|체육|운동장|산림|숲|휴양|캠핑|생태|하천|천변|주차장|쉼터|전망|공영")

    def place_query(it):
        """주소로 못 찾는 공원 화장실은 「시도 시군구 공원이름」으로 장소 검색 (12-09)."""
        name = re.sub(r"\(.*?\)", "", it.get("RSTRM_NM") or "")
        name = re.sub(r"(공중|개방)?화장실|남자|여자|[-_ ]?\d+$|\d+호$", "", name).strip(" -_")
        if not name or not PLACE_WORD.search(name):
            return None
        addr = (it.get("LCTN_ROAD_NM_ADDR") or it.get("LCTN_LOTNO_ADDR") or "").split()
        if len(addr) < 2:
            return None
        return ("place:" + " ".join(addr[:2]) + " " + name, "place")

    if use_relay:
        # 건물 위치로 못 찾는 것만 모아, 도로명 → 괄호 뗀 도로명 → 지번 순서로 차례차례 중계에 묻는다
        for step in range(3):
            need = []
            for it in lst:
                if find(it):
                    continue
                tr = [p for p in tries_of(it) if p[0] not in GEO]
                if tr:
                    need.append(tr[0])
            if not need or time.time() > VW_DEADLINE:
                break
            relay_fill(need)
        # 4단계: 그래도 못 찾은 공원 화장실은 이름으로 장소 검색
        need = [q for it in lst if not find(it) for q in [place_query(it)] if q and q[0] not in GEO]
        if need and time.time() < VW_DEADLINE:
            relay_fill(need)

    # 12-10: 브이월드로도 못 찾은 절반(약 2만 2천 곳)은 카카오 주소·장소 검색으로 한 번 더 (하루 10만 번 안)
    if KKEY:
        left = [it for it in lst if not find(it)]
        print(f"  카카오로 다시 찾기 {len(left):,}곳")
        def kfill(it):
            for a, kind in tries_of(it):
                yx = kakao_addr(a)
                if yx:
                    GEO[a] = yx
                    return 1
            pq = place_query(it)
            if pq:
                q = pq[0][6:]
                yx = kakao_place(q, q.split()[1] if len(q.split()) > 1 else "")
                if yx:
                    GEO[pq[0]] = yx
                    return 1
            return 0
        with ThreadPoolExecutor(8) as ex:
            got = sum(ex.map(kfill, left))
        print(f"  카카오로 찾음 {got:,}곳 · 부른 횟수 {calls['kakao']:,}")

    found = {}
    if use_relay:
        found = {i: find(it) for i, it in enumerate(lst)}
    elif VKEY:
        with ThreadPoolExecutor(6) as ex:
            for i, yx in enumerate(ex.map(find, lst)):
                found[i] = yx
    # 12-10 대표님: 「인천대교 밑 공원 화장실이 안 나옴」 — 큰 공원은 화장실 여러 곳이 공원 주소 한 점에 겹쳐
    #   하나만 보였음. 같은 점에 2곳 이상이면 「이름 + 화장실」을 그 점 1.5km 안에서 카카오로 찾아 실제 자리로
    if KKEY:
        by_pt = defaultdict(list)
        for i, yx in found.items():
            if yx:
                by_pt[(round(yx[0], 5), round(yx[1], 5))].append(i)
        moved = 0

        def spot(i):
            it, yx = lst[i], found[i]
            base = re.sub(r"\(.*?\)|[-_ ]?\d+$|(공중|개방)?화장실", "", it.get("RSTRM_NM") or "").strip()
            sub = " ".join(re.findall(r"\((.*?)\)", it.get("RSTRM_NM") or ""))
            for q in ([f"{base} {sub} 화장실"] if sub else []) + [f"{base} 화장실"]:
                docs = _kakao("keyword.json", {"query": q.strip(), "x": yx[1], "y": yx[0], "radius": 1500, "size": 5, "sort": "distance"})
                key = re.sub(r"\s+", "", base)
                # 12-10: 이름이 실제로 들어간 화장실만 (역 화장실이 옆 공원 화장실로 옮겨 가던 것 막음)
                docs = [d for d in docs if "화장실" in (d.get("place_name", "") + d.get("category_name", ""))
                        and key and key in re.sub(r"\s+", "", d.get("place_name", ""))]
                if docs:
                    return i, [(float(d["y"]), float(d["x"])) for d in docs]
            return i, []

        # 역(지하철) 화장실은 역 안이라 그대로 둠
        groups = [[i for i in g if not re.search(r"역\d|역$", re.sub(r"\(.*?\)", "", lst[i].get("RSTRM_NM") or "").strip())] for g in by_pt.values() if len(g) > 1]
        groups = [g for g in groups if len(g) > 1]
        with ThreadPoolExecutor(8) as ex:
            for g in groups:
                taken = set()
                for i, cands in ex.map(spot, g):
                    for c in cands:
                        k = (round(c[0], 5), round(c[1], 5))
                        if k not in taken:
                            taken.add(k)
                            found[i] = c
                            moved += 1
                            break
        print(f"  한 점에 겹친 화장실 {sum(len(g) for g in groups):,}곳 중 실제 자리 찾음 {moved:,}곳")

    # 12-10 대표님: 자료엔 「OO공원 일원」뿐이라 자리를 못 찾는 곳은 직접 본 자리로 고정 (collector/toilet_fix.json)
    try:
        fix = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "toilet_fix.json"), encoding="utf-8"))
    except Exception:
        fix = {}
    if fix:
        nfix = 0
        def fix_yx(v):
            # [위도, 경도, 동네말] 또는 {"q": 카카오에서 찾을 이름, "in": 동네말}
            if isinstance(v, list):
                return (v[0], v[1]), (v[2] if v[2:] else "")
            if isinstance(v, dict) and KKEY:
                for d in _kakao("keyword.json", {"query": v["q"], "size": 3}):
                    if v.get("in", "") in (d.get("address_name") or ""):
                        return (float(d["y"]), float(d["x"])), v.get("in", "")
            return None, ""

        for i, it in enumerate(lst):
            v = fix.get((it.get("RSTRM_NM") or "").strip())
            if not v:
                continue
            yx, where = fix_yx(v)
            addr = (it.get("LCTN_ROAD_NM_ADDR") or "") + (it.get("LCTN_LOTNO_ADDR") or "")
            if yx and where in addr:
                found[i] = yx
                nfix += 1
        print(f"  직접 고정한 화장실 자리 {nfix}곳")

    out = defaultdict(list)
    miss = 0
    miss_shown = [0]
    for i, it in enumerate(lst):
        road = (it.get("LCTN_ROAD_NM_ADDR") or "").strip()
        yx = found.get(i) if VKEY else (GEO.get(road) or bld.get(road_key(road)))
        if not yx:
            miss += 1
            # 12-09: 못 찾는 주소가 어떤 모양인지 보려고 인천 연수구 몇 건을 남김
            if "송도" in (road + (it.get("LCTN_LOTNO_ADDR") or "")) and miss_shown[0] < 60:
                miss_shown[0] += 1
                print("  못 찾음 예:", (it.get("RSTRM_NM") or "")[:20], "| 도로명:", road[:50], "| 지번:", (it.get("LCTN_LOTNO_ADDR") or "")[:50])
            continue
        near = [r for r in regions if r["bbox"][0] <= yx[1] <= r["bbox"][2] and r["bbox"][1] <= yx[0] <= r["bbox"][3]]
        if not near:
            continue
        rid = min(near, key=lambda r: (r["lat"] - yx[0]) ** 2 + (r["lng"] - yx[1]) ** 2)["id"]
        m = num(it.get("MALE_TOILT_CNT")) + num(it.get("MALE_URNL_CNT"))
        f = num(it.get("FEMALE_TOILT_CNT"))
        out[rid].append({
            "id": it.get("MNG_NO", ""), "n": (it.get("RSTRM_NM") or "").strip(), "k": (it.get("SE_NM") or "").strip(),
            "a": road or (it.get("LCTN_LOTNO_ADDR") or "").strip(),
            "h": (it.get("OPN_HR") or "").strip(), "hd": (it.get("OPN_HR_DTL") or "").strip(),
            "m": m, "f": f,
            "d": num(it.get("MALE_FRDBL_TOILT_CNT")) + num(it.get("FEMALE_FRDBL_TOILT_CNT")) > 0,
            "b": (it.get("DIAP_EXCHCON_EN") or "") == "Y", "e": (it.get("EMRGNCBLL_INSTL_YN") or "") == "Y",
            "c": (it.get("RSTRM_ENTRAN_CCTV_INSTL_EN") or "") == "Y",
            "o": (it.get("MNG_INST_NM") or "").strip(), "t": (it.get("TELNO") or "").strip(),
            "y": round(yx[0], 6), "x": round(yx[1], 6),
        })
    # 12-10 대표님: 나라 자료에 아예 없는 화장실(인천경제청이 관리하는 송도 공원 등)은 직접 더함 (toilet_fix.json 「_더하기」)
    for e in (fix.get("_더하기") or []) if fix else []:
        yx, _ = fix_yx(e.get("at") or {"q": e["q"], "in": e.get("in", "")})
        if not yx:
            print("  !! 더할 화장실 자리 못 찾음:", e.get("n"))
            continue
        near = [r for r in regions if r["bbox"][0] <= yx[1] <= r["bbox"][2] and r["bbox"][1] <= yx[0] <= r["bbox"][3]]
        if not near:
            continue
        rid = min(near, key=lambda r: (r["lat"] - yx[0]) ** 2 + (r["lng"] - yx[1]) ** 2)["id"]
        out[rid].append({"id": "fix:" + e["n"], "n": e["n"], "k": "공중화장실", "a": e.get("a", ""), "h": e.get("h", ""), "hd": "",
                         "m": 0, "f": 0, "d": False, "b": False, "e": False, "c": False, "o": e.get("o", ""), "t": "",
                         "y": round(yx[0], 6), "x": round(yx[1], 6)})
        print("  더한 화장실:", e["n"], yx)
    # 12-13 전국 점검(남원 「근처 화장실 0곳」 지속): 남원·부안·봉화·산청·군포·금천처럼 시군구가 나라 자료(행안부)에
    # 한 곳도 안 올린 곳은 카카오 장소 검색 「공중화장실」로 채운다 (그 시군구 주소인 곳만, 최대 45곳)
    if KKEY:
        for r in regions:
            if "/" in r["name"]:  # 「송도/연수」처럼 나눠 놓은 동네는 이름으로 못 가림 — 건너뜀
                continue
            own = [t for t in out.get(r["id"], []) if r["name"].split(" ")[0] in (t.get("a") or "")]
            if len(own) >= 3:
                continue
            gu = r["name"].split(" ")[0]
            b = r["bbox"]
            have = {(t["n"], round(t["y"], 4)) for t in out.get(r["id"], [])}
            added = 0
            for page in (1, 2, 3):
                docs = _kakao("keyword.json", {"query": "공중화장실", "rect": f"{b[0]},{b[1]},{b[2]},{b[3]}", "size": 15, "page": page})
                for d in docs:
                    addr = d.get("road_address_name") or d.get("address_name") or ""
                    if gu not in addr:
                        continue
                    try:
                        y, x = float(d["y"]), float(d["x"])
                    except Exception:  # noqa: BLE001
                        continue
                    if (d.get("place_name"), round(y, 4)) in have:
                        continue
                    out[r["id"]].append({"id": "kakao:" + str(d.get("id")), "n": d.get("place_name") or "공중화장실", "k": "공중화장실",
                                         "a": addr, "h": "", "hd": "", "m": 0, "f": 0, "d": False, "b": False, "e": False, "c": False,
                                         "o": "", "t": d.get("phone") or "", "y": round(y, 6), "x": round(x, 6)})
                    added += 1
                if len(docs) < 15:
                    break
            if added:
                print(f"  나라 자료에 없는 {r['name']}: 카카오로 화장실 {added}곳 더함")
    print(f"  화장실 위치 찾음 {sum(len(v) for v in out.values()):,}곳 (못 찾음 {miss:,})")
    return out

# ---------------- 저장 ----------------
# K-apt 기본정보·브이월드 좌표는 공공 자료라 다음 번을 위해 store 에 남겨 둔다 (하루 호출 한도 나눠 쓰기)
def load_caches():
    for name, d in (("_kapt.json", KAPT_CACHE), ("_geo.json", GEO)):
        try:
            for k, v in json.load(open(os.path.join(OUT, name), encoding="utf-8")).items():
                d[k] = tuple(v) if isinstance(v, list) else v
        except Exception:
            pass


def save_caches():
    # 비어 있으면 쓰지 않는다 (예전 좌표·기본정보를 빈 파일로 덮지 않게, 11-28)
    k = {a: v for a, v in KAPT_CACHE.items() if v}
    # 12-09: 브이월드가 「없음」이라 답한 주소도 [] 로 남겨, 하루 한도를 같은 주소에 다시 쓰지 않게
    g = {a: (v if v else []) for a, v in GEO.items()}
    if k:
        dump("_kapt.json", k)
    if any(g.values()):
        dump("_geo.json", g)


def _has_list(name, key):
    try:
        return bool(json.load(open(os.path.join(OUT, name), encoding="utf-8")).get(key))
    except Exception:
        return False


def dump(name, obj):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, separators=(",", ":"))


def main():
    if not KEY:
        print("DATA_GO_KR_KEY 가 없어 건너뜁니다.")
        return 0
    want = [x.strip() for x in os.environ.get("SIDO", "").split(",") if x.strip()]
    reg_path = os.path.join(OUT, "regions.json")
    try:
        reg = json.load(open(reg_path, encoding="utf-8"))
    except Exception:
        reg = {"sido": []}
    reg["note"] = "동네 목록 — 전국 시군구(큰 곳은 나눔). 소상공인 상가정보·K-apt·인허가로 만듦(카카오 자료는 저장하지 않음)."
    have = {s["name"]: s for s in reg.get("sido", [])}
    lic = license_index() if os.environ.get("PHONES", "1") == "1" and os.environ.get("REUSE") != "1" else {}
    load_caches()
    all_regions, bld = [], {}
    done_names = set()
    if os.environ.get("REUSE") == "1":  # 가게는 다시 받지 않고 store 에 있는 것으로 (화장실·아파트만 다시 만들 때)
        for sd in reg.get("sido", []):
            for r in sd.get("areas", []):
                try:
                    shs = json.load(open(os.path.join(OUT, f"{r['id']}.json"), encoding="utf-8")).get("shops", [])
                    for sh in shs:
                        k = road_key(sh.get("a", ""))
                        if k and k not in bld:
                            bld[k] = (sh["y"], sh["x"])
                    if shs:
                        r["lat"], r["lng"] = center_of(shs)
                except Exception:
                    pass
                all_regions.append({**r, "_ldongs": Counter()})
        print(f"  다시 쓰기: 동네 {len(all_regions)}곳 · 건물 {len(bld):,}곳")
    for code, sname in ([] if os.environ.get("REUSE") == "1" else SIDO):
        if want and code not in want:
            continue
        print(f"[{sname} {code}]")
        raw = sdsc_sido(code)
        if not raw and sname in SIDO_BOX and sname not in done_names:
            raw = sdsc_box(sname, SIDO_BOX[sname])
        if not raw:
            continue
        shops = [s for s in (shop_of(it) for it in raw) if s]
        # 같은 이름·같은 주소 두 번은 하나로 (12-19 「지에스25현대더 테라스점」 2번)
        _seen = set()
        shops = [s for s in shops if not ((re.sub(r"\s", "", s["n"]), re.sub(r"\s", "", s["a"])) in _seen or _seen.add((re.sub(r"\s", "", s["n"]), re.sub(r"\s", "", s["a"]))))]
        if lic:
            print(f"  전화번호 붙임 {add_phones(shops, lic):,}곳")
        regions = build_regions(sname, shops)
        for sh in shops:
            k = road_key(sh["a"])
            if k and k not in bld:
                bld[k] = (sh["y"], sh["x"])
        for r in regions:
            ps = sorted(r.pop("_shops"), key=lambda z: (z["c"][0], z["n"]))
            clean = [{k: v for k, v in x.items() if not k.startswith("_")} for x in ps]
            dump(f"{r['id']}.json", {"area": r["name"], "area_id": r["id"], "updated": NOW, "count": len(clean), "src": "소상공인시장진흥공단 상가(상권)정보", "shops": clean})
        all_regions += regions
        entry = {"name": sname, "areas": [{k: v for k, v in r.items() if not k.startswith("_")} for r in regions]}
        if sname in done_names:  # 강원 51·42 처럼 코드가 둘인 곳
            have[sname]["areas"] += entry["areas"]
        else:
            have[sname] = entry
            done_names.add(sname)
        print(f"  동네 {len(regions)}곳 · 가게 {len(shops):,}곳")
        del raw, shops
    if all_regions and os.environ.get("APTS", "1") == "1":
        # 12-12 김부장: 12-10 전남광주 실행이 여기서 멈춰(도로명주소가 비어 있는 단지) 동네 목록까지 못 올라가
        # 광주·전남 27곳이 전국 목록에서 통째로 빠졌다 → 아파트에서 실패해도 동네·가게·화장실은 저장되게
        try:
            apts = build_apts(all_regions, bld)
        except Exception as e:  # noqa: BLE001
            print(f"  !! 아파트 만들기 실패 — 기존 아파트 파일 그대로 둠: {e}")
            apts = None
        if apts is not None:
            for r in all_regions:
                al = sorted(apts.get(r["id"], []), key=lambda z: z["n"])
                if not al and _has_list(f"apt_{r['id']}.json", "apts"):
                    continue  # 이번에 0곳인데 예전 자료가 있으면 덮지 않음
                dump(f"apt_{r['id']}.json", {"area_id": r["id"], "updated": NOW, "src": "공동주택관리정보시스템(K-apt)", "apts": al})
    if all_regions and os.environ.get("TOILETS", "1") == "1":
        try:
            tl = build_toilets(all_regions, bld)
        except Exception as e:  # noqa: BLE001  (12-12: 실패해도 동네 목록은 저장되게)
            print(f"  !! 화장실 만들기 실패 — 기존 파일 그대로 둠: {e}")
            tl = None
        if tl is not None:
            for r in all_regions:
                dump(f"toilet_{r['id']}.json", {"area_id": r["id"], "updated": NOW, "src": "행정안전부 공중화장실정보", "toilets": sorted(tl.get(r["id"], []), key=lambda z: z["n"])})
    save_caches()
    order = [n for _, n in SIDO]
    reg["sido"] = sorted(have.values(), key=lambda s: order.index(s["name"]) if s["name"] in order else 99)
    with open(reg_path, "w", encoding="utf-8") as f:
        json.dump(reg, f, ensure_ascii=False, indent=1)
    # 12-24 대표님 「구월동이 왜 간석으로 잡혀」: 나눈 구의 경계 지도도 같은 자료로 함께 (앱이 네모 범위 대신 이걸 씀)
    try:
        import area_split
        m = area_split.build(OUT)
        if m:
            with open(os.path.join(OUT, "area_split.json"), "w", encoding="utf-8") as f:
                json.dump(m, f, separators=(",", ":"))
            print(f"  나눈 구 {len(m)}곳 경계 지도")
    except Exception as e:  # noqa: BLE001
        print(f"  !! 경계 지도 만들기 실패 — 기존 파일 그대로 둠: {e}")
    print("끝 · 부른 횟수", dict(calls))
    return 0


if __name__ == "__main__":
    sys.exit(main())
