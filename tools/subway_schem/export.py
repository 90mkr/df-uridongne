"""octi.json → 앱 자료 web/data/subway/schem_<권역>.json (12-12) — python3 export.py busan
st: 역 이름 → [x, y] (칸 단위, 0부터), bend: '역|역' → 두 역 사이 꺾이는 점들. 이름이 같은 다른 역은 「이름@호선」."""
import json, math, sys
region = sys.argv[1]
D = json.load(open('octi.json'))
P, nodes = D['P'], D['nodes']
mx, my = min(p[0] for p in P), min(p[1] for p in P)
r3 = lambda v: round(v, 3)
st = {n: [r3(P[i][0] - mx), r3(P[i][1] - my)] for i, n in enumerate(nodes)}
bend = {}
for ch, poly in D['segs']:
    pts = [(x - mx, y - my) for x, y in poly]
    cum = [0.0]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + math.dist(a, b))
    h = len(ch) - 1
    at = [cum[-1] * j / h for j in range(h + 1)]  # 역은 선 위에 고르게 (octi.py 와 같게)
    for j in range(h):
        mids = [[r3(pts[i][0]), r3(pts[i][1])] for i in range(1, len(pts) - 1) if at[j] + 1e-6 < cum[i] < at[j + 1] - 1e-6]
        if mids:
            a, b = nodes[ch[j]], nodes[ch[j + 1]]
            bend[f'{a}|{b}'] = mids
            bend[f'{b}|{a}'] = mids[::-1]
out = f'/home/claude/df-uridongne/web/data/subway/schem_{region}.json'
json.dump({'v': 1, 'unit_km': 1.3, 'st': st, 'bend': bend}, open(out, 'w'), ensure_ascii=False, separators=(',', ':'))
print(out, len(st), 'stations', len(bend) // 2, 'bends')
