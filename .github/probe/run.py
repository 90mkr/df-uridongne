"""전국 자동 점검 (본부 방만 고침, 대표님 12-03)
대표 동네 20곳을 크롬 미리보기(?probe=1)로 하나씩 열어, 앱이 남기는 「PROBE:{…}」 줄과 화면 사진을 모아
점검표(index.html)를 만든다. 사용: run.py 주소 저장폴더

12-11 대표님 「광주·포항에서 0건이면 불타는데 인천에 앉아서 어떻게 아나」 → 전국 249개 시군구 모두 점검:
  NATION=1  store/regions.json 의 시군구 249곳을 점검 (SHARD=몇 번째 · SHARDS=몇 조각 — 여러 대가 나눠 돎)
            화면 사진은 한 장만. 합치기·알림은 .github/probe/merge.py
"""
import json
import os
import sys
import time
from datetime import datetime, timedelta, timezone


# 다른 파일(merge·recheck)이 html()·NOW 만 빌려 쓸 때는 주소·폴더가 없음
URL, OUT = (sys.argv[1].rstrip("/") + "/", sys.argv[2]) if __name__ == "__main__" else ("", "")
if OUT:
    os.makedirs(f"{OUT}/img", exist_ok=True)
KST = timezone(timedelta(hours=9))
NOW = datetime.now(KST)

# (이름, 크기: big 대도시 · mid 중소도시 · rural 시골, 위도, 경도, 동네 id(준비된 곳만), 아파트 여부)
PLACES = [
    ("인천 송도 (아파트)", "big", 37.410352, 126.626616, "songdo", True),
    ("서울 은평 응암동", "big", 37.5980, 126.9150, "", False),
    ("서울 강남 역삼동", "big", 37.5006, 127.0364, "", False),
    ("경기 성남 분당 정자동", "big", 37.3670, 127.1084, "", False),
    ("경기 화성 동탄", "big", 37.2006, 127.0738, "", False),
    ("경기 파주 운정", "mid", 37.7129, 126.7537, "", False),
    ("부산 해운대", "big", 35.1631, 129.1636, "", False),
    ("대구 수성구", "big", 35.8581, 128.6306, "", False),
    ("광주 상무지구", "big", 35.1530, 126.8514, "", False),
    ("대전 둔산동", "big", 36.3510, 127.3848, "", False),
    ("울산 삼산동", "mid", 35.5384, 129.3385, "", False),
    ("세종 나성동", "mid", 36.4817, 127.2580, "", False),
    ("강원 속초 청초동", "mid", 38.2045, 128.5918, "", False),
    ("강원 춘천", "mid", 37.8813, 127.7298, "", False),
    ("충북 청주", "mid", 36.6424, 127.4890, "", False),
    ("전북 전주", "mid", 35.8242, 127.1480, "", False),
    ("경남 창원", "mid", 35.2280, 128.6811, "", False),
    ("제주 제주시", "mid", 33.4996, 126.5312, "", False),
    ("경북 군위 읍내", "rural", 36.2427, 128.5728, "", False),
    ("전남 해남 시골", "rural", 34.5733, 126.5992, "", False),
]
NATION = os.environ.get("NATION") == "1"
METRO = ("서울", "인천", "부산", "대구", "광주", "대전")  # 지하철이 시 전체에 있는 곳 (군은 뺌)


def nation_places():
    """store/regions.json 249곳 → (이름, 크기, 위도, 경도, '', False) — SHARD/SHARDS 로 나눔"""
    import urllib.request
    with urllib.request.urlopen("https://raw.githubusercontent.com/90mkr/df-uridongne/store/regions.json", timeout=60) as r:
        reg = json.loads(r.read().decode("utf-8"))
    out = []
    for sd in reg["sido"]:
        for a in sd["areas"]:
            if not a.get("lat"):
                continue
            nm = a["name"]
            kind = "rural" if nm.endswith("군") else ("big" if sd["name"] in METRO + ("울산",) else "mid")
            out.append((f'{sd["name"]} {nm}', kind, a["lat"], a["lng"], "", False))
    only = os.environ.get("ONLY", "")  # 재점검: 빨강이 있던 지역만 (이름 목록 json 파일, 12-12)
    if only:
        want = set(json.load(open(only, encoding="utf-8")))
        out = [p for p in out if p[0] in want]
    k, n = int(os.environ.get("SHARD", "0")), int(os.environ.get("SHARDS", "1"))
    return out[k::n]


