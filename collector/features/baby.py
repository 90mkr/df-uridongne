"""우리 동네 육아 자료 모으기 (12-09 — 육아 방).

  play  행정안전부 전국어린이놀이시설정보 (운영 중인 곳만) → web/data/baby/play/t/  (14일마다)
소아과·밤 진료는 앱이 화면을 열 때 바로 부른다 (심평원 병원정보 + 국립중앙의료원 진료시간).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import placetiles as pt  # noqa: E402

A = "https://apis.data.go.kr/"

# 설치 장소 → 짧은 말
PLACE = {"주택단지": "아파트", "도시공원": "공원", "어린이집": "어린이집", "유치원": "유치원", "초등학교": "학교", "식품접객업소": "식당", "대규모점포": "쇼핑몰", "놀이제공영업소": "키즈카페"}


def play():
    rows, total = pt.call_all(A + "1741000/pfc3/getPfctInfo3", {}, rows=1000, page_key="pageIndex", rows_key="recordCountPerPage", limit=200)
    print(f"어린이놀이시설: {total}곳 (받은 것 {len(rows)})")
    out = []
    for x in rows:
        if pt.pick(x, "operYnCdNm") not in ("", "운영"):
            continue
        ll = pt.latlng(x.get("latCrtsVl"), x.get("lotCrtsVl"))
        n = pt.pick(x, "pfctNm")
        if not ll or not n:
            continue
        inout = pt.pick(x, "idrodrCdNm")  # 실내·실외
        place = pt.pick(x, "instlPlaceCdNm")
        g = [v for v in (inout, PLACE.get(place, ""), "공공" if pt.pick(x, "prvtPblcYnCdNm") == "공공" else "") if v]
        out.append({
            "id": pt.pick(x, "pfctSn") or n, "n": n, "s": place or "놀이터",
            "a": (pt.pick(x, "ronaAddr", "lotnoAddr") + " " + pt.pick(x, "ronaDaddr", "lotnoDaddr")).strip(),
            "y": ll[0], "x": ll[1], "g": g,
            "r": [r for r in [["설치", pt.ymd(x.get("instlYmd"))], ["관리", pt.pick(x, "dutyCdNm")]] if r[1]],
        })
    pt.save("baby/play", out, "행정안전부 전국어린이놀이시설정보", minimum=5000, sample=rows[0] if rows else None)


if __name__ == "__main__":
    pt.run("baby/play", 14, play)
