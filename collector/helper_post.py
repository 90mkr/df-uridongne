"""도우미 글 (12-11 대표님) — 「니즈콕」(운영자) 이름으로 전국 자유게시판에 하루 1~2개.
    question  매일 아침 「오늘의 질문」 하나
    lotto     토요일 밤~일요일 아침 그 주 로또 당첨번호 (나온 뒤 한 번만)
같은 날·같은 회차 글은 문서 이름을 정해 두고 만들어서 두 번 올라가지 않음.
    FIREBASE_SA  파이어베이스 서비스 계정 JSON (깃허브 비밀) — 없으면 건너뜀
    MODE         question | lotto (안 주면 지금 시각으로 정함)
"""
import json, os, sys, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone

SA = os.environ.get("FIREBASE_SA", "").strip()
KST = timezone(timedelta(hours=9))
NAME = "니즈콕"  # 앱의 kOfficialName — 운영자 표시(로고)로 보임
UID = "needzkok_helper"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 전국 누구나 답할 수 있는 가벼운 질문 (지역 게시판을 다시 열면 동네 질문으로 늘림)
QUESTIONS = [
    "우리 동네 숨은 맛집 하나만 알려 주세요",
    "요즘 즐겨 보는 드라마나 예능 있으세요?",
    "오늘 점심 메뉴는 뭐였어요?",
    "동네에서 산책하기 제일 좋은 길은 어디예요?",
    "단골 빵집이 있다면 추천 메뉴 하나만요",
    "이번 주말 계획 있으세요?",
    "요즘 가장 잘 산 물건 하나 자랑해 주세요",
    "추운 날 생각나는 음식 하나만 꼽는다면?",
    "아이랑 가기 좋은 동네 장소 있으세요?",
    "동네 세탁소·수선집 중 잘하는 곳 있으면 알려 주세요",
    "요즘 듣는 노래 한 곡 추천해 주세요",
    "집에서 키우는 반려동물이나 식물 있으세요?",
    "동네 카페 중 공부·작업하기 좋은 곳은?",
    "올해 꼭 해 보고 싶었던 일, 하셨어요?",
    "출퇴근길에 꼭 들르는 곳이 있나요?",
    "동네에서 주차하기 편한 곳 있으면 공유해 주세요",
    "배달 음식 중 최애 메뉴는?",
    "요즘 장 보는 곳은 마트, 시장, 온라인 중 어디예요?",
    "동네 헬스장·운동 시설 이용해 보신 분 후기 부탁드려요",
    "비 오는 날 하기 좋은 일 추천해 주세요",
    "어릴 적 살던 동네에서 기억나는 가게가 있나요?",
    "최근에 다녀온 여행지 중 좋았던 곳은?",
    "동네 병원·약국 중 친절했던 곳 있으세요?",
    "주말 아침은 보통 어떻게 보내세요?",
    "요즘 읽고 있는 책 있으세요?",
    "동네에 새로 생겼으면 하는 가게는?",
    "겨울철 난방비 아끼는 나만의 방법 있나요?",
    "오늘 하루 중 제일 좋았던 순간은?",
    "동네 분식집 떡볶이, 어디가 제일 맛있어요?",
    "이사 와서 처음 알게 된 동네 꿀팁 하나만요",
    "혼밥하기 좋은 식당 추천해 주세요",
    "아침은 챙겨 드시는 편이세요?",
    "요즘 빠져 있는 취미가 있나요?",
    "동네에서 노을 보기 좋은 곳 있으세요?",
    "분리수거하다 헷갈렸던 물건 있으세요?",
    "가족·친구와 가기 좋은 고깃집 추천 부탁드려요",
    "올겨울 꼭 먹어야 할 간식은 붕어빵? 호떡? 군고구마?",
    "동네 도서관 가 보셨어요? 어떤가요?",
    "나만 아는 동네 사진 명소 있나요?",
    "이번 달 가장 기대되는 일은?",
]

LOTTO_SOURCES = [
    "https://needzkok.com/data/lotto/draws.json",
    "https://raw.githubusercontent.com/90mkr/df-uridongne/main/web/data/lotto/draws.json",
]
FIRST_DAY = datetime(2002, 12, 7, tzinfo=KST).date()


def token(sa):
    from google.oauth2 import service_account
    import google.auth.transport.requests as gr
    cred = service_account.Credentials.from_service_account_info(sa, scopes=["https://www.googleapis.com/auth/datastore"])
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


def create(project, tok, doc_id, title, body):
    """글 하나 만들기 — 같은 문서 이름이 이미 있으면 False (두 번 안 올라감)."""
    fields = {
        "cid": "all", "area": "", "cat": "free", "t": title[:60], "b": body[:1000],
        "uid": UID, "name": NAME, "at": datetime.now(timezone.utc),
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


def question(now):
    day = (now.date() - FIRST_DAY).days
    q = QUESTIONS[day % len(QUESTIONS)]
    title = f"[오늘의 질문] {q}"
    body = (f"{q}\n\n"
            "가볍게 한 줄이라도 좋아요. 댓글로 편하게 남겨 주세요.")
    return f"helper_q_{now:%Y%m%d}", title, body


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
        "니즈콕 생활 도구 「로또」에서 우리 동네 1등 판매점도 볼 수 있어요.",
        "다들 당첨되셨나요? 댓글로 남겨 주세요.",
    ]
    return f"helper_lotto_{no}", title, "\n".join(lines)


def main():
    if not SA:
        print("FIREBASE_SA 가 없어 건너뜁니다.")
        return 0
    now = datetime.now(KST)
    mode = os.environ.get("MODE", "").strip() or ("lotto" if now.weekday() in (5, 6) and (now.hour >= 21 or now.hour < 12) else "question")
    item = question(now) if mode == "question" else lotto(now)
    if not item:
        return 0
    sa = json.loads(SA)
    create(sa["project_id"], token(sa), *item)
    return 0


if __name__ == "__main__":
    sys.exit(main())
