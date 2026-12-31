"""부산·광주 지하철 역별 시간표 (대표님 11-30 「서울뿐 아니라 어디든 전부 연결」)

서울·수도권은 실시간 도착(다리 /sw/)으로 채우고, 실시간이 없는 지방 도시는 공공 시간표를 주 1회 받아 둔다.
  · 부산: 부산교통공사 열차시각표 (B551542/trainTime/getTrainTime) — 역 번호(scode)마다 평일·토·휴일
  · 광주: 광주교통공사 열차 시간표 (B551232/grtcTimetable/timetable) — 전체 표를 쪽 단위로
앱에 바로 쓰는 모양으로 저장 (앱 Station.tt 와 같은 모양):
  web/data/subway/bs/<역번호>.json, gj/<역번호>.json = {"n":역, "l":"1호선", "tt":{"01U":[["0800","다대포해수욕장"], ...]}}
  web/data/subway/bs/idx.json, gj/idx.json = {"서면|1": "119", ...}   (역 이름 괄호 뺀 것 | 호선 숫자)
열쇠: DATA_GO_KR_KEY (두 서비스 모두 활용 승인됨 11-30)
"""
import json
import os
import re
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "web", "data", "subway")
UA = {"User-Agent": "Mozilla/5.0 (udongkok collector)"}


def q(params):
    key = KEY if "%" in KEY else urllib.parse.quote(KEY, safe="")
    return "serviceKey=" + key + "&" + urllib.parse.urlencode(params)


def get(url):
    for _ in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=40) as r:
                return r.read().decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            err = e
    print("  !! 못 받음", url.split("?")[0], repr(err)[:120])
    return ""


def base(n):
    n = re.sub(r"\(.*?\)", "", n or "").strip()
    return n[:-1] if n.endswith("역") and len(n) > 2 else n


# 12-31 전국 점검: 양산선 개통(12-31)으로 부산2호선 「양산」역이 「양산중앙」으로 이름이 바뀜 — 지도(카카오)는 새 이름,
#   공공 시간표는 옛 이름이라 「다음 열차 없음」 → 두 이름 모두 같은 시간표로 이어 둠 (시간표가 새 이름으로 와도 옛 이름으로 이어짐)
RENAMED = {"bs": {"양산|2": "양산중앙|2"}}


