"""여러 기능이 같이 쓰는 「전국 장소 → 0.1도 칸」 도우미 (12-09, 육아·문화·학교 자료).

collector/features/<기능>.py 에서 `sys.path` 에 collector 를 넣고 `import placetiles as pt` 로 쓴다.
앱은 lib/core/places.dart 의 tilePlaces('<기능>/<종류>', 위치) 로 받는다.

칸 파일: web/data/<기능>/<종류>/t/<위도*10 내림>_<경도*10 내림>.json = {"t": 칸, "p": [장소…]}
장소 한 곳 (빈 칸은 뺌):
  id 번호 · n 이름 · s 짧은 설명(종류) · a 주소 · tel 전화 · u 홈페이지 · y/x 위경도
  g [꼬리표…] (예: 「실내」「무료」) · r [[이름, 값]…] 자세히 줄
  w [평일 열기, 닫기, 토 열기, 닫기, 일·공휴일 열기, 닫기] ("09:00") · off 쉬는 날 글 (예: 「매주 월요일」)
"""
import json
import math
import os
import re
import shutil
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "web", "data")
KST = timezone(timedelta(hours=9))
TILE = 10


def _keys():
    return [KEY] if "%" in KEY else [urllib.parse.quote(KEY, safe=""), KEY]


def _items_json(j):
    root = j.get("response", j) if isinstance(j, dict) else {}
    head = root.get("header", {}) or {}
    body = root.get("body", root) or {}
    code = str(head.get("resultCode", "00"))
    if code not in ("00", "0", "03", "INFO-000"):
        raise RuntimeError(f"결과 코드 {code} {head.get('resultMsg')}")
    items = body.get("items")
    if items is None:
        items = body.get("item") or []
    if isinstance(items, dict):
        items = items.get("item") or []
    if isinstance(items, dict):
        items = [items]
    total = body.get("totalCount") or body.get("totalCnt") or root.get("totalCount") or 0
    return list(items or []), int(str(total or 0) or 0)


def _items_xml(txt):
    r = ET.fromstring(txt.encode("utf-8"))
    code = (r.findtext(".//resultCode") or "00").strip()
    if code not in ("00", "0", "03"):
        raise RuntimeError(f"결과 코드 {code} {r.findtext('.//resultMsg')}")
    items = [{c.tag: (c.text or "").strip() for c in it} for it in r.iter("item")]
    total = r.findtext(".//totalCount") or r.findtext(".//totalCnt") or "0"
    return items, int(re.sub(r"\D", "", total) or 0)


def call(url, params, key_name="serviceKey"):
    """공공데이터 부르기 → (목록, 전체 수). JSON·XML 둘 다. 열쇠 모양 둘 다 시도."""
    q = urllib.parse.urlencode(params)
    last = None
    for k in _keys():
        for tryn in range(3):
            try:
                req = urllib.request.Request(f"{url}?{key_name}={k}&{q}", headers={"User-Agent": "Mozilla/5.0 needzkok"})
                with urllib.request.urlopen(req, timeout=50) as r:
                    txt = r.read().decode("utf-8", "replace").strip()
                if txt.startswith("<"):
                    if "SERVICE_KEY" in txt or "<OpenAPI_ServiceResponse" in txt:
                        last = "열쇠 오류: " + re.sub(r"\s+", " ", txt[:200])
                        break
                    return _items_xml(txt)
                return _items_json(json.loads(txt))
            except RuntimeError as e:
                last = str(e)
                break
            except Exception as e:  # noqa: BLE001 — 잠깐 막히면 쉬었다 다시
                last = str(e)
                time.sleep(2 * (tryn + 1))
    raise RuntimeError(last or "알 수 없는 오류")


def call_all(url, params, rows=1000, page_key="pageNo", rows_key="numOfRows", limit=400):
    first, total = call(url, {**params, page_key: 1, rows_key: rows})
    out = list(first)
    pages = min(limit, max(1, math.ceil(total / rows)))
    for p in range(2, pages + 1):
        try:
            items, _ = call(url, {**params, page_key: p, rows_key: rows})
        except Exception as e:  # noqa: BLE001
            print(f"  {p}쪽 실패: {e}")
            continue
        if not items:
            break
        out += items
        time.sleep(0.15)
    return out, total


def std(table, rows=1000):
    """표준데이터 (api.data.go.kr/openapi/<표>) 전부"""
    return call_all(f"https://api.data.go.kr/openapi/{table}", {"type": "json"}, rows=rows)


