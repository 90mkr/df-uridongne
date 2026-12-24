"""큰 구를 둘 이상으로 나눈 동네(남동구 → 구월·간석)의 경계 지도 — 본부 (대표님 12-24 「구월동이 왜 간석으로 잡혀」).

동네 범위(bbox)는 네모라 나눈 동네끼리 크게 겹친다. 가게마다 어느 동네인지는 행정동으로 정확히 나뉘어 있으니,
약 100m 칸마다 「가까운 가게들이 속한 동네」를 적어 area_split.json 으로 둔다. 앱(kk.dart)이 이걸로 고른다.
줄마다 「몇 칸 × 몇 번째 동네」 묶음: "12a3b" = 첫째 동네 12칸, 둘째 동네 3칸
"""
import heapq
import json
import math
import os
import re
import sys
from collections import Counter, defaultdict

STEP = 0.001


def grid(parts):
    """parts: [(동네 id, [(위도, 경도)…])]"""
    pts = [(y, x, k) for k, (_, l) in enumerate(parts) for y, x in l]
    ys, xs = sorted(p[0] for p in pts), sorted(p[1] for p in pts)
    cut = lambda v, q: v[min(len(v) - 1, int(len(v) * q))]
    y0, y1 = cut(ys, 0.001) - 0.004, cut(ys, 0.999) + 0.004
    x0, x1 = cut(xs, 0.001) - 0.004, cut(xs, 0.999) + 0.004
    y0, x0 = math.floor(y0 / STEP) * STEP, math.floor(x0 / STEP) * STEP
    ny, nx = int((y1 - y0) / STEP) + 1, int((x1 - x0) / STEP) + 1
    # 가게가 있는 칸 = 그 칸 가게들이 가장 많이 속한 동네, 빈 칸 = 가장 가까운(번져 가며 먼저 닿는) 칸을 따름
    cell = defaultdict(Counter)
    for y, x, k in pts:
        i, j = int((y - y0) / STEP), int((x - x0) / STEP)
        if 0 <= i < ny and 0 <= j < nx:
            cell[(i, j)][k] += 1
    who, heap = {}, [(0.0, i, j, c.most_common(1)[0][0]) for (i, j), c in cell.items()]
    heapq.heapify(heap)
    while heap:
        d, i, j, k = heapq.heappop(heap)
        if (i, j) in who:
            continue
        who[(i, j)] = k
        for di, dj, w in ((1, 0, 1.11), (-1, 0, 1.11), (0, 1, .88), (0, -1, .88), (1, 1, 1.42), (1, -1, 1.42), (-1, 1, 1.42), (-1, -1, 1.42)):
            a, b = i + di, j + dj
            if 0 <= a < ny and 0 <= b < nx and (a, b) not in who:
                heapq.heappush(heap, (d + w, a, b, k))

    rows = []
    for i in range(ny):
        line = [who[(i, j)] for j in range(nx)]
        out, n = "", 0
        for j, k in enumerate(line):
            n += 1
            if j + 1 == nx or line[j + 1] != k:
                out += f"{n}{chr(97 + k)}"
                n = 0
        rows.append(out)
    return {"ids": [p[0] for p in parts], "y": round(y0, 4), "x": round(x0, 4), "s": STEP, "rows": rows}


def build(store):
    """store 폴더의 regions.json 과 <동네>.json 으로 만든다"""
    reg = json.load(open(os.path.join(store, "regions.json"), encoding="utf-8"))
    by = defaultdict(list)
    for s in reg["sido"]:
        for a in s["areas"]:
            m = re.match(r"^k(\d{5})_\d+$", a["id"])
            if m:
                by[m.group(1)].append(a["id"])
    out = {}
    for g, ids in sorted(by.items()):
        parts = []
        for rid in ids:
            sh = json.load(open(os.path.join(store, f"{rid}.json"), encoding="utf-8")).get("shops", [])
            parts.append((rid, [(z["y"], z["x"]) for z in sh]))
        if all(p[1] for p in parts):
            out[g] = grid(parts)
    return out


if __name__ == "__main__":
    store, dst = sys.argv[1], sys.argv[2]
    m = build(store)
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(m, f, separators=(",", ":"))
    print(f"  나눈 구 {len(m)}곳 경계 지도")
