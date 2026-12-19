"""버스 노선 도로 모양 — 정류장 사이를 곧은 선 대신 실제 도로를 따라 그리기 (12-10 대표님)

나라 버스 자료(TAGO)에는 정류장 위치만 있고 버스가 다니는 길 모양이 없어,
노선 지도가 건물 사이를 가로지르는 곧은 선으로 그려졌다.
정류장 순서대로 카카오모빌리티 「다중 경유지 길찾기」에 넣어 도로 모양을 받아 둔다.
서울은 서울시 버스정보시스템이 노선 길 모양(getRoutePath)을 그대로 주므로 그걸 쓴다.

12-11 대표님: 「인천·서울부터 전국으로 빨리」 → 전용 일(.github/workflows/bus-shape.yml)이
store 가지에 전국을 이어서 만든다. 인천 → 서울 → 경기 → 나머지 순서.
하루 한도(TAGO·카카오)에 걸리면 멈추고 다음 실행 때 이어서. 노선 모양은 30일마다 새로.

    DATA_GO_KR_KEY   공공데이터포털 (TAGO)
    KAKAO_REST_KEY   카카오 REST 키 (카카오모빌리티 길찾기)
    SHAPE_ALL        1 이면 전국 (전용 일). 없으면(앱 제작 때 기능 돌리기) 건너뜀
    SHAPE_OUT        저장 폴더 (기본 web/data/bus/shape)
    SHAPE_HOURS      쓸 시간(시간). 없으면 SHAPE_BUDGET(초, 기본 1500)
    SHAPE_CITIES     도시 코드만 (쉼표, 시험용)

저장 파일
    <폴더>/<도시코드>_<노선id>.json   {"n": 번호, "p": [[위도, 경도], …], "u": 만든 날}
    <폴더>/routes_<도시코드>.json       그 도시 노선 목록 (14일 묶어 둠)
    <폴더>/meta.json                    진행 현황
"""
import json
import math
import os
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
KKEY = os.environ.get("KAKAO_REST_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.environ.get("SHAPE_OUT") or os.path.join(ROOT, "web", "data", "bus", "shape")
KST = timezone(timedelta(hours=9))
TAGO = "https://apis.data.go.kr/1613000/"
KM = "https://apis-navi.kakaomobility.com/v1/waypoints/directions"
DARI = "https://dongne-dari.dfmail.workers.dev/sb/"  # 서울 버스 (앱이 쓰는 다리, 열쇠는 다리가 붙임)
SEOUL = 1100
FRESH_DAYS = 30
T0 = time.time()
BUDGET = float(os.environ["SHAPE_HOURS"]) * 3600 if os.environ.get("SHAPE_HOURS") else float(os.environ.get("SHAPE_BUDGET") or 1500)
calls = {"tago": 0, "km": 0, "seoul": 0}
stop = {"km": False, "tago": False}
lock = threading.Lock()
fails = {"km": 0, "tago": 0}


def left():
    return BUDGET - (time.time() - T0)


def tago(path, q, rows=1000, page=1):
    with lock:
        calls["tago"] += 1
    q = dict(q, serviceKey=KEY, _type="json", numOfRows=str(rows), pageNo=str(page))
    url = TAGO + path + "?" + urllib.parse.urlencode(q, safe="%")
    for t in range(3):
        try:
            with urllib.request.urlopen(url, timeout=25) as r:
                raw = r.read()
            j = json.loads(raw)
            body = (j.get("response") or {}).get("body") or {}
            it = body.get("items") or {}
            it = it.get("item") if isinstance(it, dict) else []
            out = it if isinstance(it, list) else ([it] if it else [])
            with lock:
                fails["tago"] = 0
            return out, int(body.get("totalCount") or 0)
        except Exception as e:
            err = repr(e)[:120]
            time.sleep(1 + t)
    with lock:
        fails["tago"] += 1
        if fails["tago"] >= 25:
            if not stop["tago"]:
                print("  !! 나라 버스 자료가 계속 안 됨 (하루 한도일 수 있음) — 이번엔 여기까지:", err)
            stop["tago"] = True
    return None, 0


def tago_all(path, q):
    out, page = [], 1
    while True:
        it, total = tago(path, q, 1000, page)
        if it is None:
            return None if page == 1 else out
        out += it
        if len(out) >= total or not it:
            return out
        page += 1


def km_route(pts):
    """pts: [(lat,lng), …] 2~32개 → 도로 모양 [(lat,lng), …] 또는 None"""
    with lock:
        calls["km"] += 1
    body = {
        "origin": {"x": pts[0][1], "y": pts[0][0]},
        "destination": {"x": pts[-1][1], "y": pts[-1][0]},
        "waypoints": [{"x": p[1], "y": p[0]} for p in pts[1:-1]],
        "priority": "RECOMMEND",
    }
    req = urllib.request.Request(KM, data=json.dumps(body).encode(), method="POST",
                                 headers={"Authorization": "KakaoAK " + KKEY, "Content-Type": "application/json"})
    for t in range(2):
        try:
            with urllib.request.urlopen(req, timeout=25) as r:
                j = json.load(r)
            break
        except urllib.error.HTTPError as e:
            msg = e.read(200).decode("utf-8", "replace")
            if e.code in (401, 403, 429) or "limit" in msg.lower() or "quota" in msg.lower():
                with lock:
                    if not stop["km"]:
                        print("  !! 카카오 길찾기 멈춤 (한도·권한):", e.code, msg)
                    stop["km"] = True
                return None
            time.sleep(1 + t)
            j = None
        except Exception:
            time.sleep(1 + t)
            j = None
    if not j:
        return None
    rt = (j.get("routes") or [{}])[0]
    if rt.get("result_code") not in (0, None):
        return None
    out = []
    for sec in rt.get("sections") or []:
        for rd in sec.get("roads") or []:
            v = rd.get("vertexes") or []
            out += [(v[i + 1], v[i]) for i in range(0, len(v) - 1, 2)]
    return out or None


def meters(a, b):
    k = math.cos(math.radians(a[0]))
    return math.hypot((a[0] - b[0]) * 111000, (a[1] - b[1]) * 111000 * k)


def simplify(pts, tol=3.0):
    """곧은 길의 점은 빼고 굽은 곳만 남김 (더글러스-포이커, 허용 3m) — 전국 파일 크기를 줄임"""
    pts = [p for i, p in enumerate(pts) if i == 0 or meters(pts[i - 1], p) > 0.5]
    if len(pts) < 3:
        return [(round(a, 5), round(b, 5)) for a, b in pts]
    k = math.cos(math.radians(pts[0][0]))
    xy = [((p[1]) * 111000 * k, p[0] * 111000) for p in pts]
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    st = [(0, len(pts) - 1)]
    while st:
        a, b = st.pop()
        ax, ay = xy[a]
        bx, by = xy[b]
        dx, dy = bx - ax, by - ay
        l2 = dx * dx + dy * dy
        far, fi = -1.0, -1
        for i in range(a + 1, b):
            px, py = xy[i]
            if l2 <= 0:
                d = math.hypot(px - ax, py - ay)
            else:
                t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / l2))
                d = math.hypot(px - ax - dx * t, py - ay - dy * t)
            if d > far:
                far, fi = d, i
        if far > tol:
            keep[fi] = True
            st += [(a, fi), (fi, b)]
    return [(round(p[0], 5), round(p[1], 5)) for i, p in enumerate(pts) if keep[i]]


