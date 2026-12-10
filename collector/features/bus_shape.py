"""버스 노선 도로 모양 — 정류장 사이를 곧은 선 대신 실제 도로를 따라 그리기 (12-10 대표님)

나라 버스 자료(TAGO)에는 정류장 위치만 있고 버스가 다니는 길 모양이 없어,
노선 지도가 건물 사이를 가로지르는 곧은 선으로 그려졌다.
정류장 순서대로 카카오모빌리티 「다중 경유지 길찾기」에 넣어 도로 모양을 받아 둔다.

먼저 송도(단지 둘레 정류장을 지나는 노선)부터. 노선 모양은 잘 안 바뀌므로 2주에 한 번.

    DATA_GO_KR_KEY   공공데이터포털 (TAGO)
    KAKAO_REST_KEY   카카오 REST 키 (카카오모빌리티 길찾기)
    SHAPE_AREAS      모을 동네 (쉼표, 기본 songdo)

저장 파일
    web/data/bus/shape/<도시코드>_<노선id>.json   {"p": [[위도, 경도], …], "u": 만든 날}
    web/data/bus/shape/meta.json                    {"updated", "routes": n, "fail": n}
"""
import json
import math
import os
import time
import urllib.parse
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
KKEY = os.environ.get("KAKAO_REST_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BUS = os.path.join(ROOT, "web", "data", "bus")
OUT = os.path.join(BUS, "shape")
KST = timezone(timedelta(hours=9))
TAGO = "https://apis.data.go.kr/1613000/"
KM = "https://apis-navi.kakaomobility.com/v1/waypoints/directions"
EVERY_DAYS = 14
calls = {"tago": 0, "km": 0}
T0 = time.time()
BUDGET = 1500  # 기능마다 30분 한도 — 25분 안에 끊고 다음 실행 때 이어서


def tago(path, q):
    calls["tago"] += 1
    q = dict(q, serviceKey=KEY, _type="json", numOfRows=q.get("numOfRows", "300"), pageNo="1")
    url = TAGO + path + "?" + urllib.parse.urlencode(q, safe="%")
    for t in range(3):
        try:
            with urllib.request.urlopen(url, timeout=20) as r:
                j = json.load(r)
            it = (((j.get("response") or {}).get("body") or {}).get("items") or {})
            it = it.get("item") if isinstance(it, dict) else []
            return it if isinstance(it, list) else ([it] if it else [])
        except Exception:
            time.sleep(1 + t)
    return None


def km_route(pts):
    """pts: [(lat,lng), …] 2~32개 → 도로 모양 [(lat,lng), …] 또는 None"""
    calls["km"] += 1
    body = {
        "origin": {"x": pts[0][1], "y": pts[0][0]},
        "destination": {"x": pts[-1][1], "y": pts[-1][0]},
        "waypoints": [{"x": p[1], "y": p[0]} for p in pts[1:-1]],
        "priority": "RECOMMEND",
    }
    req = urllib.request.Request(KM, data=json.dumps(body).encode(), method="POST",
                                 headers={"Authorization": "KakaoAK " + KKEY, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            j = json.load(r)
    except urllib.error.HTTPError as e:
        print("  !! 카카오 길찾기", e.code, e.read(200).decode("utf-8", "replace"))
        return None
    except Exception as e:
        print("  !! 카카오 길찾기", repr(e)[:120])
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


def thin(pts, gap=6):
    out = []
    for p in pts:
        if not out or meters(out[-1], p) >= gap:
            out.append((round(p[0], 5), round(p[1], 5)))
    if pts and out[-1] != (round(pts[-1][0], 5), round(pts[-1][1], 5)):
        out.append((round(pts[-1][0], 5), round(pts[-1][1], 5)))
    return out


def shape_of(stops):
    """정류장 32개씩 끊어 (끝 정류장 겹치게) 길찾기 — 실패한 토막은 곧은 선으로"""
    line, i, ok = [], 0, 0
    while i < len(stops) - 1:
        seg = stops[i:i + 32]
        r = km_route(seg)
        if r:
            ok += 1
            line += r
        else:
            line += seg
        i += len(seg) - 1
        time.sleep(0.1)
    return thin(line), ok


def main():
    if not KEY or not KKEY:
        print("DATA_GO_KR_KEY·KAKAO_REST_KEY 가 없어 노선 모양을 만들지 않습니다")
        return 0
    os.makedirs(OUT, exist_ok=True)
    meta_p = os.path.join(OUT, "meta.json")
    try:
        meta = json.load(open(meta_p, encoding="utf-8"))
    except Exception:
        meta = {}
    now = datetime.now(KST)
    try:
        last = datetime.strptime(meta.get("updated", ""), "%Y-%m-%d %H:%M").replace(tzinfo=KST)
        if now - last < timedelta(days=EVERY_DAYS) and not os.environ.get("SHAPE_FORCE"):
            print(f"노선 모양은 {meta['updated']}에 만들어 두어 이번엔 건너뜀")
            return 0
    except Exception:
        pass

    areas = [a for a in os.environ.get("SHAPE_AREAS", "songdo").replace(" ", "").split(",") if a]
    routes = {}  # (city, routeId) -> 번호
    for area in areas:
        try:
            near = json.load(open(os.path.join(BUS, f"near_{area}.json"), encoding="utf-8")).get("near") or {}
        except Exception:
            print(f"[{area}] 정류장 파일 없음")
            continue
        stops = {}
        for lst in near.values():
            for s in lst:
                stops[(s["c"], s["i"])] = s
        rp = os.path.join(OUT, f"routes_{area}.json")
        try:
            rc = json.load(open(rp, encoding="utf-8"))
            if time.time() - rc.get("t", 0) < EVERY_DAYS * 86400 and rc.get("r"):
                for c, rid, no in rc["r"]:
                    routes[(c, rid)] = no
                print(f"[{area}] 지난번에 모은 노선 {len(rc['r'])}개 그대로 씀")
                continue
        except Exception:
            pass
        print(f"[{area}] 정류장 {len(stops)}곳에서 지나는 노선 모으는 중 (8곳씩 함께)")
        from concurrent.futures import ThreadPoolExecutor

        def one(k):
            return k[0], tago("BusSttnInfoInqireService/getSttnThrghRouteList", {"cityCode": str(k[0]), "nodeid": k[1]})
        mine = {}
        with ThreadPoolExecutor(8) as ex:
            for c, items in ex.map(one, list(stops)):
                for it in items or []:
                    rid = str(it.get("routeid") or "")
                    if rid:
                        mine[(c, rid)] = str(it.get("routeno") or "")
        routes.update(mine)
        json.dump({"t": time.time(), "r": [[c, rid, no] for (c, rid), no in mine.items()]},
                  open(rp, "w", encoding="utf-8"), ensure_ascii=False)
    print(f"노선 {len(routes)}개 모양 만들기")

    done = fail = 0
    left = 0
    for (c, rid), no in sorted(routes.items()):
        fp = os.path.join(OUT, f"{c}_{rid}.json")
        if os.path.exists(fp) and time.time() - os.path.getmtime(fp) < EVERY_DAYS * 86400:
            continue  # 이미 만든 노선 (지난 실행에서 끊긴 곳부터 이어서)
        if time.time() - T0 > BUDGET:
            left += 1
            continue
        items = tago("BusRouteInfoInqireService/getRouteAcctoThrghSttnList", {"cityCode": str(c), "routeId": rid})
        pts = []
        for it in sorted(items or [], key=lambda x: int(x.get("nodeord") or 0)):
            try:
                pts.append((float(it["gpslati"]), float(it["gpslong"])))
            except Exception:
                pass
        if len(pts) < 2:
            fail += 1
            continue
        line, ok = shape_of(pts)
        if not ok:
            fail += 1
            if done == 0 and fail >= 3:
                print("  !! 카카오 길찾기가 계속 안 됨 — 멈춤 (카카오 개발자 앱에서 카카오모빌리티 사용 설정 확인)")
                break
            continue
        json.dump({"n": no, "p": [[a, b] for a, b in line], "u": now.strftime("%Y-%m-%d")},
                  open(fp, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
        done += 1
        if done % 20 == 0:
            print(f"  {done}개 · 카카오 {calls['km']}번")
    meta = {"updated": now.strftime("%Y-%m-%d %H:%M"), "routes": done, "fail": fail, "areas": areas}
    if left:
        print(f"  시간이 다 돼 {left}개는 다음 실행에 이어서")
    elif done or fail:
        json.dump(meta, open(meta_p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"노선 모양 {done}개 만듦 (못 만듦 {fail}) · 부른 횟수 {calls}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