if NATION:
    PLACES = nation_places()
SUBWAY_CITIES = ("서울", "인천", "경기 성남", "경기 화성", "부산", "대구", "광주", "대전")
# 동네에 거의 늘 있어야 할 장소 (지도 점 0이면 이상)
NEED_PTS = {"pharmacy": "약국", "gas": "주유소", "toilet": "화장실", "charger": "충전소"}


_TAGO = {}


def tago_has(lat, lng):
    """전국 정류장 한 벌(store bus/grid, 0.1도 칸)에 이 자리 2km 안 정류장이 하나라도 있나 — 모르면 True(빨강 판정 유지)
    12-15: 예전엔 둘레 3x3 칸(약 30km)에 파일만 있으면 「있음」으로 봐서, 양구·영월·산청·강진처럼 군청 둘레 2km 에
      나라 버스 정보(TAGO) 정류장이 하나도 없는 곳이 「정부 서버 응답 거부」 빨강 지속으로 떴음. 앱(stopsNear)과 같은 2km 로 본다."""
    if lat is None or lng is None:
        return True
    import math
    import urllib.request
    for dy in (-0.02, 0.02):
        for dx in (-0.025, 0.025):
            k = f"{math.floor((lat + dy) / 0.1) * 0.1:.1f}_{math.floor((lng + dx) / 0.1) * 0.1:.1f}"
            if k not in _TAGO:
                try:
                    with urllib.request.urlopen(f"https://raw.githubusercontent.com/90mkr/df-uridongne/store/bus/grid/{k}.json", timeout=30) as r:
                        _TAGO[k] = [(s["y"], s["x"]) for s in json.loads(r.read().decode("utf-8")).get("stops", []) if s.get("y") and s.get("x")]
                except Exception as e:  # noqa: BLE001
                    _TAGO[k] = None if "404" not in str(e) else []
            if _TAGO[k] is None:
                return True
            for y, x in _TAGO[k]:
                if math.hypot((y - lat) * 111000, (x - lng) * 111000 * math.cos(math.radians(lat))) <= 2000:
                    return True
    return False