def shape_of(stops):
    """정류장 32개씩 끊어 (끝 정류장 겹치게) 길찾기 — 실패한 토막은 곧은 선으로"""
    line, i, ok = [], 0, 0
    while i < len(stops) - 1:
        if stop["km"]:
            return None, 0
        seg = stops[i:i + 32]
        r = km_route(seg)
        if r:
            ok += 1
            line += r
        else:
            line += seg
        i += len(seg) - 1
    return simplify(line), ok


def fresh(fp):
    return os.path.exists(fp) and time.time() - os.path.getmtime(fp) < FRESH_DAYS * 86400


def save(fp, no, line, now):
    json.dump({"n": no, "p": [[a, b] for a, b in line], "u": now.strftime("%Y-%m-%d")},
              open(fp, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))


# ---------------- 서울 ----------------
def sb(path, q):
    with lock:
        calls["seoul"] += 1
    url = DARI + path + "?" + urllib.parse.urlencode(dict(q, resultType="json", _c="43200"))
    req = urllib.request.Request(url, headers={"X-App": "dongne", "User-Agent": "df-uridongne-collector"})
    for t in range(3):
        try:
            with urllib.request.urlopen(req, timeout=25) as r:
                j = json.load(r)
            head = j.get("msgHeader") or {}
            if str(head.get("headerCd")) not in ("0", "4"):
                if calls["seoul"] <= 3:
                    print("  !! 서울 버스 응답:", path, json.dumps(head, ensure_ascii=False)[:200])
                return None
            it = (j.get("msgBody") or {}).get("itemList")
            return it if isinstance(it, list) else ([it] if it else [])
        except urllib.error.HTTPError as e:
            if calls["seoul"] <= 3:
                print("  !! 서울 버스 다리:", path, e.code, e.read(200).decode("utf-8", "replace"))
            time.sleep(1 + t)
        except Exception as e:
            if calls["seoul"] <= 3:
                print("  !! 서울 버스 다리:", path, repr(e)[:150])
            time.sleep(1 + t)
    return None


