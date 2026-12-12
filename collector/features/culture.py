"""우리동네 문화 자료 모으기 (12-09 대표님 「우리동네 문화」 — 문화 방).

전국 자료를 받아 0.1도 칸으로 나눠 web/data/culture/<종류>/t/ 에 둔다 (collector/placetiles.py).
  library  전국도서관표준데이터              (20일마다)
  museum   전국박물관미술관정보표준데이터      (20일마다)
  movie    행정안전부 영화상영관 인허가 (영업 중) (20일마다)
  show     한국문화정보원 한눈에보는문화정보 — 오늘부터 두 달 안 공연·전시 (하루마다)
  class    전국평생학습강좌표준데이터 — 좌표가 없어 시군구별 파일 web/data/culture/class/s/<시도>_<시군구>.json (7일마다)
"""
import html
import json
import os
import re
import sys
from datetime import datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import placetiles as pt  # noqa: E402

A = "https://apis.data.go.kr/"


def _hours(x, *keys):
    return [pt.hhmm(x.get(k)) for k in keys]


def library():
    rows, total = pt.std("tn_pubr_public_lbrry_api")
    print(f"도서관: {total}곳")
    out = []
    for x in rows:
        ll = pt.latlng(x.get("latitude"), x.get("longitude"))
        n = pt.pick(x, "lbrryNm")
        if not ll or not n:
            continue
        seat, books = pt.num(x.get("seatCo")), pt.num(x.get("bookCo"))
        lon, days = pt.num(x.get("lonCo")), pt.num(x.get("lonDaycnt"))
        out.append({
            "id": f"{n}{ll[0]:.4f}", "n": n, "s": pt.pick(x, "lbrryType") or "도서관",
            "a": pt.pick(x, "rdnmadr", "lnmadr"), "tel": pt.pick(x, "phoneNumber"), "u": pt.pick(x, "homepageUrl"),
            "y": ll[0], "x": ll[1],
            "w": _hours(x, "weekdayOperOpenHhmm", "weekdayOperColseHhmm", "satOperOperOpenHhmm", "satOperCloseHhmm", "holidayOperOpenHhmm", "holidayCloseOpenHhmm"),
            "off": pt.pick(x, "closeDay"),
            "r": [r for r in [
                ["열람 좌석", f"{seat:,}석"] if seat else None,
                ["책", f"{books:,}권"] if books else None,
                ["대출", f"{lon}권 · {days}일" if lon and days else (f"{lon}권" if lon else "")] if lon else None,
                ["운영", pt.pick(x, "operInstitutionNm")] if pt.pick(x, "operInstitutionNm") else None,
            ] if r],
        })
    pt.save("culture/library", out, "공공데이터포털 전국도서관표준데이터", minimum=500, sample=rows[0] if rows else None)


def museum():
    rows, total = pt.std("tn_pubr_public_museum_artgr_info_api")
    print(f"박물관·미술관: {total}곳")
    out = []
    for x in rows:
        ll = pt.latlng(x.get("latitude"), x.get("longitude"))
        n = pt.pick(x, "fcltyNm")
        if not ll or not n:
            continue
        fee = [f"{k} {pt.pick(x, f)}" for k, f in (("어른", "adultChrge"), ("청소년", "yngbgsChrge"), ("어린이", "childChrge")) if pt.pick(x, f)]
        free = fee and all(re.sub(r"\D", "", v.split(" ", 1)[1]) in ("", "0") for v in fee)
        out.append({
            "id": f"{n}{ll[0]:.4f}", "n": n, "s": pt.pick(x, "fcltyType") or "박물관",
            "a": pt.pick(x, "rdnmadr", "lnmadr"), "tel": pt.pick(x, "operPhoneNumber", "phoneNumber"), "u": pt.pick(x, "homepageUrl"),
            "y": ll[0], "x": ll[1],
            "w": _hours(x, "weekdayOperOpenHhmm", "weekdayOperColseHhmm", "weekdayOperOpenHhmm", "weekdayOperColseHhmm", "holidayOperOpenHhmm", "holidayCloseOpenHhmm"),
            "off": pt.pick(x, "rstdeInfo"),
            "g": ["무료"] if free else [],
            "r": [r for r in [
                ["관람료", " · ".join(fee)] if fee else None,
                ["다른 요금", pt.pick(x, "etcChrgeInfo")] if pt.pick(x, "etcChrgeInfo") else None,
                ["소개", pt.pick(x, "fcltyIntrcn")[:200]] if pt.pick(x, "fcltyIntrcn") else None,
                ["가는 길", pt.pick(x, "trnsportInfo")[:160]] if pt.pick(x, "trnsportInfo") else None,
            ] if r],
        })
    pt.save("culture/museum", out, "공공데이터포털 전국박물관미술관정보표준데이터", minimum=300, sample=rows[0] if rows else None)


