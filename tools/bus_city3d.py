# 버스 3D 도시 노선 묶음 만들기 (12-19 대표님 「나머지 지역도 3D로」)
# store 가지 bus/shape/<도시>_<노선>.json + routes_<도시>.json → web/data/bus/city/<도시>.json
# 형식: {"c":도시,"u":날짜,"e":"delta 1e-5 [lat,lng]","r":[[노선id,번호,[첫 lat,lng(1e-5 정수), 차이값...]],...]}
# 쓰는 법: python3 tools/bus_city3d.py <store/bus/shape 폴더> [도시 코드...]   (비우면 노선 모양이 있는 모든 도시)
import json, math, os, sys, datetime

SHAPE = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), '..', 'web', 'data', 'bus', 'city')
TOL = 12.0  # m — 12m 간추림


def simplify(pts):
    if len(pts) < 3:
        return pts
    la0 = math.radians(pts[0][0])
    xy = [(p[1] * 111320 * math.cos(la0), p[0] * 110540) for p in pts]
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    st = [(0, len(pts) - 1)]
    while st:
        a, b = st.pop()
        ax, ay = xy[a]
        bx, by = xy[b]
        dx, dy = bx - ax, by - ay
        L = dx * dx + dy * dy
        best, bi = -1.0, -1
        for i in range(a + 1, b):
            px, py = xy[i]
            if L:
                u = max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
                qx, qy = ax + dx * u - px, ay + dy * u - py
            else:
                qx, qy = ax - px, ay - py
            d = qx * qx + qy * qy
            if d > best:
                best, bi = d, i
        if bi > 0 and best > TOL * TOL:
            keep[bi] = True
            st += [(a, bi), (bi, b)]
    return [p for p, k in zip(pts, keep) if k]


def build(c):
    rp = os.path.join(SHAPE, f'routes_{c}.json')
    if not os.path.exists(rp):
        return 0
    rs = json.load(open(rp, encoding='utf-8'))['r']
    out = []
    for row in rs:
        rid, no = str(row[1]), str(row[2])
        f = os.path.join(SHAPE, f'{c}_{rid}.json')
        if not os.path.exists(f):
            continue
        try:
            p = json.load(open(f, encoding='utf-8')).get('p') or []
        except Exception:
            continue
        p = simplify([q for q in p if isinstance(q, list) and len(q) >= 2])
        if len(p) < 2:
            continue
        v, py, px = [], 0, 0
        for q in p:
            y, x = round(q[0] * 1e5), round(q[1] * 1e5)
            v += [y - py, x - px]
            py, px = y, x
        out.append([rid, no, v])
    if not out:
        return 0
    os.makedirs(OUT, exist_ok=True)
    fp = os.path.join(OUT, f'{c}.json')
    try:  # 노선이 그대로면 파일을 건드리지 않음 (날짜만 바뀌어 매일 올라가지 않게)
        if json.load(open(fp, encoding='utf-8')).get('r') == out:
            return len(out)
    except Exception:
        pass
    json.dump({'c': c, 'u': datetime.date.today().isoformat(), 'e': 'delta 1e-5 [lat,lng]', 'r': out},
              open(os.path.join(OUT, f'{c}.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    return len(out)


if __name__ == '__main__':
    cs = [int(x) for x in sys.argv[2:]] or sorted(int(n[7:-5]) for n in os.listdir(SHAPE) if n.startswith('routes_'))
    done = []
    for c in cs:
        n = build(c)
        print(c, n)
        if n:
            done.append(c)
    print('도시', len(done))
    # 3d.json 도시 목록도 맞춤 (전체로 돌렸을 때만)
    if not sys.argv[2:]:
        p3 = os.path.join(OUT, '..', '3d.json')
        d = json.load(open(p3, encoding='utf-8'))
        have = sorted(int(n[:-5]) for n in os.listdir(OUT) if n.endswith('.json'))
        if d.get('cities') != have:
            d['cities'] = have
            json.dump(d, open(p3, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