def seoul_routes():
    rp = os.path.join(OUT, f"routes_{SEOUL}.json")
    try:
        rc = json.load(open(rp, encoding="utf-8"))
        if time.time() - rc.get("t", 0) < 14 * 86400 and rc.get("r"):
            return rc["r"]
    except Exception:
        pass
    got = {}
    for d in "0123456789":
        for x in sb("busRouteInfo/getBusRouteList", {"strSrch": d}) or []:
            rid = str(x.get("busRouteId") or "")
            if rid:
                got[rid] = str(x.get("busRouteNm") or "")
    r = [[SEOUL, rid, no] for rid, no in got.items()]
    if r:
        json.dump({"t": time.time(), "r": r}, open(rp, "w", encoding="utf-8"), ensure_ascii=False)
    return r


def seoul_one(rid, no, now):
    fp = os.path.join(OUT, f"{SEOUL}_{rid}.json")
    if fresh(fp):
        return "skip"
    it = sb("busRouteInfo/getRoutePath", {"busRouteId": rid})
    pts = []
    for x in it or []:
        try:
            pts.append((float(x["gpsY"]), float(x["gpsX"])))
        except Exception:
            pass
    if len(pts) < 2:
        return "fail"
    save(fp, no, simplify(pts), now)
    return "done"


# ---------------- TAGO (서울 밖 전국) ----------------
def city_routes(c):
    rp = os.path.join(OUT, f"routes_{c}.json")
    try:
        rc = json.load(open(rp, encoding="utf-8"))
        if time.time() - rc.get("t", 0) < 14 * 86400 and rc.get("r") is not None:
            return rc["r"]
    except Exception:
        pass
    items = tago_all("BusRouteInfoInqireService/getRouteNoList", {"cityCode": str(c)})
    if items is None:
        return None
    r = []
    for x in items:
        rid = str(x.get("routeid") or "")
        if rid:
            r.append([c, rid, str(x.get("routeno") or "")])
    json.dump({"t": time.time(), "r": r}, open(rp, "w", encoding="utf-8"), ensure_ascii=False)
    return r


def tago_one(c, rid, no, now):
    fp = os.path.join(OUT, f"{c}_{rid}.json")
    if fresh(fp):
        return "skip"
    if stop["km"] or stop["tago"] or left() < 0:
        return "later"
    items, _ = tago("BusRouteInfoInqireService/getRouteAcctoThrghSttnList", {"cityCode": str(c), "routeId": rid}, 1000)
    if items is None:
        return "later"
    pts = []
    for x in sorted(items, key=lambda x: int(x.get("nodeord") or 0)):
        try:
            pts.append((float(x["gpslati"]), float(x["gpslong"])))
        except Exception:
            pass
    if len(pts) < 2:
        return "fail"
    line, ok = shape_of(pts)
    if line is None:
        return "later"
    if not ok:
        return "fail"
    save(fp, no, line, now)
    return "done"