def _kakao_ll(addr, name=""):
    """좌표가 빠진 인허가 자료는 주소(없으면 이름)로 카카오에서 좌표를 찾음 (12-09 송도 극장들이 좌표 없이 빠지던 것)"""
    key = os.environ.get("KAKAO_REST_KEY", "").strip()
    if not key or not (addr or name):
        return None
    import urllib.parse
    import urllib.request
    for kind, q in (("address", addr), ("keyword", name)):
        if not q:
            continue
        try:
            req = urllib.request.Request(f"https://dapi.kakao.com/v2/local/search/{kind}.json?" + urllib.parse.urlencode({"query": q, "size": 1}), headers={"Authorization": f"KakaoAK {key}"})
            d = json.loads(urllib.request.urlopen(req, timeout=10).read().decode())
            if d.get("documents"):
                doc = d["documents"][0]
                return pt.latlng(float(doc["y"]), float(doc["x"]))
        except Exception:  # noqa: BLE001
            pass
    return None



def _movie_name(n):
    """「메가박스중앙(주) 송도지점 DOLBY」→「메가박스 송도」, 「CGV인천14 제9관[CGV아트하우스]」→「CGV인천14」"""
    b = re.sub(r"\[[^\]]*\]|\([^)]*\)|㈜|주식회사", " ", n)
    b = b.replace("메가박스중앙", "메가박스")
    b = re.sub(r"\s*(제?\s*\d+\s*관|\d+\s*층|IMAX관?|[A-Za-z]+관|특별관|DOLBY|돌비\S*|르?리클라이너|컴포트|부티크|스위트|4DX|SCREENX|MX)\s*", " ", b)
    b = re.sub(r"(\S+)지점", r"\1", b)
    b = re.sub(r"\s+", " ", b).strip()
    return b or n.strip()

def movie():
    rows, total = pt.call_all(A + "1741000/movie_theaters/info", {"returnType": "json"}, rows=100, limit=600)  # 한 번에 100건까지만 줌
    print(f"영화상영관 인허가: {total}건 · 받은 것 {len(rows)}건")
    by = {}
    nocrd = geo = 0
    for x in rows:
        st = pt.pick(x, "SALS_STTS_CD", "DTL_SALS_STTS_CD")
        nm = pt.pick(x, "SALS_STTS_NM", "DTL_SALS_STTS_NM")
        if st not in ("01", "1", "13") and "영업" not in nm:
            continue
        if "폐업" in nm or "휴업" in nm or pt.pick(x, "CLSBIZ_YMD"):
            continue
        n = pt.pick(x, "BPLC_NM")
        a = pt.pick(x, "ROAD_NM_ADDR", "LOTNO_ADDR")
        ll = None
        try:
            lat, lng = pt.tm5174_to_wgs(float(pt.pick(x, "CRD_INFO_X")), float(pt.pick(x, "CRD_INFO_Y")))
            ll = pt.latlng(lat, lng)
        except Exception:  # noqa: BLE001
            ll = None
        if not ll:
            nocrd += 1
            ll = _kakao_ll(a, n)
            if ll:
                geo += 1
        if not ll or not n:
            continue
        base = _movie_name(n)
        key = f"{ll[0]:.3f}|{ll[1]:.3f}"  # 같은 건물(약 100m) 안 여러 관·특별관은 한 극장으로 묶음
        o = by.get(key)
        if o:
            o["_k"] += 1
            if len(base) < len(o["n"]):
                o["n"] = base
            continue
        by[key] = {"id": key, "n": base, "s": "영화관", "a": a, "tel": pt.pick(x, "TELNO"), "y": ll[0], "x": ll[1], "_k": 1}
    print(f"  좌표 없던 것 {nocrd}건 중 주소로 찾은 것 {geo}건 · 극장 {len(by)}곳")
    out = []
    for o in by.values():
        k = o.pop("_k")
        if k > 1:
            o["r"] = [["상영관", f"{k}개 관"]]
        out.append(o)
    pt.save("culture/movie", out, "행정안전부 영화상영관 인허가 정보", minimum=150, sample=rows[0] if rows else None)


