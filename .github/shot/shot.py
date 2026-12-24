"""우리동네 화면 사진 (휴대폰 390x844 · 태블릿 가로 1180x820). 사용: shot.py 주소 저장폴더"""
import json
import re
import os
import sys
import time

from playwright.sync_api import sync_playwright

URL, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
log = []
_pg = [None]  # 지금 열린 페이지 (상황 함수에서 직접 누를 때)
# 아파트가 아닌 집 (대표님 11-28: 「주택·빌라」 누르면 하얀 화면) — 준비된 동네 안 / 밖
HOUSE = {"id": "home_1764300000000", "n": "우리 집 (송도)", "a": "", "ar": "songdo", "y": 37.3925, "x": 126.6390}
HOUSE_FAR = {"id": "home_1764300000001", "n": "우리 집", "a": "", "ar": "", "y": 35.1595, "x": 126.8526}
GUWOL = {"id": "home_1764300000003", "n": "부원A주택", "a": "인천 남동구 인주대로618번길 15", "ar": "k28200_2", "y": 37.4484, "x": 126.7050}  # 12-24 구월동인데 간석으로 저장된 집
SINSA = {"id": "home_1764300000002", "n": "우리 집", "a": "서울 은평구 응암동", "ar": "", "y": 37.5980, "x": 126.9150}
# 12-14 대표님 화면(압구정 미성2차): 서울 단지 — 저녁 「오늘 열차 끝」·위젯 사라짐·반포역 1.8km 가 났던 곳
APGU = {"id": "shot_apgu", "n": "압구정 미성2차아파트", "a": "서울 강남구 압구정로", "ar": "", "y": 37.5313, "x": 127.0262}
# 태그에 들어 있는 시각으로 브라우저 시계를 맞춤 (한국 시간) — 「아침」 08:00 · 「저녁」 19:02 · 「막차」 23:40
CLOCK = {"아침": (8, 0), "저녁": (19, 2), "막차": (23, 40)}
CPX = {"id": "403605977", "n": "힐스테이트송도더테라스", "a": "인천 연수구 센트럴로 415", "ar": "songdo", "y": 37.410352, "x": 126.626616}


