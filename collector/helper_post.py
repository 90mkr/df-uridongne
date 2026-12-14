"""도우미 글 (12-11 대표님) — 「니즈콕」(운영자) 이름으로 전국 자유게시판에 하루 1~2개.
    tip       월·수·금 아침 도움 되는 정보·니즈콕 활용 글 하나 (12-11 질문 글은 뺌)
    lotto     토요일 밤~일요일 아침 그 주 로또 당첨번호 (나온 뒤 한 번만)
같은 날·같은 회차 글은 문서 이름을 정해 두고 만들어서 두 번 올라가지 않음.
    FIREBASE_SA  파이어베이스 서비스 계정 JSON (깃허브 비밀) — 없으면 건너뜀
    MODE         tip | lotto (안 주면 지금 시각으로 정함)
"""
import json, os, sys, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone

SA = os.environ.get("FIREBASE_SA", "").strip()
KST = timezone(timedelta(hours=9))
NAME = "니즈콕"  # 앱의 kOfficialName — 운영자 표시(로고)로 보임
UID = "needzkok_helper"  # 관리자 계정을 못 찾을 때만
ADMIN_EMAIL = "dfmail@naver.com"  # 12-11 대표님: 일반 이웃이 아니라 관리자 글로
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 12-11 대표님: 사람이 없을 때 질문 글은 아무도 답하지 않으면 더 어색함 → 도움 되는 정보·니즈콕 활용 글만.
# 월·수·금 아침에 아래 순서대로 하나씩, 한 번씩만 (다 쓰면 멈춤 — 새 글은 여기 더하면 이어서 나감).
TIPS = [
    ("[니즈콕 활용] 지하주차장, 어디 세웠는지 헷갈릴 때",
     "아파트 지하주차장에서 차 세운 곳이 기억나지 않을 때가 많죠.\n\n"
     "차에서 내리면서 니즈콕 「내 차 어디 댔지」에서 「여기 세웠어요」를 눌러 두세요.\n"
     "층과 기둥 번호를 적거나 사진을 남겨 두면 다시 찾을 때 바로 보입니다.\n\n"
     "휴대폰 바탕화면에 니즈콕 위젯을 올려 두면 앱을 켜지 않고 바로 누를 수 있어요."),
    ("[니즈콕 활용] 밤·주말에 문 연 약국 찾기",
     "늦은 밤이나 일요일에 약이 필요할 때, 문 연 약국을 찾느라 헤매지 마세요.\n\n"
     "니즈콕 생활 도구 「지금 문 연 약국」을 열면 지금 문을 연 약국이 가까운 순서로 나옵니다.\n"
     "닫는 시간과 전화번호, 길안내까지 한 번에 볼 수 있어요."),
    ("[니즈콕 활용] 단지 앞 버스, 나가기 전에 확인하세요",
     "버스 정류장에 나가서 기다리는 시간, 줄일 수 있어요.\n\n"
     "니즈콕 홈의 「단지 앞 버스」에서 가장 가까운 정류장의 버스 도착 시간이 실시간으로 나옵니다.\n"
     "현관을 나서기 전에 한 번 보고 출발하세요."),
    ("[니즈콕 활용] 처음 가는 곳, 지하철 어디서 갈아타나요?",
     "처음 가는 곳은 몇 호선을 타고 어디서 갈아타야 할지가 가장 헷갈리죠.\n\n"
     "니즈콕 「지하철」에서 출발역과 도착역을 고르면 갈아타는 역까지 한눈에 보입니다.\n"
     "출발역은 가장 가까운 역이 먼저 잡혀 있어요."),
    ("[생활 정보] 오늘 무슨 쓰레기 버리는 날이지?",
     "아파트마다 재활용 배출 요일이 달라서 헷갈릴 때가 있습니다.\n\n"
     "니즈콕 「쓰레기·분리수거」에서 우리 단지 배출 요일과 오늘 버릴 것을 확인할 수 있어요.\n"
     "헷갈리는 물건을 어디에 버려야 하는지도 함께 찾아볼 수 있습니다."),
    ("[생활 정보] 기름값, 동네 주유소마다 꽤 다릅니다",
     "같은 동네라도 주유소마다 리터당 수십 원씩 차이가 나는 경우가 많습니다.\n\n"
     "니즈콕 「주유소」에서 우리 동네 휘발유·경유 최저가 주유소를 가까운 순서로 볼 수 있어요.\n"
     "가득 넣을 때 한 번만 확인해도 차이가 납니다."),
    ("[니즈콕 활용] 급할 때 가까운 공중화장실",
     "밖에서 갑자기 화장실이 급할 때가 있죠.\n\n"
     "니즈콕 「가까운 공중화장실」을 열면 지금 있는 곳에서 가장 가까운 한 곳이 크게 나오고, 길안내도 바로 됩니다.\n"
     "앱 아이콘을 길게 누르면 나오는 바로가기에서도 열 수 있어요."),
    ("[니즈콕 활용] 집 기준? 지금 있는 곳 기준?",
     "니즈콕 화면 맨 위 「집 / 현위치」 단추를 누르면 앱 전체 기준이 한 번에 바뀝니다.\n\n"
     "집에서는 「집」으로 두고 우리 단지 정보를 보고,\n"
     "밖에 나가면 「현위치」로 바꿔서 근처 약국·주차장·화장실을 찾아보세요."),
    ("[생활 정보] 전기차 충전소, 빈자리부터 확인",
     "충전소까지 갔는데 자리가 다 차 있으면 난감하죠.\n\n"
     "니즈콕 「충전소」에서 가까운 충전소와 지금 비어 있는 충전기 수를 먼저 확인할 수 있어요."),
    ("[니즈콕 활용] 홈 화면, 내게 필요한 것만 남기세요",
     "니즈콕은 내게 필요한 것만 골라 쓰는 앱입니다.\n\n"
     "「홈 편집」에서 잘 안 쓰는 칸은 끄고, 자주 보는 칸은 위로 올려 보세요.\n"
     "버스·지하철·약국처럼 매일 보는 것만 남기면 훨씬 깔끔해집니다."),
    ("[생활 정보] 우리 아이 학교 급식·시간표",
     "아이 학교 급식 메뉴나 학사일정을 매번 학교 홈페이지에서 찾기 번거로우셨죠.\n\n"
     "니즈콕 「학교 생활」에 학교와 학년·반을 한 번 등록해 두면 급식·시간표·학사일정을 바로 볼 수 있어요."),
    ("[니즈콕 활용] 동네 가게 전화번호, 한 번에",
     "세탁소·떡집·열쇠집처럼 가끔 필요한 동네 가게 연락처, 찾기 어렵죠.\n\n"
     "니즈콕 「전화번호부」에서 분류별로 우리 동네 가게를 보고 바로 전화할 수 있어요.\n"
     "목록에 없는 가게는 이웃이 알려 주거나 사장님이 직접 등록할 수도 있습니다."),
    ("[생활 정보] 주차할 곳 미리 찾아보기",
     "처음 가는 동네에서는 주차가 제일 걱정이죠.\n\n"
     "니즈콕 「주차 어디 하지」에서 목적지 근처 공영주차장과 요금을 미리 확인해 보세요."),
    ("[니즈콕 활용] 날씨, 일주일치와 미세먼지까지",
     "니즈콕 「날씨·미세먼지」에서 오늘 날씨는 물론 일주일 날씨와 미세먼지, 생활 지수까지 한 화면에서 볼 수 있습니다.\n\n"
     "내일 갈 곳이나 가족이 사는 지역을 저장해 두면 눌러서 바로 바꿔 볼 수 있어요."),
    ("[생활 정보] 아파트 실거래가 궁금할 때",
     "우리 단지가 요즘 얼마에 거래되는지 궁금하셨다면,\n"
     "니즈콕 「우리 단지 최근 거래」에서 매매와 전월세 최근 거래를 확인할 수 있어요.\n\n"
     "국토교통부 공개 자료를 그대로 보여 드립니다."),
]