def city_order(codes):
    def rank(c):
        if c == 23:
            return (0, c)  # 인천
        if c == SEOUL:
            return (1, c)
        if 31000 <= c < 32000:
            return (2, c)  # 경기
        if c in (21, 22, 24, 25, 26, 12):  # 부산·대구·광주·대전·울산·세종
            return (3, c)
        return (4, c)
    return sorted(codes, key=rank)


def main():
    if not os.environ.get("SHAPE_ALL"):
        print("노선 모양은 전용 일(버스 노선 모양)이 store 가지에 만듦 — 여기선 건너뜀")
        return 0
    if not KEY or not KKEY:
        print("DATA_GO_KR_KEY·KAKAO_REST_KEY 가 없어 노선 모양을 만들지 않습니다")
        return 0
    os.makedirs(OUT, exist_ok=True)
    now = datetime.now(KST)
    only = [int(x) for x in os.environ.get("SHAPE_CITIES", "").replace(" ", "").split(",") if x]
    if only:
        codes = only
    else:
        cl = os.path.join(OUT, "cities.json")
        try:
            codes = json.load(open(cl, encoding="utf-8"))
        except Exception:
            items, _ = tago("BusRouteInfoInqireService/getCtyCodeList", {}, 1000)
            codes = sorted({int(x["citycode"]) for x in items or [] if x.get("citycode")})
            if codes:
                json.dump(codes, open(cl, "w", encoding="utf-8"))
        codes = list(codes) + [SEOUL]
    if not only:
        # 12-19 안정화: 다 만든 도시부터 다시 도느라 카카오 하루 한도를 앞에서 쓰고 끝나는 일이 있어서,
        # 노선 모양이 하나도 없는 도시를 맨 앞으로 (대표님 「양산 아직 네이버 지도」)
        have = {n.split("_", 1)[0] for n in os.listdir(OUT) if "_" in n and n[0].isdigit()}
        codes = sorted(city_order(codes), key=lambda c: str(c) in have)
    print(f"도시 {len(codes)}곳 · 쓸 시간 {int(BUDGET)}초")

    stat = {}
    for c in codes:
        if left() < 0:
            break
        if c == SEOUL:
            r = seoul_routes()
            if not r:
                print(f"[서울] 노선 목록을 못 받음")
                stat[c] = {"routes": 0}
                continue
            cnt = {"done": 0, "skip": 0, "fail": 0, "later": 0}
            with ThreadPoolExecutor(6) as ex:
                for res in ex.map(lambda x: seoul_one(x[1], x[2], now) if left() > 0 else "later", r):
                    cnt[res] += 1
        else:
            if stop["tago"]:
                break
            r = city_routes(c)
            if r is None:
                print(f"[{c}] 노선 목록을 못 받음")
                continue
            cnt = {"done": 0, "skip": 0, "fail": 0, "later": 0}
            with ThreadPoolExecutor(6) as ex:
                for res in ex.map(lambda x: tago_one(x[0], x[1], x[2], now), r):
                    cnt[res] += 1
        stat[c] = dict(cnt, routes=len(r))
        print(f"[{c}] 노선 {len(r)} · 새로 {cnt['done']} · 있음 {cnt['skip']} · 못 만듦 {cnt['fail']} · 다음에 {cnt['later']} · 부른 횟수 {calls}")
        if stop["km"] and c != SEOUL:
            # 카카오 한도면 서울(카카오 안 씀)만 마저 하고 멈춤
            if SEOUL in codes and SEOUL not in stat:
                codes_left = [SEOUL]
                for cc in codes_left:
                    rr = seoul_routes() or []
                    cnt = {"done": 0, "skip": 0, "fail": 0, "later": 0}
                    with ThreadPoolExecutor(6) as ex:
                        for res in ex.map(lambda x: seoul_one(x[1], x[2], now), rr):
                            cnt[res] += 1
                    stat[SEOUL] = dict(cnt, routes=len(rr))
                    print(f"[서울] {stat[SEOUL]}")
            break

    have = len([f for f in os.listdir(OUT) if f[0].isdigit() and "_" in f])
    meta_p = os.path.join(OUT, "meta.json")
    json.dump({"updated": now.strftime("%Y-%m-%d %H:%M"), "files": have, "last": {str(k): v for k, v in stat.items()}, "calls": calls},
              open(meta_p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"노선 모양 파일 모두 {have}개 · 부른 횟수 {calls}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