def session(b, tag, W, H, steps):
    ctx = b.new_context(viewport={"width": W, "height": H}, device_scale_factor=2, locale="ko-KR", timezone_id="Asia/Seoul",
                        # 12-24 「현위치」 태그: 집은 송도인데 지금은 부산 동래구 온천동에 있는 상황
                        **({"geolocation": {"latitude": 35.2073, "longitude": 129.0700}, "permissions": ["geolocation"]} if "현위치" in tag else {}))
    for k, (hh, mm) in CLOCK.items():
        if k in tag:
            import datetime as _dt
            kst = _dt.timezone(_dt.timedelta(hours=9))
            now = _dt.datetime.now(kst)
            ctx.clock.set_system_time(now.replace(hour=hh, minute=mm, second=0, microsecond=0))
    ctx.add_init_script(
        "localStorage.setItem('flutter.complex', %s);" % json.dumps(json.dumps(json.dumps(GUWOL if "구월" in tag else APGU if "압구정" in tag else SINSA if "신사" in tag else HOUSE_FAR if "주택먼" in tag else HOUSE if "주택" in tag else CPX, ensure_ascii=False)))
        + ("" if "인트로" in tag else "localStorage.setItem('flutter.intro.seen', %s);" % json.dumps(json.dumps("1")))
        # 12-19 처음 질문 세 개(홈 맞추기): 「맞춤」 상황에서만 보이게, 나머지는 건너뜀
        + ("" if "맞춤" in tag else "localStorage.setItem('flutter.home.fitAsked', %s);" % json.dumps(json.dumps("1")))
        + "localStorage.setItem('flutter.school.mine', %s);" % json.dumps(json.dumps(json.dumps(["7341308"])))
        + "localStorage.setItem('flutter.anniv.list', %s);" % json.dumps(json.dumps(json.dumps(ANNIV, ensure_ascii=False)))
        + ("localStorage.setItem('flutter.here.choice', %s);" % json.dumps(json.dumps(json.dumps({"v": True}))) if "현위치" in tag else "")
        + ("localStorage.setItem('flutter.home.on', %s);" % json.dumps(json.dumps(json.dumps(["m:pet"]))) if "반려" in tag else "")
        + ("localStorage.setItem('flutter.subway.ride', %s);" % json.dumps(json.dumps(json.dumps(ride_seed(), ensure_ascii=False))) if "가는중" in tag else "")
        + "localStorage.setItem('flutter.alarm.list', %s);" % json.dumps(json.dumps(json.dumps([{"h": 7, "m": 0, "l": "출근 준비", "d": [2, 3, 4, 5, 6]}, {"h": 22, "m": 0, "l": "약 먹기", "d": [1, 2, 3, 4, 5, 6, 7]}], ensure_ascii=False)))
    )
    pg = ctx.new_page()
    _pg[0] = pg
    pg.on("console", lambda m: log.append(f"[{tag} 콘솔] {m.text}"[:300]) if m.type == "error" else None)
    n = [0]

    def shot(name):
        n[0] += 1
        pg.screenshot(path=f"{OUT}/{tag}_{n[0]:02d}_{name}.png")
        log.append(f"사진 {tag}_{n[0]:02d}_{name}")

    def sem():
        pg.evaluate("() => { const e = document.querySelector('flt-semantics-placeholder'); if (e) e.click(); }")
        time.sleep(1)

    def tap(text, wait=3.0, exact=True):
        pat = re.compile(text) if isinstance(text, re.Pattern) is False and text.startswith("^") else None
        gets = (lambda: pg.get_by_text(pat),) if pat else (lambda: pg.get_by_role("button", name=text, exact=exact), lambda: pg.get_by_text(text, exact=exact))
        for get in gets:
            try:
                loc = get()
                for i in range(loc.count()):
                    bb = loc.nth(i).bounding_box()
                    if bb and bb["width"] > 0 and 0 <= bb["y"] < H:
                        pg.mouse.click(bb["x"] + bb["width"] / 2, bb["y"] + bb["height"] / 2)
                        time.sleep(wait)
                        return True
            except Exception as e:
                log.append(f"찾기 오류 {text}: {e}")
        log.append(f"[{tag}] 못 찾음: {text}")
        return False

    def drag(x0, y0, x1, y1, wait=2.0):
        pg.mouse.move(x0, y0)
        pg.mouse.down()
        for i in range(1, 16):
            pg.mouse.move(x0 + (x1 - x0) * i / 15, y0 + (y1 - y0) * i / 15)
            time.sleep(0.02)
        pg.mouse.up()
        time.sleep(wait)

    pg.goto(URL, wait_until="load", timeout=120000)
    time.sleep(9)
    sem()
    global tap_xy, pg_wheel, seen, tap_has
    def tap_xy(x, y, wait=4.0):
        pg.mouse.click(x, y)
        time.sleep(wait)

    def pg_wheel(dy, x=None, y=None):
        pg.mouse.move(x or W // 2, y or H // 2)
        pg.mouse.wheel(0, dy)
        time.sleep(2)

    def tap_has(text, wait=4.0):
        """의미 칸(aria-label·글자)에 text 가 들어 있는 가장 작은 칸 누르기"""
        bb = pg.evaluate("""(t) => { let best = null;
          for (const e of document.querySelectorAll('flt-semantics, [aria-label], [role=button]')) {
            const s = (e.getAttribute('aria-label') || '') + ' ' + (e.textContent || '');
            if (!s.includes(t)) continue;
            const r = e.getBoundingClientRect();
            if (r.width < 4 || r.height < 4 || r.top < 0 || r.top > innerHeight - 40) continue;
            if (!best || r.width * r.height < best.w * best.h) best = {x: r.left + r.width / 2, y: r.top + Math.min(r.height / 2, 40), w: r.width, h: r.height};
          } return best; }""", text)
        if not bb:
            log.append(f"[{tag}] 못 찾음(칸): {text}")
            return False
        pg.mouse.click(bb["x"], bb["y"])
        time.sleep(wait)
        return True

    def seen(text):
        try:
            loc = pg.get_by_text(re.compile(text))
            for i in range(loc.count()):
                bb = loc.nth(i).bounding_box()
                if bb and 0 <= bb["y"] < H - 260:
                    return True
        except Exception:
            pass
        return False
    steps(shot, tap, drag, sem, W, H)
    ctx.close()


def phone(shot, tap, drag, sem, W, H):
    shot("홈")
    for i in range(4):
        pg_wheel(1500)
    pg_wheel(-1200)
    shot("홈_버스지하철")
    tap_has("단지 앞 버스", wait=10) or tap_xy(W // 2, 300, wait=10)
    shot("버스_지도_아래창")
    pg_wheel(500, W // 2, int(H * 0.75))
    shot("버스_아래창_내림")
    tap_has("목록으로 보기", wait=6)
    shot("버스_목록")


def school(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    shot("생활도구")
    tap_has("급식", wait=8)
    shot("학교급식")
    pg_wheel(900)
    shot("학교급식_아래")


def parcel(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    tap_has("택배", wait=8)
    shot("택배우편")


def trash(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    tap_has("분리수거", wait=8)
    shot("쓰레기")
    pg_wheel(700)
    shot("쓰레기_아래")


def guwol(shot, tap, drag, sem, W, H):
    shot("홈")
    pg_wheel(600)
    shot("홈_아래")
    pg_wheel(-900)
    tap_has("내 정보", wait=3)
    shot("내정보")
    tap_has("부원A주택", wait=5)
    shot("고르기")
    tap_has("주택·빌라", wait=2)
    tap_has("주소로 찾기", wait=1)
    _pg[0].keyboard.type("인천 남동구 구월동 201-119")
    _pg[0].keyboard.press("Enter")
    _pg[0].wait_for_timeout(4000)
    shot("주소찾기")


def trashhere(shot, tap, drag, sem, W, H):
    pg_wheel(500)
    shot("홈_배출카드")
    pg_wheel(500)
    shot("홈_배출카드_아래")
    trash(shot, tap, drag, sem, W, H)


ANNIV = [{'id': 1, 't': '기타', 'k': '기타', 'm': 11, 'd': 25, 'l': False, 'r': [0, 1]}, {'id': 2, 't': '성하 생일', 'k': '생일', 'm': 6, 'd': 16, 'l': False, 'y': 1990, 'r': [0, 1]}, {'id': 3, 't': '엄마 제사', 'k': '제사', 'm': 6, 'd': 25, 'l': True, 'r': [0, 1]}, {'id': 4, 't': '결혼기념일', 'k': '기념일', 'm': 11, 'd': 24, 'l': False, 'y': 2010, 'r': [0, 1]}]


def anniv(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    tap_has("기념일", wait=8)
    shot("기념일")


def gas(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    tap_has("주유소", wait=8)
    shot("주유소")
    pg_wheel(600)
    shot("주유소_아래")
    pg_wheel(-1200)
    tap_has("지도", wait=8)
    shot("주유소_지도")


def alarm(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    tap_has("알람", wait=8)
    shot("알람")


def parking(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    shot("도구")
    tap_has("단지 홈", wait=4)
    for i in range(3):
        pg_wheel(700)
    shot("홈_주차")
    pg_wheel(500)
    shot("홈_주차2")


def toilet(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    shot("도구")
    tap_has("화장실", wait=14)
    shot("화장실")
    pg_wheel(700)
    shot("화장실_아래")


def bus(shot, tap, drag, sem, W, H):
    # 12-10: 그림 띠 접기 · 지도 위로 올라오는 창 확인
    tap_has("단지 앞 버스", wait=10) or tap_xy(W // 2, 300, wait=10)
    shot("버스_처음")
    drag(W // 2, H * 0.75, W // 2, H * 0.35, wait=2)
    shot("버스_위로끌기")
    tap("지도", wait=8, exact=False)
    shot("버스_지도")
    drag(W // 2, int(H * 0.62), W // 2, int(H * 0.2), wait=2)
    shot("버스_창올림")
    drag(W // 2, int(H * 0.3), W // 2, int(H * 0.8), wait=2)
    shot("버스_창내림")


def pethome(shot, tap, drag, sem, W, H):
    time.sleep(6)
    shot("홈_반려배너")
    pg_wheel(500)
    shot("홈_아래")
    tap_has("생활 도구", wait=4)
    tap_has("반려동물", wait=12)
    shot("반려_첫화면")


def intro(shot, tap, drag, sem, W, H):
    shot("안내1")
    tap("다음", wait=3)
    shot("안내2")
    tap("다음", wait=3)
    shot("안내3")
    tap("시작하기", wait=6)
    shot("안내뒤_홈")


def homefit(shot, tap, drag, sem, W, H):
    # 12-19 처음 질문 세 개 → 다 됐어요 → 맞춘 홈 (찾기 칸·이번 주 추천 카드)
    shot("질문1")
    tap_has("버스·지하철", wait=3)
    shot("질문2")
    tap_has("학교 다니는 아이", wait=3)
    shot("질문3")
    tap_has("네, 함께 살아요", wait=5)
    shot("다됨")
    tap_has("홈 보러 가기", wait=8)
    shot("맞춘홈")
    pg_wheel(1500)
    shot("맞춘홈_아래")


def guide(shot, tap, drag, sem, W, H):
    tap_has("생활 도구", wait=4)
    pg_wheel(1500)
    shot("도구_앱설정")
    tap_has("사용 방법", wait=5)
    shot("사용방법1")
    pg_wheel(700)
    shot("사용방법2")
    pg_wheel(700)
    shot("사용방법3")
    pg_wheel(1400)
    shot("사용방법4")


def house(shot, tap, drag, sem, W, H):
    shot("홈")
    tap_has("동네 이야기", wait=5)
    shot("동네이야기")
    tap_has("전화번호부", wait=5)
    shot("전화번호부")


def sinsa(shot, tap, drag, sem, W, H):
    shot("홈")
    for i in range(3):
        pg_wheel(700)
        time.sleep(6)
        shot(f"홈_아래{i}")
    tap_has("전화번호부", wait=12)
    shot("전화번호부")
    tap_has("생활 도구", wait=8)
    tap_has("지하철", wait=20)
    shot("지하철")


def apgu(shot, tap, drag, sem, W, H):
    """서울 단지 — 홈 위젯(버스·지하철)이 보이는지, 지하철 상세·역 정보, 버스 (12-14)"""
    time.sleep(8)  # 역·정류장 찾기 (실패하면 몇 초 뒤 다시 부름)
    shot("홈")
    for i in range(2):
        pg_wheel(700)
        time.sleep(5)
        shot(f"홈_아래{i}")
    tap_has("생활 도구", wait=8)
    tap_has("지하철", wait=20)
    shot("지하철")
    pg_wheel(600)
    shot("지하철_아래")
    pg_wheel(-1200)
    tap_has("역 정보", wait=8)
    shot("역정보")


def homecards(shot, tap, drag, sem, W, H):
    pg = _pg[0]
    """12-20 홈 카드 ⋮ — 좁은 폰에서 카드마다 ⋮ 가 단추와 겹치지 않는지 홈을 위에서 아래까지 찍고 메뉴·숨기기까지"""
    shot("홈")
    for i in range(9):
        pg_wheel(520)
        shot(f"홈_{i + 1}")
    pg_wheel(-20000)
    tap_has("카드 메뉴", wait=3)
    shot("카드메뉴")
    pg.keyboard.press("Escape")
    time.sleep(1.5)
    # 두 번째 카드(문 연 약국은 저녁·주말 자동 칸이라 숨기기가 꺼져 있음) 메뉴로 숨기기·되돌리기 확인
    bb = pg.evaluate("""() => { const a = [...document.querySelectorAll('flt-semantics, [aria-label], [role=button]')].filter(e => (e.getAttribute('aria-label') || '').includes('카드 메뉴')).map(e => e.getBoundingClientRect()).filter(r => r.width > 4 && r.top > 0 && r.top < innerHeight - 80).sort((x, y) => x.top - y.top); const r = a[1] || a[0]; return r ? {x: r.left + r.width / 2, y: r.top + r.height / 2} : null; }""")
    if bb:
        pg.mouse.click(bb["x"], bb["y"])
    else:
        pg.mouse.click(W - 36, 618)  # 360폭: 두 번째 카드(단지 앞 버스) ⋮ 자리
    time.sleep(3)
    shot("카드메뉴2")
    tap("홈에서 숨기기", wait=1.2) or tap_has("홈에서 숨기기", wait=1.2)
    shot("숨김_되돌리기")


def calendar(shot, tap, drag, sem, W, H):
    """12-20 달력: 명절·공휴일·이벤트 날 이름표 · 음력 함께 보기"""
    tap_has("달력", wait=4)
    shot("달력")
    tap("음력 함께 보기", wait=2) or tap_has("음력 함께 보기", wait=2)
    shot("달력_음력")
    pg_wheel(500)
    shot("달력_음력_아래")


def ride_seed():
    """12-24 지하철 가는 중: 인천1호선 → 1호선, 지금 동막을 지난 것처럼"""
    now = int(time.time())
    def leg(line, color, stops, start, step, every, n, gap):
        return {"line": line, "ud": "U", "rt": "", "color": color, "gap": gap, "stops": stops,
                "trains": [{"e": "검단호수공원" if "인천" in line else "소요산", "t": [start + k * every + i * step for i in range(len(stops))]} for k in range(n)]}
    a = ["센트럴파크", "인천대입구", "지식정보단지", "테크노파크", "캠퍼스타운", "동막", "동춘", "원인재", "신연수", "선학", "문학경기장", "인천터미널", "예술회관", "인천시청", "간석오거리", "부평삼거리", "동수", "부평"]
    b = ["부평", "부개", "송내", "중동", "부천", "소사", "역곡", "온수", "오류동", "개봉", "구일", "구로", "신도림"]
    return {"to": "신도림", "from": 0, "conf": now - 700, "api": "", "pin": {"0": 0}, "shift": {},
            "legs": [leg("인천1호선", 0xFF7CA8D5, a, now - 700, 125, 480, 6, 0), leg("1호선", 0xFF0052A4, b, now - 600, 130, 420, 14, 240)]}


def ride(shot, tap, drag, sem, W, H):
    """12-24 지하철 가는 중 — 홈 아래 한 줄, 가는 중 화면, 노선도 경로의 안내 시작 단추"""
    shot("홈_한줄")
    tap_has("지금 동막역", wait=4) or tap_xy(W // 2, H - 66 - 21, wait=4)
    shot("가는중")
    pg_wheel(700)
    shot("가는중_아래")


def ridestart(shot, tap, drag, sem, W, H):
    pg = _pg[0]
    tap_has("생활 도구", wait=6)
    tap_has("지하철", wait=15)
    tap_has("노선도 보기", wait=8)
    tap_has("도착역 찾기", wait=3)
    shot("도착역")
    pg.mouse.click(W // 2, 294)
    time.sleep(1)
    pg.keyboard.type("예술회관", delay=60)
    time.sleep(2)
    shot("검색")
    tap("예술회관", wait=5) or tap_has("예술회관", wait=5) or tap_xy(110, 376, wait=5)
    pg.mouse.move(W // 2, H - 150)
    pg.mouse.wheel(0, 260)
    time.sleep(3)
    shot("경로")
    tap_has("지하철 안내 시작", wait=6)
    shot("안내시작")
    tap_has("지금 탔어요", wait=2)
    shot("탔어요")
    # 통합 길찾기 → 경로 자세히에도 같은 단추
    time.sleep(4)
    tap_xy(40, 28, wait=3)
    shot("뒤로")
    pg_wheel(1200)
    tap_has("자세한 길찾기", wait=12)
    shot("길찾기")
    tap_xy(W // 2, 330, wait=8)
    shot("경로자세히")
    if tap_has("지하철 안내 시작", wait=8):
        shot("경로자세히_안내")


def tablet(shot, tap, drag, sem, W, H):
    shot("홈")
    for i in range(4):
        pg_wheel(1500)
    pg_wheel(-1200)
    shot("홈_버스")
    tap_has("단지 앞 버스", wait=10) or tap_xy(W // 2, 300, wait=10)
    shot("버스_지도_창")


with sync_playwright() as p:
    b = p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader"])
    only = [x for x in os.environ.get("SHOT_ONLY", "").split(",") if x]
    for tag, W, H, f in [("폰압구정아침", 430, 932, apgu), ("폰압구정저녁", 430, 932, apgu), ("폰압구정막차", 430, 932, apgu), ("폰작은압구정저녁", 360, 740, apgu), ("폰버스", 430, 932, bus), ("폰작은버스", 360, 740, bus), ("폰신사", 430, 932, sinsa), ("폰주택", 390, 844, house), ("폰주택먼", 390, 844, house), ("폰인트로", 390, 844, intro), ("폰맞춤", 430, 932, homefit), ("폰작은맞춤", 360, 740, homefit), ("폰작은인트로", 360, 740, intro), ("폰안내", 430, 932, guide), ("폰작은안내", 360, 740, guide), ("탭안내", 1180, 820, guide), ("폰반려홈", 430, 932, pethome), ("폰작은반려홈", 360, 740, pethome), ("폰화장실", 430, 932, toilet), ("폰작은화장실", 360, 740, toilet), ("폰작은", 360, 740, phone), ("폰큰", 430, 932, phone), ("폰택배", 430, 932, parcel), ("폰작은택배", 360, 740, parcel), ("폰쓰레기", 430, 932, trash), ("폰작은쓰레기", 360, 740, trash), ("폰구월집", 390, 844, guwol), ("폰작은구월집", 340, 740, guwol), ("폰현위치쓰레기", 390, 844, trashhere), ("폰작은현위치쓰레기", 340, 740, trashhere), ("폰주차", 430, 932, parking), ("폰작은주차", 360, 740, parking), ("폰알람", 430, 932, alarm), ("폰작은알람", 360, 740, alarm), ("탭알람", 1180, 820, alarm), ("폰주유소", 430, 932, gas), ("폰작은주유소", 360, 740, gas), ("폰작은홈카드", 360, 740, homecards), ("폰작은달력", 360, 740, calendar), ("폰작은반려홈카드", 360, 740, homecards), ("폰작은가는중", 340, 720, ride), ("폰큰가는중", 430, 932, ride), ("폰안내시작", 390, 844, ridestart), ("탭", 1180, 820, tablet), ("탭세로", 820, 1180, tablet)]:
        if only and tag not in only:
            continue
        try:
            session(b, tag, W, H, f)
        except Exception as e:
            log.append(f"[{tag}] 오류 {e}")
    b.close()

open(f"{OUT}/log.txt", "w").write("\n".join(log))
print("\n".join(log))
