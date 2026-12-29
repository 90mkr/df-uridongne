"""열차 한 대가 실제로 지나는 역을 이어 붙여 방향과 진짜 종착역을 셈 (대표님 12-29 「인천1호선이 왜 계양행으로 뜨나」)

예전 셈은 운영기관이 나눠 준 구간 안에서만 마지막 역을 찾아, 회사가 바뀌는 역을 종점으로 적었다
(4호선 남태령행, 7호선 온수행, 3호선 지축행 …) 그리고 그 역에서 한쪽 방향이 통째로 빠졌다.
  · 같은 노선은 운영기관이 달라도 열차번호가 같다 → 노선 전체 역에서 모아 시간 순서로 잇는다
  · 신분당선처럼 열차번호 자리에 편성번호가 오는 노선은 하루에 여러 번 오간다 → 방향이 바뀌거나 오래 쉬면 다른 운행으로 나눈다
  · 방향: 노선 순서의 앞쪽으로 가면 U(상행), 뒤쪽이면 D(하행). 2호선 본선은 내선 = U (서울시 실시간 도착과 같게)
"""
import re
from collections import defaultdict, deque

# 한 노선을 나눠 운영하는 곳: (운영기관, 선 코드) — 위(상행 끝) 쪽부터
FAMILIES = [
    [("KR", "1"), ("S1", "1")],
    [("KR", "3"), ("S1", "3")],
    [("NU", "4"), ("S1", "4"), ("KR", "4")],
    [("S1", "7"), ("IC", "7")],
    [("NU", "8"), ("GU", "8"), ("S1", "8")],
    [("KR", "WS"), ("SW", "WS")],
    [("SR", "A"), ("GX", "A")],
]
# 순환 구간(응암)이 있는 6호선은 역 하나를 두 번 지나 이 셈에 맞지 않음 — 예전 방식 그대로
SKIP = {("S1", "6")}
# 레일포털 순서가 실제와 다른 노선 (역 코드 순이라 갈래가 섞이거나 회사별로 끊김)
#   경의중앙선: 신촌·서울역은 가좌에서 갈라지는 갈래 · 경춘선: 광운대는 상봉으로 합쳐지는 갈래 · GTX-A: 삼성역 때문에 남북 두 토막, 동탄은 다른 회사
ROUTE_FIX = {
    ("KR", "K4"): lambda r: [[x for x in r[0] if nm(x) not in ("신촌", "서울")], ["가좌", "신촌", "서울역"]] if len(r) == 1 else r,
    ("KR", "K2"): lambda r: [[x for x in r[0] if nm(x) != "광운대"], ["광운대", "상봉"]] if len(r) == 1 else r,
    ("GX", "A"): lambda r: [["수서", "성남", "구성", "동탄"], ["서울역", "연신내", "대곡", "킨텍스", "운정중앙"]],
}
GAP = 40  # 분 — 이보다 오래 비면 다른 운행


def nm(s):
    n = re.sub(r"\(.*?\)|\s", "", str(s or ""))
    return n[:-1] if len(n) > 2 and n.endswith("역") else n


def family_of(op, ln):
    for f in FAMILIES:
        if (op, ln) in f:
            return f
    return [(op, ln)]


def fix_routes(op, ln, routes):
    f = ROUTE_FIX.get((op, ln))
    return f(routes) if f and routes else routes


def mins(v):
    """'072730' → 분(소수). 새벽 0~2시는 24시 넘게. 없으면 None"""
    s = re.sub(r"\D", "", str(v or ""))
    if len(s) < 4:
        return None
    h, m, sec = int(s[:2]), int(s[2:4]), int(s[4:6] or 0) if len(s) >= 6 else 0
    if h < 3:
        h += 24
    return h * 60 + m + sec / 60


def hhmm(t):
    return f"{int(t) // 60:02d}{int(t) % 60:02d}"


class Order:
    """노선 안 역의 앞뒤 (갈래가 있으면 나무, 2호선은 고리)"""

    def __init__(self, routes):
        self.routes = [[nm(x) for x in r] for r in routes if r]
        adj, step = defaultdict(list), {}
        self.loop = []
        for r in self.routes:
            if len(r) > 3 and r[0] == r[-1]:
                self.loop = r[:-1]
                continue
            for a, b in zip(r, r[1:]):
                adj[a].append(b)
                adj[b].append(a)
                step[(a, b)], step[(b, a)] = 1, -1  # 적힌 순서가 곧 하행 (광운대→상봉처럼 앞쪽에서 합쳐지는 갈래도 맞게)
        self.rank = {n: 0 for n in self.loop}
        for root in [list(self.loop)] + [[r[0]] for r in self.routes]:  # 끊긴 토막은 저마다 첫 역부터
            q = deque(root if root == self.loop else [n for n in root if n not in self.rank])
            for n in q:
                self.rank[n] = 0
            while q:
                a = q.popleft()
                for b in adj[a]:
                    if b not in self.rank:
                        self.rank[b] = self.rank[a] + step[(a, b)]
                        q.append(b)
        self.adj = adj
        self.at = {n: i for i, n in enumerate(self.loop)}

    def dist(self, a, b):
        if a in self.at and b in self.at:
            d = (self.at[b] - self.at[a]) % len(self.loop)
            return min(d, len(self.loop) - d)
        return abs(self.rank.get(b, 0) - self.rank.get(a, 0))

    def way(self, a, b):
        """a → b 방향 ('U'/'D'), 모르면 None"""
        if a in self.at and b in self.at:
            d = (self.at[b] - self.at[a]) % len(self.loop)
            return None if d == 0 else ("U" if d * 2 < len(self.loop) else "D")  # 시청→을지로입구→성수→강남 = 내선
        if a not in self.rank or b not in self.rank or self.rank[a] == self.rank[b]:
            return None
        return "D" if self.rank[b] > self.rank[a] else "U"


