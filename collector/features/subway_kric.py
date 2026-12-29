"""전국 도시철도 노선·역 순서 (철도산업정보센터 KRIC 「도시철도 전체노선정보」, 대표님 12-01)

  · 역 코드 기준표: 레일포털 자료실 「운영기관_역사_코드정보_2026.11.01.xlsx」 (운영기관·선 코드·역 코드·역 이름)
  · 그 표의 선 코드마다 subwayRouteInfo 로 상행→하행 역 순서를 받는다 (권역 01 수도권 · 02 부산 · 03 대구 · 04 광주 · 05 대전)
  · 열쇠는 깃허브 비밀(KRIC_KEY)에만 — 앱·코드에 넣지 않는다. 앱은 여기서 만든 저장본만 읽는다 (KRIC 호출은 하루 한 번, 선 수만큼)

저장 파일  web/data/subway/kric_routes.json
  {"updated", "src", "regions": {"01": [{"ln": "2", "name": "2호선", "op": "S1", "routes": [{"cd": "2", "name": "2호선", "st": ["시청", …]}]}]}}
"""
import json
import math
import os
import re
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from xlsx_mini import sheets  # noqa: E402
import subway_trips  # noqa: E402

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


# ---------------- 뒤섞인 역 순서 바로잡기 (대표님 12-06 「노선도가 이상하게 나옴」) ----------------
# KRIC 가 주는 순서는 역 코드 순이라, 갈래가 있는 노선은 두 갈래 역이 번갈아 섞여 온다.
#   예) 1호선(코레일) 구로→가산디지털단지→구일→개봉→독산… (경부선·경인선이 번갈아)
#       5호선 강동→길동→둔촌동→…→명일→방이→고덕→오금 (마천·하남 갈래가 번갈아)
#       2호선 신정지선·성수지선 역이 본선 사이에 끼어 있음
#   → 그대로 이으면 화면 가득 지그재그 선이 그어짐.
# 바로잡기: 같은 선 코드 역들을 실제 위치(lines_<권역>.json)로 가장 짧게 잇는 나무(MST)를 만들고,
#   도는 노선(2호선)은 끊긴 끝 둘을 다시 이은 뒤, 갈래마다 한 줄씩(routes) 나눠 저장한다.
#   순서가 멀쩡한 노선(이어 그린 길이가 최단 연결의 1.25배 이하)은 손대지 않는다.
_REG_FILE = {"01": "capital", "02": "busan", "03": "daegu", "04": "gwangju", "05": "daejeon"}


def _nm(s):
    n = re.sub(r"\(.*?\)", "", s).replace(" ", "").strip()
    if len(n) > 2 and n.endswith("역"):
        n = n[:-1]
    return n


def _km(a, b):
    c = math.cos(math.radians((a[0] + b[0]) / 2))
    return math.hypot((a[0] - b[0]) * 111.0, (a[1] - b[1]) * 111.0 * c)


def _mst(names, pos):
    names = list(names)
    if len(names) < 2:
        return []
    inn, best, edges = {names[0]}, {}, []
    for n in names[1:]:
        best[n] = (_km(pos[names[0]], pos[n]), names[0])
    while best:
        n = min(best, key=lambda k: best[k][0])
        d, f = best.pop(n)
        edges.append((f, n, d))
        inn.add(n)
        for m in best:
            dd = _km(pos[n], pos[m])
            if dd < best[m][0]:
                best[m] = (dd, n)
    return edges


def _chains(adj):
    """나무(+고리 하나)를 갈래별 줄로 나눔 — 갈림역은 양쪽 줄에 다 들어감"""
    used, out = set(), []
    def walk(a, b):
        line = [a, b]
        used.add(frozenset((a, b)))
        while len(adj[b]) == 2:
            nx = [x for x in adj[b] if frozenset((b, x)) not in used]
            if not nx:
                break
            a, b = b, nx[0]
            used.add(frozenset((a, b)))
            line.append(b)
        return line
    starts = sorted([n for n in adj if len(adj[n]) != 2], key=lambda n: len(adj[n]))
    for s in starts:
        for x in sorted(adj[s]):
            if frozenset((s, x)) not in used:
                out.append(walk(s, x))
    for s in sorted(adj):  # 갈래 없는 고리만 남은 경우
        for x in sorted(adj[s]):
            if frozenset((s, x)) not in used:
                out.append(walk(s, x))
    out.sort(key=len, reverse=True)
    return out