def judge(name, kind, r, lat=None, lng=None):
    """칸마다 (색, 글) — green · yellow · red · gray"""
    cells = {}
    if r is None:
        return {"_": ("red", "앱이 점검 결과를 내지 못함")}
    f, x = r.get("f", {}), r.get("x", {})
    hour = NOW.hour
    for fid, v in sorted(f.items()):
        if "err" in v:
            cells[fid] = ("red", f"오류: {v['err'][:60]}")
        elif fid == "pharmacy" and v.get("pts", 0) == 0 and not 9 <= hour < 20:
            cells[fid] = ("yellow", "근처 문 연 약국 0곳 (영업시간 밖이라 정상일 수 있음)")
        elif fid in NEED_PTS and v.get("pts", 0) == 0:
            cells[fid] = ("yellow" if kind == "rural" else "red", f"근처 {NEED_PTS[fid]} 0곳")
        elif v.get("retry") or v.get("ms", 0) > 15000:
            cells[fid] = ("yellow", f"느림 {v['ms'] // 1000}초" + (" · 두 번째에 나옴" if v.get("retry") else ""))
        else:
            cells[fid] = ("green", (v.get("brief") or (f"지도 {v['pts']}곳" if v.get("pts") else "정상"))[:70])
    b = x.get("bus", {})
    if "err" in b:
        cells["버스"] = ("red", f"오류: {b['err'][:60]}")
    elif b.get("stops", 0) == 0 and not tago_has(lat, lng):
        # 12-13: 시 전체가 TAGO 에 없는 곳(강릉 등)은 서버가 거부해도 어차피 정류장이 없음 → 거부보다 먼저 회색 (강릉 「응답 거부」 지속 9번)
        # 12-13: 강릉·동해·삼척·속초처럼 나라 버스 정보(TAGO)에 시 전체가 빠진 곳 — 고칠 수 있는 고장이 아니라 회색.
        # 앱은 「이 지역은 버스 실시간 정보가 아직 없어요」 + 길찾기로 안내함. (정류장 한 벌에 그 둘레 칸이 생기면 저절로 다시 점검 대상)
        cells["버스"] = ("gray", "나라 버스 정보(TAGO)에 점검 위치 2km 안 정류장 자료 없음 — 앱은 길찾기로 안내")
    elif b.get("stops", 0) == 0 and b.get("srv") == "gov":  # 12-12 정부 서버(TAGO) 거부 — 앱은 안내 문구를 띄움
        cells["버스"] = ("red", "정부 버스 서버 응답 거부 (공공데이터 서버)")
    elif b.get("stops", 0) == 0:
        cells["버스"] = ("yellow" if kind == "rural" else "red", "근처 정류장 0 (자료 없는 지역?)")
    else:
        cells["버스"] = ("green", f"정류장 {b['stops']}곳 · {b.get('first', '')}")
    s = x.get("subway", {})
    want = name.startswith(METRO) and not name.endswith("군") if NATION else name.startswith(SUBWAY_CITIES)
    if "err" in s:
        cells["지하철"] = ("red", f"오류: {s['err'][:60]}")
    elif s.get("stations", 0) == 0:
        # 12-12: 점검 위치는 시군구 한가운데라 역에서 멀 수 있음(대전 대덕구·부산 강서구 등) — 고장으로 보지 않고 노랑
        cells["지하철"] = ("yellow" if want else "gray", "점검 위치(시군구 가운데) 근처에 역 없음" if want else "지하철 없는 곳")
    elif 7 <= hour < 22 and s.get("next", 0) == 0:  # 밤 10시 넘으면 막차 무렵이라 0 이 정상일 수 있음 (12-12)
        cells["지하철"] = ("red", f"{s.get('first', '')} · 낮인데 다음 열차 없음{' (실시간)' if s.get('live') else ' (시간표 없음?)' if not s.get('table') else ''}")
    else:
        cells["지하철"] = ("green", f"{s.get('first', '')} · 다음 열차 {s.get('next')}대")
    w = x.get("weather", {})
    cells["날씨"] = ("red", f"오류: {w['err'][:60]}") if "err" in w else (("green", f"{w.get('temp')}° · {w.get('src')}{'' if w.get('dust') else ' · 미세먼지 없음'}") if w.get("ok") else ("red", "날씨 못 받음"))
    t = x.get("trash", {})
    cells["배출"] = ("red", f"오류: {t['err'][:60]}") if "err" in t else (("green", f"구역 {t.get('zones')}개") if t.get("gov") else ("yellow", "이 시군구 배출 자료 없음"))
    # 두 번째에 겨우 나온 것은 초록 대신 노랑 「느림」 (12-12)
    for k, key in (("버스", "bus"), ("지하철", "subway"), ("날씨", "weather"), ("배출", "trash")):
        v = x.get(key, {})
        if v.get("retry") and cells.get(k, ("",))[0] == "green":
            cells[k] = ("yellow", f"느림 {v.get('ms', 0) // 1000}초 · 두 번째에 나옴 · {cells[k][1]}"[:70])
    return cells