LOTTO_SOURCES = [
    "https://needzkok.com/data/lotto/draws.json",
    "https://raw.githubusercontent.com/90mkr/df-uridongne/main/web/data/lotto/draws.json",
]
FIRST_DAY = datetime(2002, 12, 7, tzinfo=KST).date()


def token(sa):
    from google.oauth2 import service_account
    import google.auth.transport.requests as gr
    cred = service_account.Credentials.from_service_account_info(sa, scopes=["https://www.googleapis.com/auth/datastore", "https://www.googleapis.com/auth/cloud-platform"])
    cred.refresh(gr.Request())
    return cred.token


def fs_val(v):
    if isinstance(v, bool):
        return {"booleanValue": v}
    if isinstance(v, int):
        return {"integerValue": str(v)}
    if isinstance(v, list):
        return {"arrayValue": {"values": [fs_val(x) for x in v]}} if v else {"arrayValue": {}}
    if isinstance(v, datetime):
        return {"timestampValue": v.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
    return {"stringValue": str(v)}


def admin_uid(project, tok):
    """관리자(dfmail@naver.com) 계정 번호 — 관리자가 직접 쓴 글과 똑같이 보이고 관리자가 고치고 지울 수 있게."""
    try:
        req = urllib.request.Request(f"https://identitytoolkit.googleapis.com/v1/projects/{project}/accounts:lookup",
                                     data=json.dumps({"email": [ADMIN_EMAIL]}).encode(), method="POST",
                                     headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.loads(r.read().decode())["users"][0]["localId"]
    except Exception as e:
        print("  관리자 계정 찾기 실패:", repr(e)[:100])
        return UID


def create(project, tok, doc_id, title, body):
    """글 하나 만들기 — 같은 문서 이름이 이미 있으면 False (두 번 안 올라감)."""
    fields = {
        "cid": "all", "area": "", "cat": "free", "t": title[:60], "b": body[:1000],
        "uid": admin_uid(project, tok), "name": NAME, "at": datetime.now(timezone.utc),
        "n": 0, "done": False, "ph": [], "th": [], "av": -1, "dong": "", "v": 0, "cn": "",
    }
    url = f"https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents/dn_posts?documentId={doc_id}"
    req = urllib.request.Request(url, data=json.dumps({"fields": {k: fs_val(v) for k, v in fields.items()}}).encode(),
                                 method="POST", headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30):
            print("  올림:", title)
            return True
    except urllib.error.HTTPError as e:
        if e.code == 409:
            print("  이미 올라가 있음:", doc_id)
            return False
        raise


TIP_START = datetime(2026, 12, 14, tzinfo=KST).date()  # 월요일부터
TIP_DAYS = (0, 2, 4)  # 월·수·금


def tip(now):
    d = now.date()
    if d < TIP_START or d.weekday() not in TIP_DAYS:
        print("  오늘은 정보 글 올리는 날이 아님")
        return None
    i = (d - TIP_START).days // 7 * len(TIP_DAYS) + TIP_DAYS.index(d.weekday())
    if i >= len(TIPS):
        print("  준비된 정보 글을 다 올림 — TIPS 에 새 글을 더하면 이어서 나감")
        return None
    title, body = TIPS[i]
    return f"helper_tip_{i:03d}", title, body


def latest_draw():
    best = None
    for u in LOTTO_SOURCES:
        try:
            with urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "needzkok-helper"}), timeout=25) as r:
                d = json.loads(r.read().decode("utf-8"))
            last = d["draws"][-1]
            if best is None or last[0] > best[0]:
                best = last
        except Exception as e:
            print("  로또 자료 받기 실패:", u[:60], repr(e)[:80])
    return best