# 갈래가 있는 노선은 손으로 확인한 갈래표를 먼저 쓴다 (최단 연결만으로는 구로·성수 갈림이 틀릴 수 있음)
_SPLIT = {"01": {
    "1": ["연천,전곡,청산,소요산,동두천,보산,동두천중앙,지행,덕정,덕계,양주,녹양,가능,의정부,회룡,망월사,도봉산,도봉,방학,창동,녹천,월계,광운대,석계,신이문,외대앞,회기,"
          "청량리,제기동,신설동,동묘앞,동대문,종로5가,종로3가,종각,시청,서울,남영,용산,노량진,대방,신길,영등포,신도림,구로",
          "구로,구일,개봉,오류동,온수,역곡,소사,부천,중동,송내,부개,부평,백운,동암,간석,주안,도화,제물포,도원,동인천,인천",
          "구로,가산디지털단지,독산,금천구청,석수,관악,안양,명학,금정,군포,당정,의왕,성균관대,화서,수원,세류,병점,세마,오산대,오산,진위,송탄,서정리,"
          "평택지제,평택,성환,직산,두정,천안,봉명,쌍용,아산,탕정,배방,온양온천,신창",
          "금천구청,광명", "병점,서동탄"],
    "2": ["시청,을지로입구,을지로3가,을지로4가,동대문역사문화공원,신당,상왕십리,왕십리,한양대,뚝섬,성수,건대입구,구의,강변,잠실나루,잠실,잠실새내,종합운동장,"
          "삼성,선릉,역삼,강남,교대,서초,방배,사당,낙성대,서울대입구,봉천,신림,신대방,구로디지털단지,대림,신도림,문래,영등포구청,당산,합정,홍대입구,신촌,이대,아현,충정로,시청",
          "성수,용답,신답,용두,신설동", "신도림,도림천,양천구청,신정네거리,까치산"],
    "5": ["방화,개화산,김포공항,송정,마곡,발산,우장산,화곡,까치산,신정,목동,오목교,양평,영등포구청,영등포시장,신길,여의도,여의나루,마포,공덕,애오개,충정로,"
          "서대문,광화문,종로3가,을지로4가,동대문역사문화공원,청구,신금호,행당,왕십리,마장,답십리,장한평,군자,아차산,광나루,천호,강동",
          "강동,길동,굽은다리,명일,고덕,상일동,강일,미사,하남풍산,하남시청,하남검단산",
          "강동,둔촌동,올림픽공원,방이,오금,개롱,거여,마천"],
}}


def _link_ends(reg, code, lns, pos):
    """운영사마다 나뉜 같은 선(4호선 서울교통공사·코레일, 7호선, 8호선 별내선 등)의 끝역끼리 이어 줌 — 끊겨 보이지 않게"""
    rs = [r for ln in lns for r in ln["routes"] if len(r["st"]) >= 2]
    if len(rs) < 2:
        return
    for r in rs:
        for at in (0, -1):
            e = _nm(r["st"][at])
            if e not in pos or any(e in [_nm(n) for n in o["st"]] for o in rs if o is not r):
                continue
            best = None
            for o in rs:
                if o is r:
                    continue
                for t in (o["st"][0], o["st"][-1]):
                    t2 = _nm(t)
                    if t2 in pos and t2 not in [_nm(n) for n in r["st"]]:
                        d = _km(pos[e], pos[t2])
                        if d < 3.5 and (best is None or d < best[0]):
                            best = (d, t)
            if best:
                if at == 0:
                    r["st"].insert(0, best[1])
                else:
                    r["st"].append(best[1])
                print(f"  끝역 이음 {reg} {code}: {e} — {best[1]} ({best[0]:.1f}km)")