DETAIL = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "web", "data", "culture", "show", "detail.json")
DETAIL_MAX = 300  # 한 번 돌 때 새로 받는 상세 수 (하루 세 번 → 900, 공공데이터 하루 한도 안)


def _txt(v, n=0):
    """&lt; &middot; 같은 표시·HTML 태그를 걷어 낸 보통 글자 (12-12 대표님: 제목에 &lt;가 그대로 보임)"""
    t = str(v or "")
    t = re.sub(r"<br\s*/?>|</p>", "\n", t, flags=re.I)
    t = re.sub(r"</?[a-zA-Z][^<>]*>", "", t)  # 진짜 HTML 태그만 (풀기 전에 — 〈살아있는 척〉 같은 제목 꺾쇠는 남김)
    t = html.unescape(html.unescape(t))
    t = re.sub(r"[ \t\u00a0]+", " ", t)
    t = re.sub(r"\n\s*\n+", "\n", t).strip()
    if n and len(t) > n:
        t = t[:n].rsplit(" ", 1)[0] + "…"
    return t


def _https(u):
    return re.sub(r"^http://", "https://", u or "")


def _detail(seq):
    """한눈에보는문화정보 상세 — 관람료·소개·전화·누리집·주소·포스터"""
    try:
        items, _ = pt.call(A + "B553457/cultureinfo/detail2", {"seq": seq})
    except Exception as e:  # noqa: BLE001
        print("  상세 실패", seq, str(e)[:80])
        return None
    x = items[0] if items else {}
    return {
        "price": _txt(pt.pick(x, "price"), 120),
        "intro": _txt(pt.pick(x, "contents1"), 400),
        "tel": _txt(pt.pick(x, "phone"), 40),
        "u": html.unescape(pt.pick(x, "url", "placeUrl")),
        "addr": _txt(pt.pick(x, "placeAddr"), 80),
        "img": _https(pt.pick(x, "imgUrl")),
    }


