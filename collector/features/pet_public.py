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
import math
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


# 동물장묘업 좌표 EPSG:5174(베셀 중부원점, 보정 없음) → WGS84 위경도 (pyproj 와 10m 안쪽 차이)
def tm5174_to_wgs(x, y):
    a=6377397.155; f=1/299.1528128; e2=2*f-f*f; ep2=e2/(1-e2)
    lat0=math.radians(38); lon0=math.radians(127.0028902777778); k0=1; FE=200000; FN=500000
    def M(phi):
        return a*((1-e2/4-3*e2**2/64-5*e2**3/256)*phi-(3*e2/8+3*e2**2/32+45*e2**3/1024)*math.sin(2*phi)+(15*e2**2/256+45*e2**3/1024)*math.sin(4*phi)-(35*e2**3/3072)*math.sin(6*phi))
    m=M(lat0)+(y-FN)/k0
    mu=m/(a*(1-e2/4-3*e2**2/64-5*e2**3/256)); e1=(1-math.sqrt(1-e2))/(1+math.sqrt(1-e2))
    p1=mu+(3*e1/2-27*e1**3/32)*math.sin(2*mu)+(21*e1**2/16-55*e1**4/32)*math.sin(4*mu)+(151*e1**3/96)*math.sin(6*mu)+(1097*e1**4/512)*math.sin(8*mu)
    C1=ep2*math.cos(p1)**2; T1=math.tan(p1)**2; N1=a/math.sqrt(1-e2*math.sin(p1)**2); R1=a*(1-e2)/(1-e2*math.sin(p1)**2)**1.5; D=(x-FE)/(N1*k0)
    lat=p1-(N1*math.tan(p1)/R1)*(D*D/2-(5+3*T1+10*C1-4*C1*C1-9*ep2)*D**4/24+(61+90*T1+298*C1+45*T1*T1-252*ep2-3*C1*C1)*D**6/720)
    lon=lon0+(D-(1+2*T1+C1)*D**3/6+(5-2*C1+28*T1-3*C1*C1+8*ep2+24*T1*T1)*D**5/120)/math.cos(p1)
    # Bessel geodetic -> ECEF -> +towgs84 -> WGS84 geodetic
    N=a/math.sqrt(1-e2*math.sin(lat)**2)
    X=N*math.cos(lat)*math.cos(lon); Y=N*math.cos(lat)*math.sin(lon); Z=N*(1-e2)*math.sin(lat)
    X+=-146.43; Y+=507.89; Z+=681.46
    a2=6378137.0; f2=1/298.257223563; e22=2*f2-f2*f2
    lon2=math.atan2(Y,X); p=math.hypot(X,Y); lat2=math.atan2(Z,p*(1-e22))
    for _ in range(6):
        N2=a2/math.sqrt(1-e22*math.sin(lat2)**2); lat2=math.atan2(Z+e22*N2*math.sin(lat2),p)
    return math.degrees(lat2), math.degrees(lon2)


def vworld(addr, kind):
    vkey = os.environ.get("VWORLD_KEY", "").strip()
    if not vkey:
        return None
    addr = re.sub(r"\s*\(.*?\)|,.*$", "", addr).strip()
    q = {"service": "address", "request": "getcoord", "version": "2.0", "crs": "epsg:4326", "address": addr, "format": "json", "type": kind, "key": vkey}
    try:
        with urllib.request.urlopen("https://api.vworld.kr/req/address?" + urllib.parse.urlencode(q), timeout=20) as r:
            pt = json.loads(r.read().decode())["response"]["result"]["point"]
        return round(float(pt["y"]), 6), round(float(pt["x"]), 6)
    except Exception:  # noqa: BLE001
        return None


def funeral():
    """행정안전부 동물장묘업 (1741000/animal_cremation/info) → funeral.json — 영업 중인 곳만, 좌표 EPSG:5174 → 위경도"""
    rows, page = [], 1
    while page < 30:
        q = urllib.parse.urlencode(dict(serviceKey=KEY, pageNo=page, numOfRows=100, returnType="json"))
        d = None
        for _ in range(4):
            try:
                with urllib.request.urlopen(f"https://apis.data.go.kr/1741000/animal_cremation/info?{q}", timeout=90) as r:
                    d = json.loads(r.read().decode("utf-8", "replace"))
                break
            except Exception as e:  # noqa: BLE001
                print("  장묘업 다시", repr(e)[:80])
        if not d:
            break
        body = (d.get("response") or {}).get("body") or {}
        items = body.get("items") or {}
        it = items.get("item") if isinstance(items, dict) else items
        if isinstance(it, dict):
            it = [it]
        if not it:
            break
        rows += it
        if page == 1:
            print("  장묘업 칸:", sorted(it[0].keys()))
        if len(rows) >= int(body.get("totalCount") or 0):
            break
        page += 1
    def pick(x, *names):
        for n in names:
            v = x.get(n)
            if v not in (None, ""):
                return str(v).strip()
        return ""
    out = []
    from collections import Counter
    print("  상태:", Counter(pick(x, "SALS_STTS_NM") for x in rows).most_common(5), "브이월드 열쇠", len(os.environ.get("VWORLD_KEY", "")))
    for x in rows:
        st = pick(x, "SALS_STTS_NM", "DTL_SALS_STTS_NM")
        if st and "영업" not in st and "정상" not in st:
            continue
        try:
            lat, lng = tm5174_to_wgs(float(pick(x, "CRD_INFO_X")), float(pick(x, "CRD_INFO_Y")))
        except Exception:  # noqa: BLE001
            continue
        if not (33 < lat < 39 and 124 < lng < 132):
            continue
        out.append({"name": pick(x, "BPLC_NM"), "addr": pick(x, "ROAD_NM_ADDR", "LOTNO_ADDR"), "tel": pick(x, "TELNO"),
                    "y": round(lat, 6), "x": round(lng, 6), "kind": pick(x, "DTL_TASK_SE_NM", "BZSTAT_SE_NM", "UPTAE_NM")})
    print(f"== 장례식장: {len(rows)}건 중 영업 {len(out)}곳")
    if out:
        os.makedirs(OUT, exist_ok=True)
        with open(os.path.join(OUT, "funeral.json"), "w", encoding="utf-8") as f:
            json.dump({"updated": (dt.datetime.utcnow() + dt.timedelta(hours=9)).strftime("%Y-%m-%d %H:%M"), "items": out}, f, ensure_ascii=False, separators=(",", ":"))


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
    try:
        funeral()
    except Exception as e:  # noqa: BLE001
        print("!! 장례식장 실패", repr(e)[:200])