def pick(x, *keys):
    for k in keys:
        v = x.get(k)
        if v is not None:
            s = str(v).strip()
            if s and s not in ("-", "null", "None", "없음", "해당없음"):
                return s
    return ""


def hhmm(v):
    s = re.sub(r"\D", "", str(v or ""))
    if not s:
        return ""
    s = s.zfill(4)[:4]
    return f"{s[:2]}:{s[2:]}"


def ymd(v):
    s = re.sub(r"\D", "", str(v or ""))[:8]
    return f"{s[:4]}.{s[4:6]}.{s[6:8]}" if len(s) == 8 else ""


def num(v):
    try:
        return int(float(str(v).replace(",", "").strip() or 0))
    except Exception:  # noqa: BLE001
        return 0


def latlng(y, x):
    try:
        lat, lng = float(y or 0), float(x or 0)
    except Exception:  # noqa: BLE001
        return None
    if 120 < lat < 135 and 30 < lng < 45:
        lat, lng = lng, lat
    if not (33 < lat < 39 and 124 < lng < 132):
        return None
    return round(lat, 6), round(lng, 6)


def tm5174_to_wgs(x, y):
    """행정안전부 인허가 자료 좌표 EPSG:5174 → 위경도 (pet_public.py 와 같은 계산)"""
    a = 6377397.155; f = 1 / 299.1528128; e2 = 2 * f - f * f; ep2 = e2 / (1 - e2)
    lat0 = math.radians(38); lon0 = math.radians(127.0028902777778); k0 = 1; FE = 200000; FN = 500000

    def M(phi):
        return a * ((1 - e2 / 4 - 3 * e2 ** 2 / 64 - 5 * e2 ** 3 / 256) * phi - (3 * e2 / 8 + 3 * e2 ** 2 / 32 + 45 * e2 ** 3 / 1024) * math.sin(2 * phi)
                    + (15 * e2 ** 2 / 256 + 45 * e2 ** 3 / 1024) * math.sin(4 * phi) - (35 * e2 ** 3 / 3072) * math.sin(6 * phi))
    m = M(lat0) + (y - FN) / k0
    mu = m / (a * (1 - e2 / 4 - 3 * e2 ** 2 / 64 - 5 * e2 ** 3 / 256)); e1 = (1 - math.sqrt(1 - e2)) / (1 + math.sqrt(1 - e2))
    p1 = mu + (3 * e1 / 2 - 27 * e1 ** 3 / 32) * math.sin(2 * mu) + (21 * e1 ** 2 / 16 - 55 * e1 ** 4 / 32) * math.sin(4 * mu) + (151 * e1 ** 3 / 96) * math.sin(6 * mu) + (1097 * e1 ** 4 / 512) * math.sin(8 * mu)
    C1 = ep2 * math.cos(p1) ** 2; T1 = math.tan(p1) ** 2; N1 = a / math.sqrt(1 - e2 * math.sin(p1) ** 2); R1 = a * (1 - e2) / (1 - e2 * math.sin(p1) ** 2) ** 1.5; D = (x - FE) / (N1 * k0)
    lat = p1 - (N1 * math.tan(p1) / R1) * (D * D / 2 - (5 + 3 * T1 + 10 * C1 - 4 * C1 * C1 - 9 * ep2) * D ** 4 / 24 + (61 + 90 * T1 + 298 * C1 + 45 * T1 * T1 - 252 * ep2 - 3 * C1 * C1) * D ** 6 / 720)
    lon = lon0 + (D - (1 + 2 * T1 + C1) * D ** 3 / 6 + (5 - 2 * C1 + 28 * T1 - 3 * C1 * C1 + 8 * ep2 + 24 * T1 * T1) * D ** 5 / 120) / math.cos(p1)
    N = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
    X = N * math.cos(lat) * math.cos(lon); Y = N * math.cos(lat) * math.sin(lon); Z = N * (1 - e2) * math.sin(lat)
    X += -146.43; Y += 507.89; Z += 681.46
    a2 = 6378137.0; f2 = 1 / 298.257223563; e22 = 2 * f2 - f2 * f2
    lon2 = math.atan2(Y, X); p = math.hypot(X, Y); lat2 = math.atan2(Z, p * (1 - e22))
    for _ in range(6):
        N2 = a2 / math.sqrt(1 - e22 * math.sin(lat2) ** 2); lat2 = math.atan2(Z + e22 * N2 * math.sin(lat2), p)
    return math.degrees(lat2), math.degrees(lon2)


