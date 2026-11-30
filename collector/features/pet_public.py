"""우리 동네 실종·구조 동물 (본부가 대신 연결, 대표님 11-30 「자료를 준비하고 있어요」만 나옴)

농림축산검역본부 국가동물보호정보시스템 (공공데이터포털, 11-30 승인)
  · 구조동물  1543061/abandonmentPublicService_v2/abandonmentPublic_v2  — 보호 중인 아이 (최근 14일 공고)
  · 분실동물  1543061/lossInfoService/lossInfo                          — 잃어버린 아이 (최근 30일)
→ web/data/pet/lost.json  (앱 lib/features/pet/lost.dart 가 읽는 모양)
  {"updated", "items": [{"t":"lost"|"found","kind","breed","color","sex","age","date","place","sido","gu","care","tel","img","notice"}]}

개인정보: 분실 신고자 이름·휴대전화·상세주소는 저장하지 않는다. 대신 그 구청(orgNm) 이름을 보여 주고,
  앱에서는 국가동물보호정보시스템 원문으로 가서 연락하게 한다.
"""
import datetime as dt
import json
import os
import re
import urllib.parse
import urllib.request

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "web", "data", "pet")
BASE = "https://apis.data.go.kr/1543061/"
SEX = {"M": "수컷", "F": "암컷", "Q": ""}


def get(path, params):
    q = urllib.parse.urlencode(dict(serviceKey=KEY, _type="json", **params))
    for _ in range(3):
        try:
            with urllib.request.urlopen(BASE + path + "?" + q, timeout=60) as r:
                d = json.loads(r.read().decode("utf-8", "replace"))
            body = (d.get("response") or {}).get("body") or {}
            items = body.get("items") or {}
            it = items.get("item") if isinstance(items, dict) else items
            if isinstance(it, dict):
                it = [it]
            return it or [], int(body.get("totalCount") or 0)
        except Exception as e:  # noqa: BLE001
            err = e
    print("  !! 못 받음", path, repr(err)[:150])
    return None, 0


def all_pages(path, params, cap=40):
    out, page = [], 1
    while page <= cap:
        items, total = get(path, dict(pageNo=page, numOfRows=1000, **params))
        if not items:
            break
        out += items
        if len(out) >= total:
            break
        page += 1
    return out


def sido_gu(org):
    w = (org or "").split()
    return (w[0] if w else ""), (w[1] if len(w) > 1 else "")


def ymd(s):
    s = re.sub(r"\D", "", s or "")[:8]
    return f"{s[:4]}.{s[4:6]}.{s[6:8]}" if len(s) == 8 else ""


def img(u):
    return (u or "").strip()


def main():
    if not KEY:
        print("DATA_GO_KR_KEY 없음 — 건너뜀")
        return
    today = dt.datetime.utcnow() + dt.timedelta(hours=9)
    items = []
    # 구조 (보호 중)
    found = all_pages("abandonmentPublicService_v2/abandonmentPublic_v2",
                      dict(bgnde=(today - dt.timedelta(days=14)).strftime("%Y%m%d"), endde=today.strftime("%Y%m%d"), state="protect"))
    for x in found:
        sido, gu = sido_gu(x.get("orgNm") or x.get("careAddr", ""))
        items.append({
            "t": "found",
            "kind": x.get("upKindNm", ""), "breed": x.get("kindNm", ""), "color": x.get("colorCd", ""),
            "sex": SEX.get(x.get("sexCd", ""), ""), "age": re.sub(r"\(년생\)", "년생", x.get("age", "")),
            "date": ymd(x.get("happenDt")), "place": x.get("happenPlace", ""), "sido": sido, "gu": gu,
            "care": x.get("careNm", ""), "tel": x.get("careTel", ""), "img": img(x.get("popfile1")),
            "notice": x.get("noticeNo", ""),
        })
    # 분실 (신고자 개인정보는 빼고)
    lost = all_pages("lossInfoService/lossInfo",
                     dict(bgnde=(today - dt.timedelta(days=30)).strftime("%Y%m%d"), endde=today.strftime("%Y%m%d")))
    for x in lost:
        sido, gu = sido_gu(x.get("orgNm") or x.get("happenAddr", ""))
        addr = x.get("happenAddr", "")
        area = re.search(r"\(([^,)]+)", addr)  # 「(홍은동, …)」 → 홍은동 (번지·호수는 뺌)
        place = " ".join(p for p in [gu, area.group(1) if area else "", x.get("happenPlace", "")] if p)
        items.append({
            "t": "lost",
            "kind": "", "breed": x.get("kindCd", ""), "color": x.get("colorCd", ""),
            "sex": SEX.get(x.get("sexCd", ""), ""), "age": x.get("age", ""),
            "date": ymd(x.get("happenDt")), "place": place, "sido": sido, "gu": gu,
            "care": f"{x.get('orgNm', '')} 신고".strip(), "tel": "", "img": img(x.get("popfile")),
            "notice": (x.get("specialMark") or "")[:80],
        })
    if not items:
        print("== 실종·구조: 받은 것 없음 — 기존 파일 그대로")
        return
    items.sort(key=lambda r: r["date"], reverse=True)
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "lost.json"), "w", encoding="utf-8") as f:
        json.dump({"updated": today.strftime("%Y-%m-%d %H:%M"), "items": items}, f, ensure_ascii=False, separators=(",", ":"))
    print(f"== 실종·구조: 보호 중 {len(found):,} · 실종 {len(lost):,}")


if __name__ == "__main__":
    main()