def tidy(regions):
    base = os.path.join(ROOT, "web", "data", "subway")
    for reg, lines in regions.items():
        try:
            app = json.load(open(os.path.join(base, f"lines_{_REG_FILE.get(reg, '')}.json"), encoding="utf-8"))["lines"]
        except Exception:  # noqa: BLE001
            continue  # 역 위치가 없으면 그대로
        app_pos = [{_nm(s[0]): (float(s[1]), float(s[2])) for s in l.get("s", []) if len(s) >= 3} for l in app]
        groups = {}
        for ln in lines:
            groups.setdefault(ln["ln"], []).append(ln)
        for code, lns in groups.items():
            names = []
            for ln in lns:
                for r in ln["routes"]:
                    names += [_nm(n) for n in r["st"]]
            uniq = list(dict.fromkeys(names))
            pos = max(app_pos, key=lambda p: sum(1 for n in uniq if n in p), default={})
            fix = _SPLIT.get(reg, {}).get(code)
            if fix:
                for ln in lns:
                    ln["routes"] = []
                lns[0]["routes"] = [{"cd": code, "name": lns[0]["name"], "st": c.split(","), "fixed": 1} for c in fix]
                print(f"  갈래표로 바로잡음 {reg} {code}: {len(fix)}줄")
                continue
            _link_ends(reg, code, lns, pos)
            have = [n for n in uniq if n in pos]
            if len(have) < 4 or len(have) < len(uniq) * 0.6:
                continue
            # 순서가 멀쩡한지: 줄마다 이어 그린 길이 vs 그 줄 역의 최단 연결
            bad = False
            for ln in lns:
                for r in ln["routes"]:
                    st = [_nm(n) for n in r["st"] if _nm(n) in pos]
                    if len(st) < 4:
                        continue
                    run = sum(_km(pos[a], pos[b]) for a, b in zip(st, st[1:]))
                    tree = sum(e[2] for e in _mst(dict.fromkeys(st), pos))
                    if run > tree * 1.25 + 1.0:
                        bad = True
            if not bad:
                continue
            adj = {n: set() for n in have}
            for a, b, _ in _mst(have, pos):
                adj[a].add(b)
                adj[b].add(a)
            # 도는 노선: KRIC 에서 이웃(처음·끝 포함)인 두 끝역이 가까우면 다시 이음
            for ln in lns:
                for r in ln["routes"]:
                    st = [_nm(n) for n in r["st"] if _nm(n) in pos]
                    pairs = list(zip(st, st[1:])) + ([(st[-1], st[0])] if len(st) > 20 else [])
                    for a, b in pairs:
                        if a != b and len(adj[a]) == 1 and len(adj[b]) == 1 and b not in adj[a] and _km(pos[a], pos[b]) < 3.0:
                            adj[a].add(b)
                            adj[b].add(a)
            chains = _chains(adj)
            first = lns[0]
            for ln in lns:
                ln["routes"] = []
            first["routes"] = [{"cd": code, "name": first["name"], "st": c, "fixed": 1} for c in chains if len(c) >= 2]
            print(f"  순서 바로잡음 {reg} {code}: 갈래 {len(chains)}줄")
    return regions


def hand_fix(regions):
    """경의중앙선 서울역 갈래·GTX-A 동탄처럼 자료 순서로는 못 바로잡는 노선 (subway_trips.ROUTE_FIX, 12-29)"""
    for ls in regions.values():
        for x in ls:
            old = [r["st"] for r in x["routes"]]
            new = subway_trips.fix_routes(x.get("op"), x.get("ln"), old)
            if new != old:
                x["routes"] = [{"cd": x["ln"], "name": x["name"], "st": st, "fixed": 1} for st in new]
    return regions


def main():
    if "--tidy" in sys.argv:  # 열쇠 없이 저장본만 다시 바로잡기
        d = json.load(open(OUT, encoding="utf-8"))
        d["regions"] = hand_fix(tidy(d["regions"]))
        with open(OUT, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
        return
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
    out = hand_fix(tidy(out))
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"updated": datetime.now(KST).strftime("%Y-%m-%d %H:%M"), "src": "철도산업정보센터 도시철도 전체노선정보",
                   "regions": out}, f, ensure_ascii=False, separators=(",", ":"))
    print("== KRIC 노선:", {k: len(v) for k, v in out.items()})


if __name__ == "__main__":
    main()