def fresh(folder, days):
    """지난번에 받은 지 days 일이 안 됐으면 True (FORCE_PLACES=1 이면 늘 False)"""
    if os.environ.get("FORCE_PLACES") == "1":
        return False
    try:
        m = json.load(open(os.path.join(DATA, folder, "meta.json"), encoding="utf-8"))
        if m.get("error") or not m.get("count"):
            return False
        return datetime.now(KST) - datetime.fromisoformat(m["updated"]) < timedelta(days=days)
    except Exception:  # noqa: BLE001
        return False


# 바뀐 행정구역 이름 (12-19 「인천광역시 남구 수봉안길」 → 미추홀구, 2018년 변경)
_OLD_GU = [(r"^(인천(?:광역시)?)\s+남구\b", r"\1 미추홀구")]


def fix_addr(a):
    for pat, rep in _OLD_GU:
        a = re.sub(pat, rep, a)
    return a


def save(folder, places, source, minimum=50, sample=None):
    """장소 목록 → 칸 파일. 너무 적으면 지난 자료를 지킨다. 저장한 수를 돌려줌."""
    seen, tiles = set(), {}
    for o in places:
        if not o or "y" not in o:
            continue
        if o.get("a"):
            o["a"] = fix_addr(o["a"])
        k = o.get("id") or f"{o['n']}{o['y']}{o['x']}"
        # 같은 이름·같은 주소는 한 번만 (12-19 「인천광역시립박물관」 좌표만 조금 달라 두 번)
        k2 = (re.sub(r"\s", "", str(o.get("n", ""))), re.sub(r"\s", "", str(o.get("a", ""))))
        if k in seen or (k2[1] and k2 in seen):
            continue
        seen.add(k)
        seen.add(k2)
        o = {kk: v for kk, v in o.items() if v not in ("", None, [], 0) or kk in ("y", "x", "n")}
        t = f"{math.floor(o['y'] * TILE)}_{math.floor(o['x'] * TILE)}"
        tiles.setdefault(t, []).append(o)
    count = sum(len(v) for v in tiles.values())
    out = os.path.join(DATA, folder)
    os.makedirs(out, exist_ok=True)
    meta = {"updated": datetime.now(KST).isoformat(timespec="minutes"), "count": count, "tiles": len(tiles), "tile": TILE, "source": source}
    if sample is not None:
        meta["sample"] = sample  # 원본 한 줄 (칸 이름 확인용 — 열쇠는 들어 있지 않음)
    if count < minimum:
        meta["error"] = f"{count}곳만 받아져 저장하지 않음"
        try:
            old = json.load(open(os.path.join(out, "meta.json"), encoding="utf-8"))
            if old.get("count", 0) >= minimum:
                old["last_try"] = meta
                meta = old
        except Exception:  # noqa: BLE001
            pass
        json.dump(meta, open(os.path.join(out, "meta.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        print(f"{folder}: {count}곳만 받아져 저장하지 않음")
        return 0
    tmp = os.path.join(out, "_t")
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for t, v in tiles.items():
        v.sort(key=lambda o: (o["y"], o["x"]))
        with open(os.path.join(tmp, f"{t}.json"), "w", encoding="utf-8") as f:
            json.dump({"t": t, "p": v}, f, ensure_ascii=False, separators=(",", ":"))
    final = os.path.join(out, "t")
    shutil.rmtree(final, ignore_errors=True)
    os.replace(tmp, final)
    json.dump(meta, open(os.path.join(out, "meta.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"{folder}: {count}곳 · 칸 {len(tiles)}개 저장")
    return count


def fail(folder, err, sample=None):
    """받기 실패 — 지난 자료는 두고 meta 에 이유만 적는다"""
    out = os.path.join(DATA, folder)
    os.makedirs(out, exist_ok=True)
    p = os.path.join(out, "meta.json")
    try:
        meta = json.load(open(p, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        meta = {}
    meta["last_error"] = {"at": datetime.now(KST).isoformat(timespec="minutes"), "error": str(err)[:300]}
    if sample is not None:
        meta["sample"] = sample
    json.dump(meta, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"{folder}: 실패 — {err}")


def run(folder, days, fn):
    """한 종류 모으기: 새것이면 건너뜀, 실패해도 다른 종류는 계속"""
    if not KEY:
        print(f"{folder}: DATA_GO_KR_KEY 가 없어 건너뜀")
        return
    if fresh(folder, days):
        print(f"{folder}: {days}일 안에 받은 자료가 있어 건너뜀")
        return
    try:
        fn()
    except Exception as e:  # noqa: BLE001
        fail(folder, e)