def trips(rows, order):
    """rows: [(역 이름, 열차번호, 도착, 출발)] → 운행마다 [(역, 시각(분), …)] 과 방향"""
    both = sum(1 for r in rows if r[2] and r[3])
    strict = both > len(rows) * 0.6  # 도착·출발이 다 적힌 노선만 빈칸에 뜻을 둠 (공항철도 등은 늘 출발만)
    #   출발이 비면 그 역에서 끝남 · 달리는 중에 도착만 비면 서지 않고 지나가는 급행 (1호선 K1601 녹양 등)
    by = defaultdict(set)
    for n, trn, arv, dpt in rows:
        a, d = mins(arv), mins(dpt)
        if (a is None and d is None) or not trn:
            continue
        by[trn].add((a if a is not None else d, d if d is not None else a, n, a is not None, d is not None))
    out = []
    for trn, evs in by.items():
        if not strict:
            out += [(trn, w, t) for w, t in _walk(sorted(evs), order)]
            continue
        # 같은 번호를 두 열차가 나눠 쓰는 일이 있어(9호선 급행 E9102 = 김포공항 5:30발과 당산 5:30발) 여러 줄로 나눠 이음
        tracks = []  # [방향, [정차…]]
        for e in sorted(evs):
            best = None
            for t in tracks:
                p = t[1][-1]
                w = order.way(p[2], e[2])
                gap = e[0] - p[1]
                if not p[4] or w is None or (t[0] and w != t[0]) or gap < 0 or gap > GAP:
                    continue
                d = order.dist(p[2], e[2])
                if d > gap * 1.5 + 1:  # 그 사이에 갈 수 없는 거리
                    continue
                if best is None or d < best[0]:
                    best = (d, t, w)
            if best:
                best[1][0] = best[2]
                best[1][1].append(e)
            else:
                tracks.append([None, [e]])
        # 끝났다는 표시 없이 끊긴 줄은 같은 번호·같은 방향에서 제대로 끝난 역을 종착으로
        done = {}
        for w, t in tracks:
            if w and not t[-1][4]:
                done[w] = t[-1]
        for w, t in tracks:
            if not w:
                continue
            f = done.get(w)
            if t[-1][4] and f and order.way(t[-1][2], f[2]) == w:
                t = t + [f]
            out.append((trn, w, t))
    return [x for x in out if x[1] and len(x[2]) > 1]


def _walk(ev, order):
    """출발만 적힌 노선: 시간 순서로 가다가 되돌아가거나 오래 쉬면 나눔"""
    res, cur, way = [], [], None
    for e in ev:
        if cur:
            p = cur[-1]
            w = order.way(p[2], e[2])
            if w is None or e[0] - p[1] > GAP:
                res.append((way, cur))
                cur, way = [], None
            elif way and w != way:
                res.append((way, cur))
                cur, way = [p], w
            else:
                way = w
        cur.append(e)
    if cur:
        res.append((way, cur))
    return res


def table(rows, order):
    """{역: {'U': [[hhmm, 종착]], 'D': [...]}} — 끝나는 역에서는 떠나는 열차로 세지 않음"""
    out = defaultdict(lambda: defaultdict(set))
    both = sum(1 for r in rows if r[2] and r[3])
    strict = both > len(rows) * 0.6
    for _, way, ev in trips(rows, order):
        end = ev[-1][2]
        for k, e in enumerate(ev[:-1]):
            if strict and k and not e[3]:
                continue  # 급행이 서지 않고 지나가는 역 — 탈 수 없으니 적지 않음
            out[e[2]][way].add((hhmm(e[1]), end))
    return {n: {w: [list(x) for x in sorted(v)] for w, v in d.items()} for n, d in out.items()}


def neighbors(order, n):
    """[앞 역(U 쪽), 뒤 역(D 쪽)] — 갈래가 나뉘는 역은 먼저 적힌 줄"""
    if n in order.at:
        i, m = order.at[n], len(order.loop)
        return [order.loop[(i + 1) % m], order.loop[(i - 1) % m]]
    up = [x for x in order.adj[n] if order.way(n, x) == "U"]
    dn = [x for x in order.adj[n] if order.way(n, x) == "D"]
    return [up[0] if up else "", dn[0] if dn else ""]


def check(name, tab, order):
    """잘못 나가면 안 되는 모양을 찾아 이유를 돌려줌 (비면 통과)
    · 노선 끝이 아닌데 한쪽 방향 열차가 하나도 없는 역 — 회사 경계에서 끊긴 노선의 특징
    · 행선지가 노선에 없는 역"""
    bad = []
    for n, t in tab.items():
        nb = neighbors(order, n)
        for w, near in (("U", nb[0]), ("D", nb[1])):
            if near and near in tab and not t.get(w):
                # 옆 역으로 가는 열차가 한 대도 없고, 옆 역에서는 이쪽으로 오는 열차가 있으면 끊긴 것
                if tab[near].get("D" if w == "U" else "U") and len(tab[near]["D" if w == "U" else "U"]) > 20:
                    bad.append(f"{name} {n}: {near} 쪽 열차 없음")
        for w, v in t.items():
            for _, e in v:
                if e not in order.rank:
                    bad.append(f"{name} {n}: 모르는 행선지 {e}")
                    break
    return bad
