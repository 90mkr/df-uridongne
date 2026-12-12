"""권역별 도식 노선도 뼈대 (12-12 대표님: 서울처럼 부산도 새로) — python3 build_region.py busan
수도권은 build_graph.py. 나머지 권역은 lines_<권역>.json 의 호선 이름과 철도산업정보센터 노선 이름을 맞춰 graph.json 을 만든다."""
import json, re, sys
R = '/home/claude/df-uridongne/web/data/subway/'
region = sys.argv[1]
code = {'busan': '02', 'daegu': '03', 'gwangju': '04', 'daejeon': '05'}[region]
kr = json.load(open(R + 'kric_routes.json'))
cap = json.load(open(R + f'lines_{region}.json'))
def norm(n): return re.sub(r'\(.*?\)', '', n).replace(' ', '').strip().removesuffix('역') if len(n) > 2 else n
color = {l['l']: l['c'] for l in cap['lines']}
def match(name):
    for l in color:
        if l == name or l.endswith(name) or name.startswith(l) or l.replace('선', '') == name.replace('선', ''):
            return l
    return None
pos, lpos = {}, {}
for l in cap['lines']:
    for n, la, lo in l['s']:
        pos.setdefault(norm(n), (la, lo))
        lpos[(l['l'], norm(n))] = (la, lo)
# 이름은 같은데 다른 역 (부산 1호선 좌천 ↔ 동해선 좌천): 2km 넘게 떨어지면 「이름@호선」으로 따로 — 앱도 이 이름을 먼저 찾음
def far(a, b): return abs(a[0] - b[0]) + abs(a[1] - b[1]) > 0.04
twin = {}
for (ln, n), q in lpos.items():
    if far(q, pos[n]):
        twin[(ln, n)] = f'{n}@{ln}'
        pos[f'{n}@{ln}'] = q
def key(ln, n): return twin.get((ln, n), n)
edges = {}
for ln in kr['regions'][code]:
    name = match(ln['name'])
    if not name:
        print('no color', ln['name'], file=sys.stderr); continue
    for r in ln['routes']:
        st = [key(name, norm(x)) for x in r['st']]
        for a, b in zip(st, st[1:]):
            if a != b:
                edges.setdefault(tuple(sorted((a, b))), set()).add(name)
# 앱 노선 자료에 없는 끝자락 역(예: 동해선 울산 구간)은 잎부터 잘라 냄 — 가운데 빠진 역(부산진 등)은 둠
while True:
    deg = {}
    for k in edges:
        for x in k:
            deg[x] = deg.get(x, 0) + 1
    cut = [k for k in edges if any(x not in pos and deg[x] == 1 for x in k)]
    if not cut:
        break
    for k in cut:
        edges.pop(k)
nodes = sorted({x for k in edges for x in k})
print('nodes', len(nodes), 'edges', len(edges), 'nopos', [n for n in nodes if n not in pos], file=sys.stderr)
json.dump({'nodes': nodes, 'pos': {n: pos.get(n) for n in nodes}, 'edges': [[a, b, sorted(s)] for (a, b), s in edges.items()], 'color': color},
          open('graph.json', 'w'), ensure_ascii=False)