def show():
    now = datetime.now(pt.KST)
    q = {"from": now.strftime("%Y%m%d"), "to": (now + timedelta(days=60)).strftime("%Y%m%d")}
    rows, total = pt.call_all(A + "B553457/cultureinfo/period2", q, rows=500, page_key="PageNo", rows_key="numOfrows", limit=60)
    print(f"공연·전시: {total}건")
    # 12-12 대표님 「누르면 내용이 없어 소개 의미가 없다」 → 상세(관람료·소개·전화·누리집·주소)를 붙임.
    # 상세는 잘 안 바뀌어 detail.json 에 모아 두고 새 공연·전시만 받는다.
    try:
        cache = json.load(open(DETAIL, encoding="utf-8"))
    except Exception:  # noqa: BLE001
        cache = {}
    fresh = 0
    out = []
    for x in rows:
        ll = pt.latlng(x.get("gpsY"), x.get("gpsX"))
        n = _txt(pt.pick(x, "title"))
        if not ll or not n:
            continue
        seq = pt.pick(x, "seq")
        if seq and seq not in cache and fresh < DETAIL_MAX:
            d = _detail(seq)
            if d is not None:
                cache[seq] = d
                fresh += 1
        d = cache.get(seq) or {}
        s, e = re.sub(r"\D", "", pt.pick(x, "startDate")), re.sub(r"\D", "", pt.pick(x, "endDate"))
        place = _txt(pt.pick(x, "place"))
        price = d.get("price", "")
        out.append({
            "id": seq or n, "n": n, "s": pt.pick(x, "realmName") or "공연",
            "a": d.get("addr") or place, "y": ll[0], "x": ll[1],
            "d": [s[:8], e[:8]], "img": d.get("img") or _https(pt.pick(x, "thumbnail")),
            "tel": d.get("tel", ""), "u": html.unescape(d.get("u", "")),
            "g": ["무료"] if re.search(r"무료", price) and not re.search(r"\d{3,}", price) else [],
            "r": [r for r in [
                ["장소", place] if place and d.get("addr") else None,
                ["관람료", price] if price else None,
                ["소개", d["intro"]] if d.get("intro") else None,
            ] if r],
        })
    live = {pt.pick(x, "seq") for x in rows}
    cache = {k: v for k, v in cache.items() if k in live}
    os.makedirs(os.path.dirname(DETAIL), exist_ok=True)
    json.dump(cache, open(DETAIL, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print(f"  상세: 새로 {fresh}건 · 모아 둔 것 {len(cache)}건")
    pt.save("culture/show", out, "한국문화정보원 한눈에보는문화정보", minimum=30, sample=rows[0] if rows else None)


# 시·도 이름 → 짧은 이름 (카카오 주소 앞머리와 같게)
SIDO = {"서울특별시": "서울", "부산광역시": "부산", "대구광역시": "대구", "인천광역시": "인천", "광주광역시": "광주", "대전광역시": "대전",
        "울산광역시": "울산", "세종특별자치시": "세종", "경기도": "경기", "강원도": "강원", "강원특별자치도": "강원", "충청북도": "충북",
        "충청남도": "충남", "전라북도": "전북", "전북특별자치도": "전북", "전라남도": "전남", "경상북도": "경북", "경상남도": "경남",
        "제주특별자치도": "제주"}


def sgg_key(addr):
    w = (addr or "").split()
    if len(w) < 2:
        return ""
    s = SIDO.get(w[0], w[0][:2])
    return f"{s}_{w[1]}" if s != "세종" else "세종_세종"


def lecture():
    rows, total = pt.std("tn_pubr_public_lftm_lrn_lctre_api")
    print(f"평생학습 강좌: {total}건")
    today = datetime.now(pt.KST).strftime("%Y%m%d")
    by = {}
    for x in rows:
        n = pt.pick(x, "lctreNm")
        end = re.sub(r"\D", "", pt.pick(x, "edcEndDay", "edcEndDate"))[:8]
        if not n or (end and end < today):
            continue
        a = pt.pick(x, "edcRdnmadr", "rdnmadr", "edcLnmadr")
        k = sgg_key(a)
        if not k:
            continue
        rs, re_ = re.sub(r"\D", "", pt.pick(x, "rceptStartDate"))[:8], re.sub(r"\D", "", pt.pick(x, "rceptEndDate"))[:8]
        by.setdefault(k, []).append({
            "n": n, "org": pt.pick(x, "operInstitutionNm"), "place": pt.pick(x, "edcPlace"), "a": a,
            "tel": pt.pick(x, "operPhoneNumber"), "u": pt.pick(x, "homepageUrl"),
            "d": [re.sub(r"\D", "", pt.pick(x, "edcStartDay", "edcStartDate"))[:8], end],
            "t": f"{pt.hhmm(x.get('edcStartTime'))}~{pt.hhmm(x.get('edcColseTime'))}".strip("~"),
            "day": pt.pick(x, "operDay"), "who": pt.pick(x, "edcTrgetType"), "how": pt.pick(x, "edcMthType"),
            "fee": pt.pick(x, "lctreCost"), "cap": pt.pick(x, "psncpa"), "rc": [rs, re_], "rm": pt.pick(x, "rceptMthType"),
        })
    count = sum(len(v) for v in by.values())
    folder = os.path.join(pt.DATA, "culture", "class")
    if count < 300:
        pt.fail("culture/class", f"{count}건만 받아짐", rows[0] if rows else None)
        return
    import shutil
    tmp = os.path.join(folder, "_s")
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for k, v in by.items():
        v.sort(key=lambda o: (o["rc"][1] or "99999999", o["d"][0] or ""))
        json.dump({"k": k, "p": v[:600]}, open(os.path.join(tmp, f"{k}.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    final = os.path.join(folder, "s")
    shutil.rmtree(final, ignore_errors=True)
    os.replace(tmp, final)
    json.dump({"updated": datetime.now(pt.KST).isoformat(timespec="minutes"), "count": count, "areas": len(by),
               "source": "공공데이터포털 전국평생학습강좌표준데이터", "sample": rows[0] if rows else None},
              open(os.path.join(folder, "meta.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"평생학습 강좌: {count}건 · 시군구 {len(by)}곳 저장")


if __name__ == "__main__":
    pt.run("culture/library", 20, library)
    pt.run("culture/museum", 20, museum)
    pt.run("culture/movie", 20, movie)
    pt.run("culture/show", 0.25, show)  # 12-12: 하루 세 번 — 상세를 300건씩 나눠 받아 하루 안에 다 채움
    pt.run("culture/class", 7, lecture)
