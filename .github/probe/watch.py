"""니즈콕 관제 — 15분마다 꼭 필요한 것만 짧게 물어본다 (본부 방만 고침, 대표님 12-12)
「사람들이 많이 쓰는데 버스 시간 안 뜨면 진짜 열받잖아, 신뢰가 확 무너져 — 관제처럼 안 되면 불이 들어와야지」
(12-12 저녁 다리 서버 하루 한도가 차서 전국이 먹통이었는데, 대표님이 말하기 전까지 아무도 몰랐다)

- 다리 서버·버스 정류장·버스 도착·서울 버스·날씨·충전소·카카오 가게 검색·앱 자료·needzkok.com 을 확인
- 두 번 연속(15분 이상) 안 되면 관리자 휴대폰(dn_admin)에 「안 나옴」, 다시 되면 「다시 나옴」 — 한 번만 실패한 건 알리지 않음
- 결과는 watch 갈래 status.json (관리센터 맨 위 빨간 띠가 읽음)
사용: watch.py 지난상태폴더
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import track  # noqa: E402  (푸시 보내기)

KST = timezone(timedelta(hours=9))
NOW = datetime.now(KST)
DIR = sys.argv[1] if len(sys.argv) > 1 else "watch"
BR = "https://dongne-dari.dfmail.workers.dev"
UA = {"X-App": "dongne", "User-Agent": "Mozilla/5.0 (needzkok watch)"}
LAT, LNG = 37.410352, 126.626616  # 송도 (점검 기준 단지)


def get(url, headers=UA, timeout=25):
    t0 = time.time()
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        body = r.read().decode("utf-8", "replace")
    return body, time.time() - t0


def dg(path, q):
    q = dict(q, _type="json", _c="30")
    body, sec = get(f"{BR}/dg/{path}?{urllib.parse.urlencode(q)}")
    j = json.loads(body)
    h = (j.get("response") or {}).get("header") or {}
    code = str(h.get("resultCode", ""))
    if code not in ("00", "0"):
        raise RuntimeError(f"정부 서버 응답 코드 {code} {h.get('resultMsg', '')}"[:80])
    items = ((j["response"].get("body") or {}).get("items") or {})
    it = items.get("item") if isinstance(items, dict) else None
    return ([it] if isinstance(it, dict) else (it or [])), sec


def c_bridge():
    body, sec = get(f"{BR}/ping")
    if "OK" not in body:
        raise RuntimeError("다리 서버 응답 이상")
    return f"{sec:.1f}초"


_stop = {}


def c_bus_near():
    l, sec = dg("1613000/BusSttnInfoInqireService/getCrdntPrxmtSttnList", {"gpsLati": LAT, "gpsLong": LNG, "numOfRows": 5, "pageNo": 1})
    if not l:
        raise RuntimeError("송도 정류장 0곳")
    _stop.update(l[0])
    return f"정류장 {len(l)}곳 · {sec:.1f}초"


def c_bus_arrive():
    if not _stop:
        raise RuntimeError("정류장을 못 받아 확인 못 함")
    l, sec = dg("1613000/ArvlInfoInqireService/getSttnAcctoArvlPrearngeInfoList",
                {"cityCode": _stop.get("citycode"), "nodeId": _stop.get("nodeid"), "numOfRows": 10, "pageNo": 1})
    h = NOW.hour
    if not l and 7 <= h < 22:
        raise RuntimeError(f"낮인데 {_stop.get('nodenm', '')} 도착 정보 0건")
    return f"도착 {len(l)}건 · {sec:.1f}초"


def c_seoul_bus():
    body, sec = get(f"{BR}/sb/stationinfo/getStationByPos?tmX=126.9784&tmY=37.5666&radius=300&resultType=json&_c=30")
    j = json.loads(body)
    hdr = j.get("msgHeader") or {}
    if str(hdr.get("headerCd")) not in ("0", "4"):  # 4 = 결과 없음
        raise RuntimeError(f"서울 버스 응답 {hdr.get('headerCd')} {hdr.get('headerMsg', '')}"[:80])
    return f"{sec:.1f}초"


def c_weather():
    t = NOW - timedelta(minutes=50)
    l, sec = dg("1360000/VilageFcstInfoService_2.0/getUltraSrtNcst",
                {"base_date": t.strftime("%Y%m%d"), "base_time": t.strftime("%H00"), "nx": 55, "ny": 123, "numOfRows": 10, "pageNo": 1, "dataType": "JSON"})
    if not l:
        raise RuntimeError("날씨 0건")
    return f"{sec:.1f}초"


def c_charger():
    q = {"pageNo": 1, "numOfRows": 3, "dataType": "JSON", "zcode": "28", "zscode": "28185", "_c": "30"}
    body, sec = get(f"{BR}/dg/B552584/EvCharger/getChargerInfo?{urllib.parse.urlencode(q)}")
    j = json.loads(body)
    if str(j.get("resultCode", "")) not in ("00", "0") or not (j.get("items") or {}).get("item"):
        raise RuntimeError(f"충전소 응답 이상 {str(j.get('resultMsg', ''))[:40]}")
    return f"{sec:.1f}초"


def c_kakao():
    q = {"category_group_code": "PM9", "x": LNG, "y": LAT, "radius": 2000, "size": 3}
    body, sec = get(f"{BR}/kk/v2/local/search/category.json?{urllib.parse.urlencode(q)}")
    j = json.loads(body)
    if not j.get("documents"):
        raise RuntimeError("카카오 가게 검색 0건")
    return f"{sec:.1f}초"


def c_data():
    body, sec = get("https://raw.githubusercontent.com/90mkr/df-uridongne/main/web/data/pharmacy/meta.json", headers={"User-Agent": "Mozilla/5.0"})
    json.loads(body)
    return f"{sec:.1f}초"


def c_site():
    body, sec = get("https://needzkok.com/app/", headers={"User-Agent": "Mozilla/5.0"})
    if len(body) < 500:
        raise RuntimeError("needzkok.com 화면이 비어 있음")
    return f"{sec:.1f}초"


CHECKS = [
    ("다리 서버", c_bridge), ("버스 정류장", c_bus_near), ("버스 도착", c_bus_arrive), ("서울 버스", c_seoul_bus),
    ("날씨", c_weather), ("충전소", c_charger), ("가게 검색(카카오)", c_kakao), ("앱 자료", c_data), ("needzkok.com", c_site),
]


def main():
    os.makedirs(DIR, exist_ok=True)
    try:
        prev = json.load(open(f"{DIR}/status.json", encoding="utf-8"))
    except Exception:  # noqa: BLE001
        prev = {"items": {}}
    iso = NOW.isoformat(timespec="minutes")
    items, down_now, up_now = {}, [], []
    for name, fn in CHECKS:
        p = prev.get("items", {}).get(name, {})
        try:
            msg = fn()
            ok = True
        except urllib.error.HTTPError as e:
            ok, msg = False, f"HTTP {e.code}" + (" — 다리 하루 한도·차단 의심" if e.code in (403, 429, 503) else "")
        except Exception as e:  # noqa: BLE001
            ok, msg = False, str(e)[:90]
        fails = 0 if ok else p.get("fails", 0) + 1
        st = "ok" if ok else ("down" if fails >= 2 else "watch")
        since = p.get("since") if (p.get("state") == st or (st == "down" and p.get("state") == "watch")) else iso
        items[name] = {"state": st, "msg": msg, "fails": fails, "since": since or iso, "at": iso}
        if st == "down" and p.get("state") != "down":
            down_now.append((name, msg, items[name]["since"]))
        if st == "ok" and p.get("state") == "down":
            up_now.append((name, p.get("since", "")))
        print(f"{'✔' if ok else '✘'} {name}: {msg}")
    hist = (prev.get("hist") or [])[-200:] + [[iso, [n for n, v in items.items() if v["state"] != "ok"]]]
    json.dump({"at": iso, "items": items, "hist": hist}, open(f"{DIR}/status.json", "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    if down_now:
        top = " · ".join(f"{n}" for n, _, _ in down_now)
        track.push(f"[니즈콕 관제] 지금 안 나옴: {top}", f"{down_now[0][1]} — {down_now[0][2][11:16]}부터. 김부장이 확인합니다")
    if up_now:
        track.push("[니즈콕 관제] 다시 나옴", " · ".join(f"{n}({s[11:16]}부터 안 나왔음)" for n, s in up_now))
    return 0


if __name__ == "__main__":
    sys.exit(main())