def write(city, stations, idx):
    for a, b in RENAMED.get(city, {}).items():
        if a in idx and b not in idx:
            idx[b] = idx[a]
        elif b in idx and a not in idx:
            idx[a] = idx[b]
    d = os.path.join(OUT, city)
    for st in stations.values():  # 이 역에서 끝나는 열차는 탈 수 없으니 뺌 (노포역에 「노포행」이 나오던 것, 12-29)
        st["tt"] = {k: [x for x in v if x[1] != st["n"]] for k, v in st["tt"].items()}
        st["tt"] = {k: v for k, v in st["tt"].items() if v}
    # 쪽이 빠지거나 덜 와서 열차가 줄어든 자료는 저장하지 않음 (12-28 광주: 역마다 120대 → 67~91대로 들쭉날쭉)
    was = now = 0
    for code, st in stations.items():
        try:
            was += sum(len(v) for v in json.load(open(os.path.join(d, f"{code}.json"), encoding="utf-8"))["tt"].values())
        except Exception:  # noqa: BLE001
            continue
        now += sum(len({tuple(x) for x in v}) for v in st["tt"].values())
    if was and now < was * 0.93:
        print(f"  !! {city}: 열차 {was} → {now} 줄어듦 — 예전 시간표를 그대로 둠")
        return
    os.makedirs(d, exist_ok=True)
    n = 0
    for code, st in stations.items():
        if not st["tt"]:
            continue
        for k in st["tt"]:
            st["tt"][k] = sorted({tuple(x) for x in st["tt"][k]})
            st["tt"][k] = [list(x) for x in st["tt"][k]]
        with open(os.path.join(d, f"{code}.json"), "w", encoding="utf-8") as f:
            json.dump(st, f, ensure_ascii=False, separators=(",", ":"))
        n += 1
    with open(os.path.join(d, "idx.json"), "w", encoding="utf-8") as f:
        json.dump(idx, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    print(f"== {city}: 역 {n}곳 저장")


# ---------------- 부산 ----------------
BS = "https://apis.data.go.kr/B551542/trainTime/getTrainTime"
BS_CODES = list(range(95, 135)) + list(range(201, 244)) + list(range(301, 318)) + list(range(401, 415))


# 종착 번호가 역이 아니라 차량기지로 오는 열차 — 손님은 그 앞 끝역까지 탐 (12-29: 3호선 대저행·4호선 안평행이 빈칸이던 것)
BS_DEPOT = {"318": "대저", "415": "안평"}


def busan_items(code, day, ud):
    # 11-30: enum 은 10대까지만 — numOfRows 로 하루치를 한 번에 (updown 은 무시되고 두 방향이 같이 옴)
    t = get(BS + "?" + q(dict(act="json", scode=code, day=day, updown=ud, stime="0400", etime="2359", numOfRows="2500", pageNo="1")))
    try:
        d = json.loads(t)
    except Exception:  # noqa: BLE001
        return []
    body = (d.get("response") or d).get("body") or {}
    items = body.get("items") or {}
    it = items.get("item") if isinstance(items, dict) else items
    if isinstance(it, dict):
        it = [it]
    return it or []


def busan():
    raw, names = {}, {}
    for c in BS_CODES:
        rows = []
        # day 값도 무시되고 평일·토·휴일이 섞여 옴 → 열차마다 붙은 dayType 으로 나눔
        for x in busan_items(str(c), "1", "0"):
            dt_ = str(x.get("dayType", "")).strip()
            rows.append((dt_ if dt_ in ("1", "2", "3") else "1", x))
        if rows:
            raw[c] = rows
            names[str(c)] = rows[0][1].get("sname", "")
    stations, idx = {}, {}
    for c, rows in raw.items():
        x0 = rows[0][1]
        ln = str(x0.get("line", "")).strip()
        st = {"n": base(x0.get("sname", "")), "l": f"{ln}호선", "tt": {}}
        seen = set()
        for day, x in rows:
            t = str(x.get("arrtime", ""))
            if len(t) < 5:
                continue
            hhmm = t[:2] + t[3:5]
            ud = "U" if str(x.get("updown")) == "0" else "D"
            key = (day, ud, x.get("trainno"), hhmm)
            if key in seen:
                continue
            seen.add(key)
            code_ = str(x.get("endcode", ""))
            end = base(names.get(code_, "")) or BS_DEPOT.get(code_, "")
            st["tt"].setdefault(f"0{day}{ud}", []).append([hhmm, end])
        stations[str(c)] = st
        idx[f"{st['n']}|{ln}"] = str(c)
    # 11-30: 한 번에 10대까지만 와서(아침 7시까지) 하루치가 안 채워짐 → 다 채워질 때까지 저장하지 않음 (틀린 시간표보다 없는 게 나음)
    most = max((len(v) for st in stations.values() for v in st["tt"].values()), default=0)
    if most < 60:
        print(f"  부산: 역당 열차가 {most}대뿐 — 하루치가 아니라 저장 안 함")
        return
    write("bs", stations, idx)


# ---------------- 광주 ----------------
GJ = "https://apis.data.go.kr/B551232/grtcTimetable/timetable"


def gwangju():
    rows, page = [], 1
    while page < 200:
        t = get(GJ + "?" + q(dict(pageNo=page, numOfRows=1000)))
        try:
            root = ET.fromstring(t)
        except Exception:  # noqa: BLE001
            print("  광주 원문", t[:200])
            break
        items = root.findall(".//item")
        if not items:
            break
        rows += [{c.tag: (c.text or "").strip() for c in it} for it in items]
        total = root.findtext(".//totalCount")
        if total and len(rows) >= int(total):
            break
        page += 1
    print("  광주 줄 수", len(rows))
    days = {"평일": ["01"], "토요일": ["02"], "휴일": ["03"], "공휴일": ["03"], "일요일": ["03"]}
    has_sat = any(r.get("day") == "토요일" for r in rows)
    if not has_sat:
        days["휴일"] = ["02", "03"]
    stations, idx = {}, {}
    for r in rows:
        code = r.get("subwayCord", "")
        t = re.sub(r"\D", "", r.get("time", ""))
        if not code or len(t) < 3:
            continue
        t = t.zfill(4)
        ln = r.get("subwayLine", "1") or "1"
        st = stations.setdefault(code, {"n": base(r.get("subwayName", "")), "l": f"{ln}호선", "tt": {}})
        ud = "U" if r.get("direction") == "1" else "D"
        for dc in days.get(r.get("day", ""), []):
            st["tt"].setdefault(f"{dc}{ud}", []).append([t, base(r.get("endName", ""))])
        idx[f"{st['n']}|{ln}"] = code
    write("gj", stations, idx)


def main():
    if not KEY:
        print("DATA_GO_KR_KEY 없음 — 건너뜀")
        return
    for f in (busan, gwangju):
        try:
            f()
        except Exception as e:  # noqa: BLE001
            print("!!", f.__name__, "실패", repr(e)[:200])


if __name__ == "__main__":
    main()