def won(x):
    if x >= 100000000:
        eok, man = divmod(x // 10000, 10000)
        return f"{eok}억 {man:,}만 원" if man else f"{eok}억 원"
    return f"{x:,}원"


def lotto(now):
    days = (now.date() - FIRST_DAY).days
    expect = days // 7 + 1 - (1 if days % 7 == 0 and now.hour < 21 else 0)
    d = latest_draw()
    if not d or d[0] < expect:
        print(f"  {expect}회 당첨번호가 아직 안 나옴 (받은 것: {d[0] if d else '없음'}회)")
        return None
    if d[0] > expect:
        return None
    no, ymd, nums, bonus, ranks = d[0], d[1], d[2], d[3], d[4]
    title = f"[로또] 제{no}회 당첨번호 {' '.join(str(n) for n in nums)} + {bonus}"
    first_n, first_amt = ranks[0]
    lines = [
        f"제{no}회 로또 당첨번호입니다. ({ymd[5:7].lstrip('0')}월 {ymd[8:].lstrip('0')}일 추첨)",
        "",
        f"당첨번호  {'  '.join(str(n) for n in nums)}",
        f"보너스  {bonus}",
        "",
        f"1등 {first_n}명 · 1인당 {won(first_amt)}" if first_n else "1등 당첨자는 없어요.",
        "",
        "니즈콕 생활 도구 「복권」에서 우리 동네 1등 판매점도 볼 수 있어요.",
        "다들 당첨되셨나요? 댓글로 남겨 주세요.",
    ]
    return f"helper_lotto_{no}", title, "\n".join(lines)


def purge_lotto(project, tok):
    """12-14 대표님: 운영자(니즈콕)가 올린 로또 글을 모두 지움 — 관리자가 로또만 올리는 것처럼 보여서 (댓글도 함께)."""
    base = f"https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents"
    H = {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}
    def call(url, data=None, method="GET"):
        req = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None, method=method, headers=H)
        with urllib.request.urlopen(req, timeout=30) as r:
            t = r.read().decode()
            return json.loads(t) if t else {}
    q = {"structuredQuery": {"from": [{"collectionId": "dn_posts"}],
         "where": {"fieldFilter": {"field": {"fieldPath": "cid"}, "op": "EQUAL", "value": {"stringValue": "all"}}}, "limit": 1000}}
    rows = call(f"{base}:runQuery", q, "POST")
    q2 = {"structuredQuery": {"from": [{"collectionId": "dn_posts"}],
          "where": {"fieldFilter": {"field": {"fieldPath": "name"}, "op": "EQUAL", "value": {"stringValue": NAME}}}, "limit": 1000}}
    seen = {r.get("document", {}).get("name") for r in rows}
    rows += [r for r in call(f"{base}:runQuery", q2, "POST") if r.get("document", {}).get("name") not in seen]
    n = 0
    for row in rows:
        d = row.get("document")
        if not d:
            continue
        f = d.get("fields", {})
        title = f.get("t", {}).get("stringValue", "")
        name = f.get("name", {}).get("stringValue", "")
        doc_id = d["name"].rsplit("/", 1)[1]
        if "로또" not in title or not (doc_id.startswith("helper_lotto_") or name == NAME):
            continue
        try:
            for c in call(f"{base}/dn_posts/{doc_id}/cm?pageSize=300").get("documents", []):
                call(f"https://firestore.googleapis.com/v1/{c['name']}", method="DELETE")
        except Exception as e:
            print("  댓글 지우기 실패:", doc_id, repr(e)[:80])
        call(f"https://firestore.googleapis.com/v1/{d['name']}", method="DELETE")
        print("  지움:", title)
        n += 1
    print(f"  로또 글 {n}개 지움")


def main():
    if not SA:
        print("FIREBASE_SA 가 없어 건너뜁니다.")
        return 0
    now = datetime.now(KST)
    if os.environ.get("MODE") == "check":  # 관리자 계정 찾기만 확인 (글은 안 올림)
        sa = json.loads(SA)
        print("  관리자 계정:", "찾음" if admin_uid(sa["project_id"], token(sa)) != UID else "못 찾음")
        return 0
    if os.environ.get("MODE") == "purge_lotto":
        sa = json.loads(SA)
        purge_lotto(sa["project_id"], token(sa))
        return 0
    if os.environ.get("MODE") == "lotto":  # 12-14 대표님: 로또 글은 더 올리지 않음
        print("로또 글은 올리지 않습니다 (12-14 대표님).")
        return 0
    mode = os.environ.get("MODE", "").strip() or ("lotto" if now.weekday() in (5, 6) and (now.hour >= 21 or now.hour < 12) else "tip")
    item = tip(now) if mode == "tip" else lotto(now)
    if not item:
        return 0
    sa = json.loads(SA)
    create(sa["project_id"], token(sa), *item)
    return 0


if __name__ == "__main__":
    sys.exit(main())
