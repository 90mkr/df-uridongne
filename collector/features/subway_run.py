"""3D 지도에서 다른 호선 열차를 움직이는 작은 운행표 (web/data/subway/run) — 역별 시간표가 바뀌면 다시 묶음 (12-29)

선 모양(역 자리·선로 점)은 그대로 두고 열차 시각·행선지(tt·d)와 방향(dir)만 sw·bs·dg·dj·gj 역 파일에서 새로 채운다.
12-17 에 한 번 만들어 둔 뒤 다시 만드는 길이 없어, 시간표를 고쳐도 3D 는 옛 행선지(남태령행 등)로 남던 것.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "collector"))
import subway_trips as trips  # noqa: E402

D = os.path.join(ROOT, "web", "data", "subway")
CITY = {"부산": "bs", "대구": "dg", "대전": "dj", "광주": "gj"}


def load(p):
    try:
        with open(os.path.join(D, p), encoding="utf-8") as f:
            return json.load(f)
    except Exception:  # noqa: BLE001
        return None


def key(s):
    return re.sub(r"\s|선$|철도|호", "", re.sub(r"선$", "", str(s or "").strip()))


def find(ix, n, lk):
    n = re.sub(r"[.·]", "", n)
    if f"{n}|{lk}" in ix:
        return ix[f"{n}|{lk}"]
    for k, v in ix.items():  # 이름 표기가 조금 다른 것 (의정부경전철 ↔ 의정부 · 경성대.부경대 ↔ 경성대·부경대)
        a, _, b = k.partition("|")
        if re.sub(r"[.·]", "", a) == n and (b == lk or (len(b) > 1 and not b.isdigit() and (b in lk or lk in b))):
            return v
    return None


def loop_order(kr):
    for x in kr["regions"].get("01", []):
        if (x.get("op"), x.get("ln")) == ("S1", "2"):
            return trips.Order([r["st"] for r in x["routes"]])
    return None


def main():
    idx, kr = load("run/idx.json"), load("kric_routes.json")
    if not idx or not kr:
        print("run/idx.json·kric_routes.json 없음 — 건너뜀")
        return
    ixs = {c: load(f"{c}/idx.json") or {} for c in ("sw", "bs", "dg", "dj", "gj")}
    n_ok = 0
    for l, v in idx.items():
        m = re.match(r"^(부산|대구|대전|광주)(\d)호선$", l)
        city, lk = (CITY[m[1]], m[2]) if m else ("sw", key(l))
        cache = {}
        for code in ("01", "02", "03"):
            p = f"run/{v['f']}_{code}.json"
            r = load(p)
            if not r:
                continue
            dests, di, tts, hit = [], {}, [], 0
            for n in r["n"]:
                f = find(ixs[city], trips.nm(n), lk)
                if f and f not in cache:
                    cache[f] = (load(f"{city}/{f}.json") or {}).get("tt")
                tt = cache.get(f) if f else None
                if not tt:
                    tts.append(None)
                    continue
                hit += 1
                row = {}
                for w in ("D", "U"):
                    src = tt.get(code + w) or (tt.get("03" + w) if code == "02" else None) or (tt.get("01" + w) if code == "02" else None)
                    if not src:
                        continue
                    row[w] = []
                    for t, e in src:
                        if e not in di:
                            di[e] = len(dests)
                            dests.append(e)
                        row[w].append([(int(t[:2]) + (24 if int(t[:2]) < 4 else 0)) * 60 + int(t[2:]), di[e]])
                tts.append(row)
            if hit < len(r["n"]) * 0.6:
                print(f"  !! {l} {code}: 시간표가 있는 역 {hit}/{len(r['n'])} — 그대로 둠")
                continue
            if l == "2호선":
                o = loop_order(kr)
                st = [trips.nm(n) for n in r["n"]]
                if o:
                    r["dir"] = [o.way(a, b) or r["dir"][k] for k, (a, b) in enumerate(zip(st, st[1:]))]
            r["d"], r["tt"] = dests, tts
            with open(os.path.join(D, p), "w", encoding="utf-8") as f:
                json.dump(r, f, ensure_ascii=False, separators=(",", ":"))
            n_ok += 1
    print(f"== 3D 운행표 {n_ok}개 다시 묶음")


if __name__ == "__main__":
    main()