def run():
    from playwright.sync_api import sync_playwright
    rows = []
    with sync_playwright() as p:
        b = p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader"])
        for i, (name, kind, lat, lng, ar, apt) in enumerate(PLACES):
            cx = {"id": f"probe_{i}" if apt else f"home_17643{i + (1000 if NATION else 0):05d}", "n": name, "a": "", "ar": ar, "y": lat, "x": lng}
            ctx = b.new_context(viewport={"width": 390, "height": 844}, device_scale_factor=1, locale="ko-KR", timezone_id="Asia/Seoul",
                                geolocation={"latitude": lat, "longitude": lng}, permissions=["geolocation"])
            ctx.add_init_script(
                "localStorage.setItem('flutter.complex', %s);" % json.dumps(json.dumps(json.dumps(cx, ensure_ascii=False)))
                + "localStorage.setItem('flutter.intro.seen', %s);" % json.dumps(json.dumps("1"))
                # 12-20: 12-19 새로 생긴 「처음 질문 세 개(홈 맞추기)」가 점검 화면 사진을 모두 가려 홈이 안 찍혔음 — 건너뜀 (shot.py 와 같게)
                + "localStorage.setItem('flutter.home.fitAsked', %s);" % json.dumps(json.dumps("1"))
            )
            pg = ctx.new_page()
            got, errs = [None], []

            def on_console(m):
                t = m.text
                if t.startswith("PROBE:"):
                    try:
                        got[0] = json.loads(t[6:])
                    except Exception as e:
                        errs.append(f"결과 읽기 실패 {e}")
                elif m.type == "error":
                    errs.append(t[:200])

            pg.on("console", on_console)
            busy = {}  # 「요청이 너무 많다」(429)를 돌려준 곳 — 정부 서버인지 우리 중계인지 가리기 (12-12)

            def on_resp(rs):
                if rs.status == 429:
                    h = rs.url.split("/")[2] if "//" in rs.url else rs.url[:40]
                    busy[h] = busy.get(h, 0) + 1

            pg.on("response", on_resp)
            t0 = time.time()
            try:
                pg.goto(URL + "?probe=1", wait_until="load", timeout=120000)
                # time.sleep 은 콘솔 소식을 못 받아 결과가 와도 끝까지 기다렸다 (지역마다 240초 꽉 채움).
                # wait_for_timeout 은 기다리는 동안 소식을 받는다 → 결과 오면 바로 다음 지역 (12-12)
                while got[0] is None and time.time() - t0 < 240:  # 두 번 묻기(40초×2) 감안 (12-12)
                    pg.wait_for_timeout(1000)
                pg.wait_for_timeout(3000)
                shots = []
                for k in range(1 if NATION else 3):  # 홈 위·가운데·아래 (전국은 맨 위 한 장)
                    fn = f"img/{os.environ.get('IMG', '')}{os.environ.get('SHARD', '0')}_{i:02d}_{k}.jpg" if NATION else f"img/{i:02d}_{k}.jpg"
                    pg.screenshot(path=f"{OUT}/{fn}", type="jpeg", quality=55)
                    shots.append(fn)
                    pg.mouse.move(195, 500)
                    pg.mouse.wheel(0, 700)
                    pg.wait_for_timeout(2500)
            except Exception as e:
                errs.append(f"열기 실패 {e}")
                shots = []
            rows.append({"name": name, "kind": kind, "r": got[0], "cells": judge(name, kind, got[0], lat, lng), "shots": shots, "errs": errs[:8], "busy": busy, "secs": round(time.time() - t0)})
            print(name, "완료" if got[0] else "결과 없음", round(time.time() - t0), "초", flush=True)
            ctx.close()
        b.close()
    return rows


