"""비 오기 전 알림 (본부, 12-10 대표님) — 깃허브 「알림 보내기」가 매시 한 번(아침 7시~밤 9시) 부른다.
전국 동네(시군구 249곳) 대표 위치의 초단기예보를 보고,
지금은 비가 안 오는데 1~4시간 뒤 비·눈이 예보되면 그 동네 주제(dn_rain_<동네id>)로 하루 한 번 보낸다.
    FIREBASE_SA     파이어베이스 서비스 계정 JSON (깃허브 비밀)
    DATA_GO_KR_KEY  공공데이터포털 열쇠 (기상청 단기예보)
    STATE           보낸 기록 폴더 (액션 캐시, push_send.py 와 같이 씀)
"""
import json
import math
import os
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import regions_nat  # noqa: E402
from push_send import SA, call, safe, token  # noqa: E402

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
KST = timezone(timedelta(hours=9))
STATE_DIR = os.path.dirname(os.environ.get("STATE", "/tmp/push_state/last.txt"))
URL = "https://apis.data.go.kr/1360000/VilageFcstInfoService_2.0/getUltraSrtFcst"


def grid(lat, lng):
    """위경도 → 기상청 격자 (앱 weather/api.dart 의 kmaGrid 와 같음)"""
    RE, GRID, S1, S2, OLON, OLAT, XO, YO = 6371.00877, 5.0, 30.0, 60.0, 126.0, 38.0, 43, 136
    d = math.pi / 180.0
    re = RE / GRID
    s1, s2, olon, olat = S1 * d, S2 * d, OLON * d, OLAT * d
    sn = math.log(math.cos(s1) / math.cos(s2)) / math.log(math.tan(math.pi * 0.25 + s2 * 0.5) / math.tan(math.pi * 0.25 + s1 * 0.5))
    sf = math.pow(math.tan(math.pi * 0.25 + s1 * 0.5), sn) * math.cos(s1) / sn
    ro = re * sf / math.pow(math.tan(math.pi * 0.25 + olat * 0.5), sn)
    ra = re * sf / math.pow(math.tan(math.pi * 0.25 + lat * d * 0.5), sn)
    th = lng * d - olon
    if th > math.pi:
        th -= 2.0 * math.pi
    if th < -math.pi:
        th += 2.0 * math.pi
    th *= sn
    return int(ra * math.sin(th) + XO + 0.5), int(ro - ra * math.cos(th) + YO + 0.5)


def forecast(nx, ny, now):
    # 초단기예보는 매시 30분 기준, 45분쯤 올라옴
    b = now - timedelta(minutes=45)
    q = {"pageNo": 1, "numOfRows": 60, "dataType": "JSON",
         "base_date": b.strftime("%Y%m%d"), "base_time": b.strftime("%H") + "30", "nx": nx, "ny": ny}
    url = URL + "?serviceKey=" + (KEY if "%" in KEY else urllib.parse.quote(KEY, safe="")) + "&" + urllib.parse.urlencode(q)
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            j = json.loads(r.read().decode("utf-8"))
        items = j["response"]["body"]["items"]["item"]
    except Exception:  # noqa: BLE001
        return None
    pty = {}
    for it in items:
        if it.get("category") == "PTY":
            pty[it["fcstDate"] + it["fcstTime"]] = int(it.get("fcstValue") or 0)
    return dict(sorted(pty.items()))


def judge(pty, now):
    """(시각, 비/눈) — 지금은 맑은데 1시간 이상 뒤 처음 비·눈이 오는 때. 없으면 None"""
    if not pty:
        return None
    keys = list(pty)
    if pty[keys[0]] != 0:  # 이미 오고 있음
        return None
    for k in keys[1:]:
        v = pty[k]
        if v == 0:
            continue
        t = datetime.strptime(k, "%Y%m%d%H%M").replace(tzinfo=KST)
        if t - now < timedelta(minutes=60) or t - now > timedelta(hours=4, minutes=30):
            return None
        snow = v in (3, 7)
        return t, ("눈" if snow else "비")
    return None


def hour_text(t):
    h = t.hour
    if h < 12:
        return f"오전 {h}시"
    if h == 12:
        return "낮 12시"
    if h < 18:
        return f"오후 {h - 12}시"
    return f"저녁 {h - 12}시" if h < 21 else f"밤 {h - 12}시"


def main():
    now = datetime.now(KST)
    if not SA or not KEY:
        print("비 알림: 열쇠가 없어 건너뜀")
        return
    if not (7 <= now.hour <= 21) or os.environ.get("FORCE") != "1" and now.minute >= 15:
        print("비 알림: 지금은 확인 시각 아님", now.strftime("%H:%M"))
        return
    os.makedirs(STATE_DIR, exist_ok=True)
    path = os.path.join(STATE_DIR, f"rain_{now:%Y%m%d}.json")
    sent = set(json.load(open(path))) if os.path.exists(path) else set()
    areas = [a for s in regions_nat.load().get("sido", []) for a in s.get("areas", []) if a.get("lat") and a.get("id") not in sent]
    print(f"비 알림: {len(areas)}곳 확인 (오늘 이미 보낸 곳 {len(sent)})")

    # 같은 격자는 한 번만
    cells = {}
    for a in areas:
        cells.setdefault(grid(a["lat"], a["lng"]), []).append(a)
    with ThreadPoolExecutor(8) as ex:
        res = dict(zip(cells, ex.map(lambda g: forecast(g[0], g[1], now), cells)))

    sa = json.loads(SA)
    tok = token(sa)
    project = sa["project_id"]
    n = 0
    for g, al in cells.items():
        j = judge(res.get(g), now)
        if not j:
            continue
        t, kind = j
        for a in al:
            name = a.get("name") or a.get("gu") or "우리 동네"
            body = f"{name}에 {hour_text(t)}쯤부터 {kind} 소식이 있어요. 나가실 때 우산 챙기세요." if kind == "비" else \
                f"{name}에 {hour_text(t)}쯤부터 눈 소식이 있어요. 길 미끄럼 조심하세요."
            msg = {"message": {"topic": safe(f"dn_rain_{a['id']}"), "notification": {"title": f"{kind} 오기 전 알림", "body": body},
                               "data": {"open": "weather"}, "android": {"notification": {"channel_id": "board"}}}}
            try:
                call(f"https://fcm.googleapis.com/v1/projects/{project}/messages:send", tok, msg)
                sent.add(a["id"])
                n += 1
            except Exception as e:  # noqa: BLE001
                print("  보내기 실패", a["id"], repr(e)[:120])
    json.dump(sorted(sent), open(path, "w"))
    print(f"비 알림: {n}곳 보냄")


if __name__ == "__main__":
    main()
