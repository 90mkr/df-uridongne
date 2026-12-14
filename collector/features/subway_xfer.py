"""전국 도시철도 환승역 「갈아타는 길」 (철도산업정보센터 KRIC 「역사별 환승정보」, 대표님 12-14 발급)

  · API  convenientInfo / stationTransferInfo  (도시·광역철도만, 일반역·KTX 제외)
  · 사용기간 2026.12.14 ~ 2027.12.14  → requests/keys-1206-열쇠-만료-지킴이.md 표에 적어 둠
  · 열쇠는 깃허브 비밀에만: KRIC_XFER_KEY 가 있으면 그것, 없으면 KRIC_KEY (레일포털은 보통 한 계정 한 열쇠에 권한만 더해 줌)
  · 역 코드표(운영기관·선·역 코드)는 subway_kric.py 와 같은 레일포털 자료실 엑셀
  · 이름이 같은 역이 두 선 이상에 있으면 환승역으로 보고, 그 역의 선마다 한 번씩 물어봄 (주 1회)

  시험:  XFER_PROBE=1  → 환승역 3곳만 물어보고 받은 그대로를 찍음 (항목 이름 확인용)

저장 파일  web/data/subway/xfer.json
  {"updated", "src", "n", "st": {"신도림": [{"op": "S1", "ln": "2", "cd": "234", "rows": [{…받은 항목 그대로(빈칸 뺌)…}]}]}}
  → 앱 경로 안내(route.dart · last_train.dart)의 「갈아타기 5분 고정」을 실제 걷는 거리·시간으로 바꿀 때 씀
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402

KEY = (os.environ.get("KRIC_XFER_KEY") or os.environ.get("KRIC_KEY") or "").strip()
PROBE = bool(os.environ.get("XFER_PROBE"))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "web", "data", "subway", "xfer.json")
CODE_URL = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"  # subway_kric.py 와 같은 판
API = "https://openapi.kric.go.kr/openapi/convenientInfo/stationTransferInfo"
KST = timezone(timedelta(hours=9))


def get(url, timeout=40):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (needskok collector)"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def ask(op, ln, cd):
    q = urllib.parse.urlencode({"serviceKey": KEY, "format": "json", "railOprIsttCd": op, "lnCd": ln, "stinCd": cd})
    raw = get(f"{API}?{q}").decode("utf-8", "replace")
    try:
        d = json.loads(raw)
    except ValueError:
        return None, raw[:300]
    if not isinstance(d, dict):
        return None, raw[:300]
    head = d.get("header") or {}
    body = d.get("body")
    if isinstance(body, dict):
        body = body.get("items") or body.get("item") or [body]
    return (body if isinstance(body, list) else []), (head.get("resultMsg") or head.get("resultCode") or "")


def main():
    if not KEY:
        print("KRIC 열쇠 없음 — 건너뜀")
        return
    rows = next(iter(sheets(get(CODE_URL, 60)).values()))
    ix = {h: i for i, h in enumerate(rows[0])}
    by_name = {}
    for r in rows[1:]:
        try:
            op, ln, cd, nm = (r[ix[k]] for k in ("RAIL_OPR_ISTT_CD", "LN_CD", "STIN_CD", "STIN_NM"))
        except (IndexError, KeyError):
            continue
        nm = (nm or "").strip()
        if op and ln and cd and nm:
            by_name.setdefault(nm, set()).add((op, ln, cd))
    xfer = {n: sorted(v) for n, v in by_name.items() if len({(o, l) for o, l, _ in v}) >= 2}
    print(f"  역 코드표: 역 이름 {len(by_name)}곳 · 환승역 {len(xfer)}곳")
    if PROBE:
        for nm in [n for n in ("신도림", "부평", "서면") if n in xfer][:3] or list(xfer)[:3]:
            for op, ln, cd in xfer[nm]:
                body, msg = ask(op, ln, cd)
                print(f"== {nm} {op}/{ln}/{cd}  {msg}")
                print(json.dumps((body or [])[:6], ensure_ascii=False, indent=1)[:3000])
                time.sleep(0.3)
        return
    out, fail, empty = {}, 0, 0
    for nm, lst in sorted(xfer.items()):
        for op, ln, cd in lst:
            try:
                body, msg = ask(op, ln, cd)
            except Exception as e:  # noqa: BLE001
                fail += 1
                print("  !! 못 받음", nm, op, ln, repr(e)[:80])
                if fail >= 20 and not out:
                    print("== 계속 막힘 — 열쇠·권한 확인 필요. 기존 파일 그대로")
                    return
                continue
            if body is None:
                fail += 1
                print("  !! 이상한 응답", nm, op, ln, msg)
                continue
            if not body:
                empty += 1
                continue
            rows_ = [{k: v for k, v in b.items() if v not in (None, "", " ")} for b in body if isinstance(b, dict)]
            out.setdefault(nm, []).append({"op": op, "ln": ln, "cd": cd, "rows": rows_})
            time.sleep(0.15)
    print(f"== 환승 길: {len(out)}곳 받음 · 빈 응답 {empty} · 실패 {fail}")
    if len(out) < 30:
        print("== 너무 적어 기존 파일 그대로")
        return
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"updated": datetime.now(KST).strftime("%Y-%m-%d %H:%M"), "src": "철도산업정보센터 역사별 환승정보",
                   "n": len(out), "st": out}, f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main()