def html(rows):
    cols = []
    for r in rows:
        for k in r["cells"]:
            if k not in cols:
                cols.append(k)
    fname = {}
    for r in rows:
        for fid, v in ((r["r"] or {}).get("f") or {}).items():
            fname[fid] = v.get("name", fid)
    first = ["버스", "지하철", "날씨", "배출"]
    cols = [c for c in first if c in cols] + [c for c in cols if c not in first]
    red = sum(1 for r in rows for c in r["cells"].values() if c[0] == "red")
    yel = sum(1 for r in rows for c in r["cells"].values() if c[0] == "yellow")
    color = {"green": "#2bb36b", "yellow": "#f2b233", "red": "#e5484d", "gray": "#d3d7dd"}
    head = "".join(f'<th><span>{fname.get(c, c)}</span></th>' for c in cols)
    body = []
    for i, r in enumerate(rows):
        tds = "".join(
            f'<td title="{r["cells"][c][1]}"><i style="background:{color[r["cells"][c][0]]}"></i></td>' if c in r["cells"] else "<td></td>" for c in cols
        )
        nr = sum(1 for c in r["cells"].values() if c[0] == "red")
        body.append(f'<tr onclick="show({i})"><th class="pl">{r["name"]}{f" <b>{nr}</b>" if nr else ""}</th>{tds}</tr>')
    data = json.dumps([{"name": r["name"], "cells": {fname.get(k, k): v for k, v in r["cells"].items()}, "shots": r["shots"], "errs": r["errs"], "secs": r["secs"]} for r in rows], ensure_ascii=False)
    return f"""<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>니즈콕 전국 점검표</title>
<link rel="stylesheet" href="https://cdn.jsdelivr.net/gh/orioncactus/pretendard/dist/web/static/pretendard.css">
<style>
body{{margin:0;font-family:Pretendard,sans-serif;color:#1f2328;background:#f6f7f9}}
.top{{padding:20px 18px 12px;background:#fff;border-bottom:1px solid #e6e8ec}}
h1{{margin:0;font-size:20px;letter-spacing:-.5px}} h1 em{{font-style:normal;font-weight:300}}
.sum{{margin-top:6px;font-size:13px;color:#5b616b}} .sum b{{color:#e5484d}} .sum u{{text-decoration:none;color:#c98a00;font-weight:700}}
.wrap{{overflow-x:auto;padding:12px 10px}}
table{{border-collapse:separate;border-spacing:0;background:#fff;border:1px solid #e1e4e8;border-radius:6px;font-size:12px}}
th,td{{padding:6px 5px;border-bottom:1px solid #f0f1f3;text-align:center;white-space:nowrap}}
thead th{{position:sticky;top:0;background:#fff;vertical-align:bottom;height:92px}}
thead th span{{writing-mode:vertical-rl;font-weight:600;color:#5b616b}}
th.pl{{position:sticky;left:0;background:#fff;text-align:left;font-weight:700;padding-left:10px;cursor:pointer}}
th.pl b{{display:inline-block;margin-left:4px;background:#e5484d;color:#fff;border-radius:9px;padding:0 6px;font-size:11px}}
td i{{display:inline-block;width:14px;height:14px;border-radius:50%}}
tr{{cursor:pointer}} tr:hover th.pl,tr:hover td{{background:#f7faff}}
.leg{{font-size:12px;color:#5b616b;padding:0 18px}} .leg i{{display:inline-block;width:10px;height:10px;border-radius:50%;margin:0 3px 0 10px;vertical-align:-1px}}
#d{{position:fixed;inset:0;background:#fff;overflow:auto;display:none;padding:16px 16px 40px}}
#d h2{{font-size:18px;margin:0 0 10px}} #d .x{{float:right;font-size:14px;border:1px solid #d7dbe0;border-radius:5px;padding:5px 12px;background:#fff}}
#d li{{list-style:none;padding:7px 0;border-bottom:1px solid #f0f1f3;font-size:13px}} #d ul{{padding:0;margin:0 0 14px}}
#d li i{{display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:7px}}
.shots{{display:flex;gap:8px;overflow-x:auto}} .shots img{{width:240px;border:1px solid #e1e4e8;border-radius:6px}}
</style>
<div class="top"><h1>니즈콕 <em>전국 점검표</em></h1>
<div class="sum">{NOW:%m월 %d일 %H:%M} 점검 · 동네 {len(rows)}곳 · 빨강 <b>{red}</b> · 노랑 <u>{yel}</u> · 줄을 누르면 화면 사진과 이유가 나와요</div></div>
<p class="leg"><i style="background:#2bb36b"></i>정상<i style="background:#f2b233"></i>살펴볼 것<i style="background:#e5484d"></i>고장 의심<i style="background:#d3d7dd"></i>해당 없음</p>
<div class="wrap"><table><thead><tr><th class="pl">동네</th>{head}</tr></thead><tbody>{''.join(body)}</tbody></table></div>
<div id="d"></div>
<script>
const D={data};const C={json.dumps(color)};
function show(i){{const r=D[i];let h='<button class="x" onclick="d.style.display=\\'none\\'">닫기</button><h2>'+r.name+'</h2><ul>';
const order={{red:0,yellow:1,green:2,gray:3}};
Object.entries(r.cells).sort((a,b)=>order[a[1][0]]-order[b[1][0]]).forEach(([k,v])=>h+='<li><i style="background:'+C[v[0]]+'"></i><b>'+k+'</b> · '+v[1]+'</li>');
h+='</ul><div class="shots">'+r.shots.map(s=>'<img src="'+s+'">').join('')+'</div>';
if(r.errs.length)h+='<p style="font-size:12px;color:#8a9099">화면 오류: '+r.errs.join('<br>')+'</p>';
h+='<p style="font-size:12px;color:#8a9099">불러오기 '+r.secs+'초</p>';
d.innerHTML=h;d.style.display='block';window.scrollTo(0,0);}}
</script></html>"""


if __name__ == "__main__":
    rows = run()
    with open(f"{OUT}/index.html", "w", encoding="utf-8") as fp:
        fp.write(html(rows))
    with open(f"{OUT}/result.json", "w", encoding="utf-8") as fp:
        json.dump({"at": NOW.isoformat(), "rows": rows}, fp, ensure_ascii=False)
    red = [(r["name"], k, v[1]) for r in rows for k, v in r["cells"].items() if v[0] == "red"]
    print(f"빨강 {len(red)}칸")
    for x in red:
        print(" -", *x)
