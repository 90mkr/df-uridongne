"""전국 도시철도 노선·역 순서 (철도산업정보센터 KRIC 「도시철도 전체노선정보」, 대표님 12-01)

  · 역 코드 기준표: 레일포털 자료실 「운영기관_역사_코드정보_2026.11.01.xlsx」 (운영기관·선 코드·역 코드·역 이름)
  · 그 표의 선 코드마다 subwayRouteInfo 로 상행→하행 역 순서를 받는다 (권역 01 수도권 · 02 부산 · 03 대구 · 04 광주 · 05 대전)
  · 열쇠는 깃허브 비밀(KRIC_KEY)에만 — 앱·코드에 넣지 않는다. 앱은 여기서 만든 저장본만 읽는다 (KRIC 호출은 하루 한 번, 선 수만큼)

저장 파일  web/data/subway/kric_routes.json
  {"updated", "src", "regions": {"01": [{"ln": "2", "name": "2호선", "op": "S1", "routes": [{"cd": "2", "name": "2호선", "st": ["시청", …]}]}]}}
"""
import json
import os
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402

KEY = os.environ.get("KRIC_KEY", "").strip()
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway", "kric_routes.json")
CODE_URL = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"  # 2026.11.01 판 (새 판이 올라오면 id 바꿈)
API = "https://openapi.kric.go.kr/openapi/trainUseInfo/subwayRouteInfo"
KST = timezone(timedelta(hours=9))
# 운영기관 → 먼저 물어볼 권역 (모르면 01부터 차례로)
FIRST = {"BS": "02", "BG": "02", "DG": "03", "GJ": "04", "DJ": "05"}


def get(url, timeout=40):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (needskok collector)"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def route_info(region, ln):
    q = urllib.parse.urlencode({"serviceKey": KEY, "format": "json", "mreaWideCd": region, "lnCd": ln})
    try:
        d = json.loads(get(f"{API}?{q}").decode("utf-8", "replace"))
    except Exception as e:  # noqa: BLE001
        print("  !! 못 받음", region, ln, repr(e)[:80])
        return None
    return d.get("body") or []


def main():
    if not KEY:
        print("KRIC_KEY 없음 — 건너뜀")
        return
    rows = next(iter(sheets(get(CODE_URL, 60)).values()))
    head = rows[0]
    ix = {h: i for i, h in enumerate(head)}
    lines = {}
    for r in rows[1:]:
        try:
            op, ln, lnm = r[ix["RAIL_OPR_ISTT_CD"]], r[ix["LN_CD"]], r[ix["LN_NM"]]
        except (IndexError, KeyError):
            continue
        if ln:
            lines.setdefault((op, ln), lnm)
    print(f"  역 코드표: 역 {len(rows) - 1}곳 · 선 {len(lines)}개")
    out, seen = {}, set()
    for (op, ln), lnm in sorted(lines.items()):
        order = [FIRST.get(op, "01")] + [x for x in ("01", "02", "03", "04", "05") if x != FIRST.get(op, "01")]
        for reg in order:
            body = route_info(reg, ln)
            if body is None:
                break
            body = [b for b in body if b.get("railOprIsttCd") == op] or body
            if not body:
                continue
            key = (reg, ln, op)
            if key in seen:
                break
            seen.add(key)
            routes = {}
            for b in body:
                routes.setdefault(b.get("routCd") or ln, {"cd": b.get("routCd") or ln, "name": b.get("routNm") or lnm, "st": []})["st"].append(
                    (int(b.get("stinConsOrdr") or 0), (b.get("stinNm") or "").strip()))
            rl = []
            for v in routes.values():
                v["st"] = [n for _, n in sorted(v["st"]) if n]
                rl.append(v)
            out.setdefault(reg, []).append({"ln": ln, "name": lnm, "op": op, "routes": rl})
            break
    n = sum(len(v) for v in out.values())
    if n < 20:
        print(f"== KRIC 노선: {n}개뿐 — 기존 파일 그대로")
        return
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"updated": datetime.now(KST).strftime("%Y-%m-%d %H:%M"), "src": "철도산업정보센터 도시철도 전체노선정보",
                   "regions": out}, f, ensure_ascii=False, separators=(",", ":"))
    print("== KRIC 노선:", {k: len(v) for k, v in out.items()})


if __name__ == "__main__":
    main()
