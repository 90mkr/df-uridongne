#!/usr/bin/env python3
"""니즈콕 PC 사이트 만들기 (대표님 12-09: 「PC 버전으로 지금부터 만드세요」)

앱과 같은 자료(web/data, store 가지)로 검색엔진이 읽을 수 있는 반응형 웹페이지를 만든다.
- /                      첫 화면 (PC 사이트)
- /dongne/<시군구>/       동네 생활정보 모음
- /dongne/<시군구>/<업종>/ 동네 전화번호부 (업종별)
- /pharmacy|gas|events|lotto|deals|benefit/<시군구>/  기능 화면 (PC에서 실제로 씀)
- /sitemap.xml, /robots.txt, /regions.json
돌아다니며 쓰는 기능(공중화장실·내 차·위젯 등)은 PC 판에 넣지 않는다 (대표님 12-09).

사용: python3 site/build.py <출력폴더>   (LIMIT=28185,11110 처럼 몇 동네만 시험 가능)
"""
import html
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.request
from collections import defaultdict
from datetime import datetime, timedelta, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "web", "data")
STORE = "https://raw.githubusercontent.com/90mkr/df-uridongne/store/"
SITE = "https://needzkok.com"
PLAY = "https://play.google.com/store/apps/details?id=kr.designfeel.dongne&utm_source=pc_site"
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "site")
CACHE = os.environ.get("STORE_CACHE", "/tmp/nk_store")
LIMIT = [x for x in os.environ.get("LIMIT", "").split(",") if x]
KST = timezone(timedelta(hours=9))
NOW = datetime.now(KST)
TODAY = NOW.strftime("%Y%m%d")
ROWS = 100  # 페이지 글에 바로 넣는 줄 수 (나머지는 「더 보기」로 받아 옴)

E = html.escape

SIDO_FULL = {"서울": "서울특별시", "인천": "인천광역시", "경기": "경기도", "부산": "부산광역시", "대구": "대구광역시", "대전": "대전광역시",
             "울산": "울산광역시", "세종": "세종특별자치시", "강원": "강원특별자치도", "충북": "충청북도", "충남": "충청남도", "전북": "전북특별자치도",
             "광주": "광주광역시", "전남": "전라남도", "경북": "경상북도", "경남": "경상남도", "제주": "제주특별자치도"}

CATS = [("hosp", "병원", "의원·치과·한의원"), ("pharm", "약국", "약국"), ("food", "음식점", "밥집·분식·배달"), ("laundry", "세탁소", "세탁·빨래방"),
        ("hair", "미용실", "미용실·헤어"), ("acad", "학원", "학원·교습소"), ("hardware", "철물·설비", "철물·인테리어·설비"),
        ("ricecake", "반찬·떡집", "반찬가게·떡집"), ("repair", "수선·열쇠", "옷 수선·열쇠·구두"), ("kids", "어린이집", "어린이집·유치원"),
        ("flower", "꽃집", "꽃·화원"), ("cafe", "카페", "커피·디저트"), ("mart", "마트·편의점", "장보기"), ("bank", "은행", "은행·금융"),
        ("car", "자동차", "세차·정비"), ("pet", "반려동물", "동물병원·애견미용"), ("public", "공공기관", "주민센터·우체국"), ("realty", "부동산", "공인중개사")]
CATD = {c[0]: c for c in CATS}
FUEL_RE = re.compile(r"주유|충전|S-?OIL|칼텍스|오일뱅크|LPG|에쓰오일|현대오일|알뜰", re.I)

FEATS = [  # (주소, 이름, 아이콘, 짧은 설명)
    ("dongne", "동네 가게", "search", "병원·세탁소·미용실까지 우리 동네 가게"),
    ("pharmacy", "문 연 약국", "pharm", "지금 영업 중인 약국·달빛어린이병원·응급실"),
    ("gas", "주유소 최저가", "gas", "휘발유·경유·LPG 오늘 가격 순서"),
    ("deals", "아파트 실거래가", "deals", "최근 매매·전월세 거래 내역"),
    ("events", "축제·행사", "event", "이번 달 우리 동네 축제·공연·전시"),
    ("benefit", "지원금·혜택", "benefit", "우리 구·시에서 받을 수 있는 지원"),
    ("lotto", "로또 명당", "lotto", "1등 많이 나온 판매점과 당첨번호"),
]
FEATD = {f[0]: f for f in FEATS}
GAS_FUEL = [("B027", "휘발유"), ("D047", "경유"), ("B034", "고급휘발유"), ("K015", "LPG")]
GAS_BRAND = {"SKE": "SK에너지", "GSC": "GS칼텍스", "HDO": "HD현대오일뱅크", "SOL": "S-OIL", "RTE": "알뜰주유소", "RTX": "고속도로 알뜰",
             "NHO": "농협알뜰", "ETC": "자가상표", "E1G": "E1", "SKG": "SK가스"}

URLS = []


# ---------------- 자료 받기 ----------------
def fetch(url, cache_name):
    os.makedirs(CACHE, exist_ok=True)
    p = os.path.join(CACHE, cache_name)
    if os.path.exists(p) and os.path.getsize(p) > 2:
        return json.load(open(p, encoding="utf-8"))
    try:
        with urllib.request.urlopen(url, timeout=60) as r:
            b = r.read()
    except Exception:
        b = subprocess.run(["curl", "-sfL", "--max-time", "90", url], capture_output=True).stdout
    if not b:
        return None
    open(p, "wb").write(b)
    return json.loads(b.decode("utf-8"))


def local(rel):
    p = os.path.join(DATA, rel)
    if not os.path.exists(p):
        return None
    try:
        return json.load(open(p, encoding="utf-8"))
    except Exception:
        return None


# ---------------- 글자 도움 ----------------
def won(manwon):
    m = int(manwon)
    e, r = divmod(m, 10000)
    if e and r:
        return f"{e}억 {r:,}"
    if e:
        return f"{e}억"
    return f"{r:,}만"


def ymd(s):
    s = str(s)
    return f"{s[:4]}.{s[4:6]}.{s[6:8]}" if len(s) >= 8 else s


def md(s):
    s = str(s)
    return f"{int(s[4:6])}.{int(s[6:8])}" if len(s) >= 8 else s


ICO_HOME = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3 2.5 11h2.7v9.2h5.4v-6h2.8v6h5.4V11h2.7z"/></svg>'
ICO_PIN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><path d="M12 21s7-6.2 7-11.5A7 7 0 0 0 5 9.5C5 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.4"/></svg>'
ICO_MENU = '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#17181C" stroke-width="1.6"><path d="M4 7h16M4 12h16M4 17h16"/></svg>'


# 12-09 대표님: 「1200 이하는 무조건 앱 버전」 — 모든 페이지 맨 앞에서 넘김 (검색 로봇·?site=1 점검용만 그대로)
REDIR = """<script>(function(){var q=location.search;if(/[?&](in|full|probe)=1/.test(q)){location.replace('/app/'+q);return}
if(/bot|crawl|spider|yeti|daum|bing|google/i.test(navigator.userAgent)||/[?&]site=1/.test(q))return;
try{var w=Math.min(innerWidth||9999,document.documentElement.clientWidth||9999),t=matchMedia('(pointer: coarse)').matches||(matchMedia('(hover: none)').matches&&navigator.maxTouchPoints>0);if(t||w<=1200)location.replace('/app/'+q)}catch(e){}})();</script>"""


# 12-12 네이버 서치어드바이저 기준: 제목 40자·설명 80자 이내 (넘으면 뒤에서부터 덜어 냄)
def fit_title(t, n=40):
    if len(t) <= n:
        return t
    for cut in (" | 니즈콕",):
        if t.endswith(cut) and len(t) - len(cut) <= n:
            return t[: -len(cut)]
    t = t.replace(" | 니즈콕", "")
    while len(t) > n and " – " in t:
        t = t.rsplit(" – ", 1)[0]
    while len(t) > n and "·" in t:
        t = t.rsplit("·", 1)[0]
    return t[:n]


def fit_desc(d, n=80):
    if len(d) <= n:
        return d
    cut = d[:n]
    for sep, lo in ((". ", 0.4), (", ", 0.6), ("·", 0.6), (" ", 0.6)):
        i = cut.rfind(sep)
        if i > n * lo:
            return cut[:i].rstrip(" ,·") + "."
    return cut


def page(path, title, desc, body, feat="", code="", cat="", crumbs=None, head_title=None, lab="", h1=None, sub="", script="", ld=None, thin=False):
    """path 예: '/dongne/28185/' — 그 폴더의 index.html 로 쓴다. thin=True 면 검색 제외(내용이 적은 페이지)"""
    if not thin:
        URLS.append(path)
    head_title = fit_title(head_title or title)
    desc = fit_desc(desc)
    canon = SITE + path
    nav = "".join(
        f'<a href="/{k}/" data-mylink="/{k}/{{c}}/"{" class=on" if feat == k or (k == "dongne" and feat in ("hub", "cat", "list")) else ""}>{E(n)}</a>'
        for k, n, _, _ in FEATS)
    pt = ""
    if h1 is not None:
        pt = (f'<section class="pt"><div class="wrap">{f"<span class=lab>{E(lab)}</span>" if lab else ""}<h1>{h1}</h1>'
              f'{f"<p>{sub}</p>" if sub else ""}</div></section>')
    loc = ""
    if crumbs:
        items = [f'<a href="/" aria-label="처음으로">{ICO_HOME}</a>']
        bl = [{"@type": "ListItem", "position": 1, "name": "니즈콕", "item": SITE + "/"}]
        for i, (n, u) in enumerate(crumbs):
            items.append(f'<a href="{u}">{E(n)}</a>' if u and i < len(crumbs) - 1 else f"<span>{E(n)}</span>")
            if u:
                bl.append({"@type": "ListItem", "position": i + 2, "name": n, "item": SITE + u})
        loc = f'<nav class="loc"><div class="wrap">{"".join(items)}</div></nav>'
        ld = (ld or []) + [{"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": bl}]
    lds = "".join(f'<script type="application/ld+json">{json.dumps(x, ensure_ascii=False)}</script>' for x in (ld or []))
    doc = f"""<!doctype html><html lang="ko"><head><meta charset="utf-8">{REDIR}
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{E(head_title or title)}</title>
<meta name="description" content="{E(desc)}">
<link rel="canonical" href="{canon}">{'<meta name="robots" content="noindex,follow">' if thin else ''}
<meta property="og:type" content="website"><meta property="og:site_name" content="니즈콕">
<meta property="og:title" content="{E(head_title or title)}"><meta property="og:description" content="{E(desc)}">
<meta property="og:url" content="{canon}"><meta property="og:image" content="{SITE}/img/og.png">
<meta name="theme-color" content="#17924F">
<meta name="naver-site-verification" content="b6c25d628e217f6a68cd82bdbd0b2bd91c9f88bc">
<link rel="icon" href="/favicon.ico" sizes="any">
<link rel="icon" type="image/png" sizes="192x192" href="/img/logo.png">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="preconnect" href="https://cdn.jsdelivr.net">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/dist/web/variable/pretendardvariable-dynamic-subset.min.css">
<link rel="stylesheet" href="/site.css?v={VER}">{lds}
</head><body data-feat="{feat}" data-code="{code}" data-cat="{cat}">
<header class="hd"><div class="hwrap">
<a class="logo" href="/"><img src="/img/logo.png" alt="">니즈콕<small>필요할 때 콕</small></a>
<nav class="nav">{nav}</nav>
<button class="rg" type="button" aria-label="동네 고르기">{ICO_PIN}<span>동네 고르기</span></button>
<a class="btn g" href="{PLAY}" rel="noopener">앱 설치</a>
<button class="mbtn" type="button" aria-label="메뉴">{ICO_MENU}</button>
</div></header>
{pt}{loc}
<main><div class="wrap">{body}</div></main>
<footer class="ftr"><div class="wrap">
<div><b>니즈콕</b> — 우리 동네, 내게 필요한 것만 골라서 콕<br>공공데이터(소상공인시장진흥공단·국립중앙의료원·한국석유공사 오피넷·국토교통부·한국관광공사·동행복권·보조금24 등)를 모아 보여 드립니다. 공공데이터는 늦게 바뀔 수 있으니 방문 전 전화로 확인해 주세요.</div>
<div class="lk"><a href="/policy/privacy.html">개인정보처리방침</a><a href="/policy/terms.html">이용약관</a><a href="/policy/sources.html">정보 출처</a><a href="/app/">웹에서 앱 쓰기</a></div>
<div>디자인필 · 대표 박원오 · 사업자등록번호 621-20-78579 · 대표전화 1555-1026 · <a href="https://designfeel.kr" rel="noopener">designfeel.kr</a></div>
</div></footer>
<div class="md" id="md"><div class="mdb"><div class="mdh"><b>동네 고르기</b><button type="button" aria-label="닫기">×</button></div><div class="mdc"><div class="l"></div><div class="r"></div></div></div></div>
<script src="/site.js?v={VER}"></script>{script}
</body></html>"""
    d = os.path.join(OUT, path.strip("/"))
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "index.html"), "w", encoding="utf-8") as f:
        f.write(doc)


def sh(t1, t2, more=None):
    m = f'<a class="more" href="{more[1]}">{E(more[0])} ›</a>' if more else ""
    return f'<div class="sh"><h2><b>{E(t1)}</b> {E(t2)}</h2>{m}</div>'


def ico(name, cls=""):
    return f'<img src="/img/i/{name}.png" alt=""{f" class={cls}" if cls else ""} loading="lazy">'


# ---------------- 동네 묶기 ----------------
def load_regions():
    j = fetch(STORE + "regions.json", "regions.json") or local("regions.json")
    groups = {}  # code -> dict
    order = []
    for s in j["sido"]:
        sn = s["name"]
        for a in s["areas"]:
            aid = a["id"]
            code = "28185" if aid == "songdo" else aid[1:6]
            g = groups.get(code)
            if not g:
                gu = a.get("gu") or a["name"].split()[0]
                if aid == "songdo":
                    gu = "연수구"
                g = groups[code] = {"code": code, "sido": sn, "gu": gu, "ids": [], "bbox": list(a["bbox"]), "lat": a["lat"], "lng": a["lng"], "count": 0, "subs": []}
                order.append(code)
            g["ids"].append(aid)
            g["subs"].append(a["name"])
            g["count"] += a.get("count", 0)
            b = g["bbox"]
            g["bbox"] = [min(b[0], a["bbox"][0]), min(b[1], a["bbox"][1]), max(b[2], a["bbox"][2]), max(b[3], a["bbox"][3])]
    regs = [groups[c] for c in order]
    for g in regs:
        g["name"] = f'{g["sido"]} {g["gu"]}'
    return regs


def in_bbox(b, y, x, pad=0.0):
    return b[0] - pad <= x <= b[2] + pad and b[1] - pad <= y <= b[3] + pad


# ---------------- 동네 전화번호부 ----------------
def shops_of(g):
    out = []
    for aid in g["ids"]:
        j = fetch(STORE + f"{aid}.json", f"{aid}.json")
        if j:
            out += j.get("shops", [])
    return out


def cat_rows(lst):
    rows = []
    for s in lst:
        a = s.get("a", "")
        tel = s.get("t") or ""
        ph = f'<a href="tel:{E(tel)}">{E(tel)}</a>' if tel else f'<button class=fp data-x={s.get("x", "")} data-y={s.get("y", "")}>번호 찾기</button>'
        rows.append(f'<tr><td><a href=# class=mp>{E(s["n"])}</a><td>{E(s.get("s", ""))}<td>{E(a)}<td>{ph}')
    return "".join(rows)


def build_cat(g, cat, lst):
    cid, cname, cdesc = CATD[cat]
    gu, code = g["gu"], g["code"]
    n = len(lst)
    path = f"/dongne/{code}/{cat}/"
    srcs = json.dumps([STORE + f"{aid}.json" for aid in g["ids"]])
    body = (f'<div class="tools"><input class="q" placeholder="{E(gu)} {E(cname)} 이름·주소로 찾기" data-filter="#tb">'
            f'<span class="cnt">모두 <b>{n:,}</b>곳{" · 위에서부터 " + str(ROWS) + "곳" if n > ROWS else ""}</span></div>'
            f'<div class="tw"><table class="t ct" id="tb"><thead><tr><th>상호 <small class="muted">(누르면 지도)</small></th><th>업종</th><th>주소</th><th>전화</th></tr></thead>'
            f'<tbody>{cat_rows(lst[:ROWS])}</tbody></table></div>')
    if n > ROWS:
        body += f'<div style="text-align:center;margin-top:16px"><button class="btn" id="more">나머지 {n - ROWS:,}곳 모두 보기</button></div>'
    body += ('<p class="note">상호·주소는 소상공인시장진흥공단 상가(상권)정보 기준입니다. 전화번호는 「번호 찾기」를 누르는 순간 카카오 장소에서 찾아 화면에만 보여 드립니다. '
             '문을 닫았거나 바뀐 가게가 있을 수 있으니 방문 전 꼭 확인해 주세요.</p>')
    others = "".join(f'<a class="tag" href="/dongne/{code}/{c[0]}/" style="margin:0 6px 6px 0">{E(c[1])}</a>' for c in CATS if c[0] != cat)
    body += f'<div class="sec" style="margin-top:34px">{sh(gu, "다른 업종도 보기")}<div>{others}</div></div>'
    script = ""
    if n > ROWS:
        script = f"""<script>(function(){{var b=document.getElementById('more');if(!b)return;b.onclick=function(){{b.disabled=true;b.textContent='불러오는 중…';
Promise.all({srcs}.map(function(u){{return NK.json(u).catch(function(){{return{{shops:[]}}}})}})).then(function(js){{var cat='{cat}',fr=/{FUEL_RE.pattern}/i,a=[];
js.forEach(function(j){{(j.shops||[]).forEach(function(s){{if((s.c||[]).indexOf(cat)>=0&&!(cat==='car'&&fr.test((s.s||'')+' '+s.n)))a.push(s)}})}});
a.sort(function(x,y){{return x.n<y.n?-1:1}});var E=NK.esc,h=a.map(function(s){{return '<tr><td><a href="#" class="mp">'+E(s.n)+'</a><td>'+E(s.s)+'<td>'+E(s.a)+'<td>'+(s.t?'<a href="tel:'+E(s.t)+'">'+E(s.t)+'</a>':'<button class="fp" data-x="'+(s.x||'')+'" data-y="'+(s.y||'')+'">번호 찾기</button>')}}).join('');
document.querySelector('#tb tbody').innerHTML=h;b.parentNode.remove();var c=document.querySelector('.cnt');if(c)c.innerHTML='모두 <b>'+a.length.toLocaleString()+'</b>곳';}})}}}})();</script>"""
    page(path, f"{gu} {cname}", f"{g['name']} {cname} {n:,}곳의 상호·주소·전화번호와 위치를 지도에서 한눈에 — 니즈콕 동네 가게.",
         body, feat="cat", code=code, cat=cat,
         head_title=f"{gu} {cname} 전화번호·위치 {n:,}곳 – {g['sido']} {gu} | 니즈콕",
         crumbs=[("동네 가게", "/dongne/"), (g["name"], f"/dongne/{code}/"), (cname, path)],
         lab=f"{g['name']} · 동네 가게", h1=f"<b>{E(gu)} {E(cname)}</b> 전화번호·위치", thin=n < 5,
         sub=f"{E(cdesc)} {n:,}곳 — 이름이나 주소로 바로 찾고, 전화번호와 지도까지 한 번에.", script=script)


# ---------------- 약국 ----------------
_ptiles = {}


def ptile(a, b):
    k = f"t_{a}_{b}"
    if k not in _ptiles:
        _ptiles[k] = (local(f"pharmacy/{k}.json") or {}).get("items", [])
    return _ptiles[k]


def pharm_of(g):
    b = g["bbox"]
    items = []
    for a in range(int(b[1] * 10) - 0, int(b[3] * 10) + 1):
        for c in range(int(b[0] * 10), int(b[2] * 10) + 1):
            items += ptile(a, c)
    gu = g["gu"]
    out, seen = [], set()
    for it in items:
        if it["id"] in seen:
            continue
        if in_bbox(b, it["y"], it["x"]) and gu.split()[0] in it.get("a", ""):
            seen.add(it["id"])
            out.append(it)
    out.sort(key=lambda x: x["n"])
    return out


_er = None


def er_of(g):
    global _er
    if _er is None:
        _er = (local("pharmacy/er.json") or {}).get("items", [])
    return [e for e in _er if in_bbox(g["bbox"], e["y"], e["x"]) and g["gu"].split()[0] in e.get("a", "")]


DAYN = ["월", "화", "수", "목", "금", "토", "일", "공휴일"]


def hfmt(h):
    if not h or "-" not in h:
        return ""
    a, b = h.split("-")
    return f"{a[:2]}:{a[2:]}~{b[:2]}:{b[2:]}"


def week_txt(h):
    """요일별 시간을 같은 시간끼리 묶는다: 월~금 09:00~21:00 · 토 09:00~14:30"""
    parts, i = [], 0
    days = [hfmt(h[k]) if k < len(h) else "" for k in range(7)]
    while i < 7:
        j = i
        while j + 1 < 7 and days[j + 1] == days[i]:
            j += 1
        if days[i]:
            parts.append(f"{DAYN[i]}{'~' + DAYN[j] if j > i + 1 else ('·' + DAYN[j] if j == i + 1 else '')} {days[i]}")
        i = j + 1
    if len(h) > 7 and hfmt(h[7]):
        parts.append(f"공휴일 {hfmt(h[7])}")
    return " · ".join(parts)


def build_pharmacy(g, ph, er):
    code, gu = g["code"], g["gu"]
    path = f"/pharmacy/{code}/"
    meta = local("pharmacy/meta.json") or {}
    hol = meta.get("holidays", [])
    rows = []
    for it in ph:
        h = it.get("h") or []
        week = week_txt(h)
        kind = "달빛어린이병원" if it.get("k") == "k" else "약국"
        rows.append(f'<tr data-h="{E(json.dumps(h))}"><td class="c st"><span class="tag off">확인 중</span></td><td class="nm">{E(it["n"])}'
                    f'{" <span class=tag>달빛어린이병원</span>" if kind != "약국" else ""}</td><td class="td"></td>'
                    f'<td class="ad">{E(it.get("a", ""))}<br><small class="muted">{E(week)}</small></td>'
                    f'<td class="ph"><a href="tel:{E(it.get("t", ""))}">{E(it.get("t", ""))}</a></td></tr>')
    body = (f'<div class="tools"><div class="seg" id="sg"><button class="on" data-v="open">지금 문 연 곳</button><button data-v="all">전체</button></div>'
            f'<input class="q" placeholder="약국 이름·동 이름" data-filter="#tb"><span class="cnt" id="cn">{len(ph)}곳</span></div>'
            f'<div class="tw"><table class="t" id="tb"><thead><tr><th class="c">지금</th><th>이름</th><th>오늘 운영</th><th>주소 · 요일별 시간</th><th>전화</th></tr></thead>'
            f'<tbody>{"".join(rows)}</tbody></table></div>'
            f'<p class="note">국립중앙의료원 자료({E(meta.get("updated", ""))} 기준)입니다. 명절·연휴에는 운영 시간이 자주 바뀌니 꼭 전화로 확인하고 방문하세요.</p>')
    if er:
        body += f'<div class="sec" style="margin-top:34px">{sh(gu, "응급실 운영 기관")}<div class="tw"><table class="t"><thead><tr><th>이름</th><th>주소</th><th>전화</th><th>구분</th></tr></thead><tbody>'
        body += "".join(f'<tr><td class="nm">{E(e["n"])}</td><td class="ad">{E(e.get("a", ""))}</td><td class="ph"><a href="tel:{E(e.get("t", ""))}">{E(e.get("t", ""))}</a></td><td class="muted">{E(e.get("d", ""))}</td></tr>' for e in er)
        body += "</tbody></table></div></div>"
    script = """<script>(function(){var H=%s;var d=new Date(),k=d.getFullYear()+'-'+('0'+(d.getMonth()+1)).slice(-2)+'-'+('0'+d.getDate()).slice(-2);
var di=H.indexOf(k)>=0?7:(d.getDay()+6)%%7,m=d.getHours()*60+d.getMinutes(),mode='open';
function mm(s){return +s.slice(0,2)*60+ +s.slice(2,4)}
var rows=NK.$$('#tb tbody tr');rows.forEach(function(tr){var h=JSON.parse(tr.getAttribute('data-h')||'[]'),t=h[di]||'',st='off',lb='쉬는 날',td='오늘 쉼';
if(t&&t.indexOf('-')>0){var p=t.split('-'),a=mm(p[0]),b=mm(p[1]);if(b<=a)b+=1440;td=p[0].slice(0,2)+':'+p[0].slice(2)+'~'+p[1].slice(0,2)+':'+p[1].slice(2);
if(m>=a&&m<b){st=b-m<=60?'warn':'on';lb=b-m<=60?'곧 마감':'영업 중'}else{lb=m<a?'영업 전':'영업 끝'}}
tr.setAttribute('data-o',st==='off'?'0':'1');tr.querySelector('.st').innerHTML='<span class="tag '+st+'">'+lb+'</span>';tr.querySelector('.td').textContent=td});
function show(){var n=0;rows.forEach(function(tr){var ok=mode==='all'||tr.getAttribute('data-o')==='1';tr.hidden=!ok;if(ok)n++});document.getElementById('cn').innerHTML=(mode==='open'?'지금 문 연 곳 <b>':'모두 <b>')+n+'</b>곳'}
NK.$$('#sg button').forEach(function(b){b.onclick=function(){NK.$$('#sg button').forEach(function(x){x.classList.remove('on')});b.classList.add('on');mode=b.getAttribute('data-v');show()}});show()})();</script>""" % json.dumps(hol)
    page(path, f"{gu} 문 연 약국", f"{g['name']} 지금 문 연 약국 {len(ph)}곳과 달빛어린이병원·응급실. 요일별·공휴일 운영 시간과 전화번호를 한눈에 확인하세요.", body,
         feat="pharmacy", code=code, thin=len(ph) < 3, head_title=f"{gu} 문 연 약국·공휴일 약국·응급실 – {g['sido']} {gu} | 니즈콕",
         crumbs=[("문 연 약국", "/pharmacy/"), (g["name"], path)], lab=f"{g['name']} · 문 연 약국",
         h1=f"<b>{E(gu)}</b> 지금 문 연 약국", sub="지금 시간 기준으로 영업 중인 곳을 먼저 보여 드립니다. 밤·주말·공휴일에도 바로 확인하세요.", script=script)


# ---------------- 주유소 ----------------
_gas_index = None


def gas_code(g):
    global _gas_index
    if _gas_index is None:
        _gas_index = (local("gas/index.json") or {}).get("list", [])
    gu = g["gu"].split()[0]
    for e in _gas_index:
        if e.get("lv") == "sgg" and e.get("n") == gu and e.get("sn") == g["sido"]:
            return e["c"]
    best = None
    for e in _gas_index:
        b = e.get("b")
        if e.get("lv") == "sgg" and b and in_bbox(b, g["lat"], g["lng"]):
            area = (b[2] - b[0]) * (b[3] - b[1])
            if best is None or area < best[0]:
                best = (area, e["c"])
    return best[1] if best else None


def build_gas(g):
    code, gu = g["code"], g["gu"]
    gc = gas_code(g)
    st = (local(f"gas/a/{gc}.json") or {}).get("st", []) if gc else []
    if not st:
        return None
    path = f"/gas/{code}/"
    idx = local("gas/index.json") or {}
    avg = idx.get("avg", {}).get(gc[:2], {})
    st = sorted(st, key=lambda s: s.get("p", {}).get("B027") or 99999)
    rows = []
    for s in st:
        p = s.get("p", {})
        cells = "".join(f'<td class="num" data-f="{k}">{p[k]:,}원</td>' if p.get(k) else f'<td class="num muted" data-f="{k}">–</td>' for k, _ in GAS_FUEL)
        rows.append(f'<tr data-p="{E(json.dumps(p))}"><td class="c rk"></td><td class="nm">{E(s["n"])}</td><td class="muted">{E(GAS_BRAND.get(s.get("b", ""), s.get("b", "")))}</td>'
                    f'{cells}<td class="ad">{E(s.get("a", ""))}</td></tr>')
    avgs = " · ".join(f'{n} <b>{avg[k][0]:,.0f}원</b>' for k, n in GAS_FUEL if avg.get(k))
    body = (f'<div class="card pad" style="margin-bottom:16px"><span class="muted">{E(avg.get("n", g["sido"]))} 평균</span> &nbsp; {avgs}</div>'
            f'<div class="tools"><div class="seg" id="fu">' + "".join(f'<button data-f="{k}"{" class=on" if k == "B027" else ""}>{n}</button>' for k, n in GAS_FUEL) +
            f'</div><input class="q" placeholder="주유소 이름·주소" data-filter="#tb"><span class="cnt">{len(st)}곳 · 싼 순서</span></div>'
            f'<div class="tw"><table class="t" id="tb"><thead><tr><th class="c">순위</th><th>주유소</th><th>상표</th>' +
            "".join(f'<th class="num">{n}</th>' for _, n in GAS_FUEL) + f'<th>주소</th></tr></thead><tbody>{"".join(rows)}</tbody></table></div>'
            f'<p class="note">한국석유공사 오피넷 가격({E(idx.get("updated", ""))} 기준, 하루 세 번 새로 받음)입니다. 실제 가격은 주유소에서 다를 수 있습니다.</p>')
    script = """<script>(function(){var f='B027';function run(){var tb=document.querySelector('#tb tbody'),rs=NK.$$('tr',tb);
rs.sort(function(a,b){var x=JSON.parse(a.getAttribute('data-p'))[f]||1e9,y=JSON.parse(b.getAttribute('data-p'))[f]||1e9;return x-y});
var i=0;rs.forEach(function(r){tb.appendChild(r);var has=JSON.parse(r.getAttribute('data-p'))[f];r.querySelector('.rk').textContent=has?++i:'';
NK.$$('[data-f]',r).forEach(function(td){td.style.fontWeight=td.getAttribute('data-f')===f?'700':'';td.style.color=td.getAttribute('data-f')===f&&i<=3&&has?'#17924F':''})})}
NK.$$('#fu button').forEach(function(b){b.onclick=function(){NK.$$('#fu button').forEach(function(x){x.classList.remove('on')});b.classList.add('on');f=b.getAttribute('data-f');run()}});run()})();</script>"""
    cheapest = next((s for s in st if s.get("p", {}).get("B027")), None)
    desc = f"{g['name']} 주유소 {len(st)}곳의 오늘 휘발유·경유·LPG 가격을 싼 순서로." + (f" 오늘 휘발유 최저가 {cheapest['n']} {cheapest['p']['B027']:,}원." if cheapest else "")
    page(path, f"{gu} 주유소 최저가", desc, body, feat="gas", code=code, thin=len(st) < 3,
         head_title=f"{gu} 주유소 기름값 최저가 – 휘발유·경유·LPG | 니즈콕", crumbs=[("주유소 최저가", "/gas/"), (g["name"], path)],
         lab=f"{g['name']} · 주유소", h1=f"<b>{E(gu)}</b> 주유소 최저가", sub="오늘 가격 기준으로 싼 곳부터. 휘발유·경유·고급휘발유·LPG를 골라 보세요.", script=script)
    return st


# ---------------- 행사 ----------------
def events_of(g):
    out, seen = [], set()
    for aid in g["ids"]:
        for e in (local(f"events/ev_{aid}.json") or {}).get("ev", []):
            if e.get("id") in seen or str(e.get("e", "99999999")) < TODAY:
                continue
            seen.add(e.get("id"))
            out.append(e)
    out.sort(key=lambda e: (str(e.get("s", "")) > TODAY, str(e.get("e", ""))))
    return out


def ev_cards(evs):
    h = []
    for e in evs:
        im = f' style="background-image:url({E(e["img"])})"' if e.get("img") else ""
        on = str(e.get("s", "")) <= TODAY
        h.append(f'<div class="evc"><div class="im"{im}></div><div class="tx"><span class="tag {"on" if on else ""}" style="margin-bottom:6px">{"진행 중" if on else "예정"}</span>'
                 f'<b>{E(e.get("t", ""))}</b><span>{ymd(e.get("s", ""))} ~ {ymd(e.get("e", ""))}<br>{E(e.get("p", ""))}'
                 f'{"<br>☎ " + E(e["tel"]) if e.get("tel") else ""}</span></div></div>')
    return "".join(h)


def build_events(g, evs):
    if not evs:
        return
    code, gu = g["code"], g["gu"]
    path = f"/events/{code}/"
    body = (f'<div class="tools"><span class="cnt">진행 중·예정 <b>{len(evs)}</b>건</span></div><div class="ev" style="flex-wrap:wrap">{ev_cards(evs)}</div>'
            '<p class="note">한국관광공사·공연예술통합전산망 자료입니다. 일정은 바뀔 수 있으니 주최 측에 확인해 주세요.</p>')
    page(path, f"{gu} 축제·행사", f"{g['name']} 진행 중이거나 열릴 예정인 축제·공연·전시 {len(evs)}건. 날짜·장소·문의 전화를 한눈에 보세요.", body,
         feat="events", code=code, thin=len(evs) < 3, head_title=f"{gu} 축제·행사·공연 일정 – {g['sido']} {gu} | 니즈콕",
         crumbs=[("축제·행사", "/events/"), (g["name"], path)], lab=f"{g['name']} · 축제·행사", h1=f"<b>{E(gu)}</b> 축제·행사",
         sub="지금 열리고 있는 행사부터 다가오는 행사까지.")


# ---------------- 로또 ----------------
BALL = lambda n: "#f2b100" if n <= 10 else "#3d8bd9" if n <= 20 else "#e0523f" if n <= 30 else "#8c8f96" if n <= 40 else "#2fae5b"


def balls(ns, bonus=None):
    h = "".join(f'<i style="background:{BALL(n)}">{n}</i>' for n in ns)
    if bonus:
        h += f'<span style="margin:0 4px;color:#999">+</span><i style="background:{BALL(bonus)}">{bonus}</i>'
    return f'<span class="lot">{h}</span>'


def lotto_of(g):
    out, seen = [], set()
    for aid in g["ids"]:
        for w in (local(f"lotto/area_{aid}.json") or {}).get("wins", []):
            k = w["n"] + w.get("a", "")
            if k in seen:
                continue
            seen.add(k)
            out.append(w)
    out.sort(key=lambda w: -w.get("w", 0))
    return out


def build_lotto(g, wins, draw):
    if not wins:
        return
    code, gu = g["code"], g["gu"]
    path = f"/lotto/{code}/"
    rows = "".join(f'<tr><td class="c">{i + 1}</td><td class="nm">{E(w["n"])}</td><td class="num"><b class="g">{w.get("w", 0)}회</b></td>'
                   f'<td class="c muted">{"/".join(str(x) for x in w.get("c", []))}</td><td class="c muted">{w.get("last", "")}회</td><td class="ad">{E(w.get("a", ""))}</td></tr>'
                   for i, w in enumerate(wins[:100]))
    body = ""
    if draw:
        body += f'<div class="card pad" style="margin-bottom:18px;display:flex;gap:18px;align-items:center;flex-wrap:wrap"><b>제{draw[0]}회 당첨번호</b><span class="muted">{draw[1]}</span>{balls(draw[2], draw[3])}<a class="more" href="/lotto/" style="margin-left:auto;font-size:13px">지난 회차 ›</a></div>'
    body += (f'<div class="tools"><input class="q" placeholder="판매점 이름·주소" data-filter="#tb"><span class="cnt">1등 많이 나온 순서</span></div>'
             f'<div class="tw"><table class="t" id="tb"><thead><tr><th class="c">순위</th><th>판매점</th><th class="num">1등</th><th class="c">자동/수동/반자동</th><th class="c">최근 1등</th><th>주소</th></tr></thead><tbody>{rows}</tbody></table></div>'
             '<p class="note">동행복권 1등 당첨 판매점 자료로 셌습니다. 근처 구의 판매점도 함께 보여 드립니다.</p>')
    page(path, f"{gu} 로또 명당", f"{g['name']} 주변 로또 1등 당첨 판매점 순위. 1등 {wins[0].get('w', 0)}회 「{wins[0]['n']}」 등 명당의 주소와 당첨 이력을 확인하세요.", body,
         feat="lotto", code=code, thin=len(wins) < 3, head_title=f"{gu} 로또 명당 – 1등 당첨 판매점 순위 | 니즈콕", crumbs=[("로또 명당", "/lotto/"), (g["name"], path)],
         lab=f"{g['name']} · 로또", h1=f"<b>{E(gu)}</b> 로또 명당", sub="1등이 많이 나온 판매점부터. 최근 당첨번호도 함께.")


# ---------------- 실거래가 ----------------
def deals_of(g):
    j = local(f"deals/{g['code']}.json")
    if not j:
        return [], [], None
    sales, rents = [], []
    for a in j.get("apts", []):
        for s in a.get("s", []):
            sales.append((s[0], a["n"], a.get("u", ""), s[1] / 100, s[2], s[3]))
        for e in a.get("e", []):
            rents.append((e[0], a["n"], a.get("u", ""), e[1] / 100, e[2], e[3], e[4]))
    sales.sort(key=lambda x: -x[0])
    rents.sort(key=lambda x: -x[0])
    return sales, rents, j.get("updated")


def build_deals(g, sales, rents, upd):
    if not sales and not rents:
        return
    code, gu = g["code"], g["gu"]
    path = f"/deals/{code}/"
    srow = "".join(f'<tr><td class="c muted">{ymd(d)}</td><td class="nm">{E(n)}</td><td class="muted">{E(u)}</td><td class="num">{ar:.1f}㎡ <small class="muted">({ar / 3.3058:.0f}평)</small></td>'
                   f'<td class="c">{fl}층</td><td class="num"><b>{won(p)}</b></td></tr>' for d, n, u, ar, fl, p in sales[:ROWS])
    rrow = "".join(f'<tr><td class="c muted">{ymd(d)}</td><td class="nm">{E(n)}</td><td class="muted">{E(u)}</td><td class="num">{ar:.1f}㎡</td><td class="c">{fl}층</td>'
                   f'<td class="num"><b>{"월세" if mo else "전세"}</b> {won(dep)}{" / " + str(mo) + "만" if mo else ""}</td></tr>' for d, n, u, ar, fl, dep, mo in rents[:80])
    body = (f'<div class="tools"><input class="q" placeholder="아파트 이름·동 이름" data-filter=".dt"><span class="cnt">매매 <b>{len(sales):,}</b>건 · 전월세 <b>{len(rents):,}</b>건</span></div>'
            f'<div class="sec">{sh("최근", "매매 거래")}<div class="tw"><table class="t dt"><thead><tr><th class="c">계약일</th><th>아파트</th><th>동</th><th class="num">전용면적</th><th class="c">층</th><th class="num">거래가</th></tr></thead><tbody>{srow}</tbody></table></div></div>'
            f'<div class="sec">{sh("최근", "전세·월세")}<div class="tw"><table class="t dt"><thead><tr><th class="c">계약일</th><th>아파트</th><th>동</th><th class="num">전용면적</th><th class="c">층</th><th class="num">보증금 / 월세</th></tr></thead><tbody>{rrow}</tbody></table></div></div>'
            f'<p class="note">국토교통부 실거래가 공개시스템 자료({E(upd or "")} 기준)입니다. 신고 뒤 취소된 거래가 남아 있을 수 있습니다.</p>')
    top = sales[0] if sales else None
    desc = f"{g['name']} 아파트 실거래가 — 매매 {len(sales):,}건·전월세 {len(rents):,}건." + (f" 최근 거래 {top[1]} {top[3]:.0f}㎡ {won(top[5])}원({ymd(top[0])})." if top else "")
    page(path, f"{gu} 아파트 실거래가", desc, body, feat="deals", code=code, thin=len(sales) + len(rents) < 5, head_title=f"{gu} 아파트 실거래가 – 매매·전세·월세 최근 거래 | 니즈콕",
         crumbs=[("아파트 실거래가", "/deals/"), (g["name"], path)], lab=f"{g['name']} · 실거래가", h1=f"<b>{E(gu)}</b> 아파트 실거래가",
         sub="최근 계약된 매매와 전세·월세를 날짜 순서로. 아파트 이름으로 바로 찾아보세요.")


# ---------------- 지원금 ----------------
_burl = None


def benefit_url(i):
    global _burl
    if _burl is None:
        _burl = {}
        d = os.path.join(DATA, "benefit")
        for f in os.listdir(d) if os.path.isdir(d) else []:
            if f.startswith("d_"):
                for k, v in (local(f"benefit/{f}") or {}).items():
                    if isinstance(v, dict) and v.get("url"):
                        _burl[k] = v["url"]
    return _burl.get(i) or f"https://www.gov.kr/portal/rcvfvrSvc/dtlEx/{i}"


def build_benefit(g):
    code, gu = g["code"], g["gu"]
    rows = (local(f"benefit/l_{code}.json") or {}).get("rows", [])
    srows = (local(f"benefit/s_{code[:2]}.json") or {}).get("rows", [])
    if not rows and not srows:
        return 0
    path = f"/benefit/{code}/"

    def tb(rs):
        return "".join(f'<tr><td class="nm"><a href="{E(benefit_url(r.get("i", "")))}" target="_blank" rel="noopener">{E(r.get("t", ""))}</a></td>'
                       f'<td class="muted">{E(r.get("f", ""))}</td><td>{E(r.get("s", ""))}</td><td class="muted">{E(r.get("k", ""))}</td></tr>' for r in rs)
    head = '<thead><tr><th>지원 이름</th><th>분야</th><th>내용</th><th>방식</th></tr></thead>'
    body = (f'<div class="tools"><input class="q" placeholder="지원 이름·내용으로 찾기" data-filter=".bt"><span class="cnt">{E(gu)} <b>{len(rows)}</b>건 · {E(g["sido"])} <b>{len(srows)}</b>건</span></div>'
            + (f'<div class="sec">{sh(gu, "지원금·혜택")}<div class="tw"><table class="t bt">{head}<tbody>{tb(rows)}</tbody></table></div></div>' if rows else "")
            + (f'<div class="sec">{sh(SIDO_FULL.get(g["sido"], g["sido"]), "지원금·혜택")}<div class="tw"><table class="t bt">{head}<tbody>{tb(srows)}</tbody></table></div></div>' if srows else "")
            + '<p class="note">행정안전부 보조금24(공공서비스 정보) 자료입니다. 이름을 누르면 정부 안내 페이지에서 신청 방법을 볼 수 있습니다.</p>')
    page(path, f"{gu} 지원금·혜택", f"{g['name']}와(과) {g['sido']}에서 받을 수 있는 지원금·복지 혜택 {len(rows) + len(srows)}건을 분야별로 정리했습니다.", body,
         feat="benefit", code=code, thin=len(rows) + len(srows) < 5, head_title=f"{gu} 지원금·복지 혜택 모음 – {g['sido']} {gu} | 니즈콕",
         crumbs=[("지원금·혜택", "/benefit/"), (g["name"], path)], lab=f"{g['name']} · 지원금", h1=f"<b>{E(gu)}</b> 지원금·혜택",
         sub="우리 구와 시·도에서 주는 지원을 한곳에. 이름을 누르면 신청 안내로 갑니다.")
    return len(rows) + len(srows)


# ---------------- 동네 허브 ----------------
def hub_summary(g, counts, ph, st, evs, wins, sales, nben):
    """동네마다 다른 요약 글 (같은 틀이어도 페이지 글이 달라지게)"""
    gu, sido = g["gu"], g["sido"]
    top = sorted([(n, c) for c, n in counts.items() if n], reverse=True)
    out = []
    if top:
        t3 = ", ".join(f"{CATD[c][1]} {n:,}곳" for n, c in top[:3])
        out.append(f"{E(sido)} {E(gu)}에는 니즈콕 동네 가게 기준 가게 {sum(counts.values()):,}곳이 있고, {E(t3)} 순서로 많습니다.")
    if ph:
        nk = sum(1 for x in ph if x.get("k") == "k")
        out.append(f"약국{'과 달빛어린이병원' if nk else ''}은 {len(ph)}곳이며, 지금 문 연 곳을 시간 기준으로 바로 확인할 수 있습니다.")
    if st:
        pr = [s["p"]["B027"] for s in st if s.get("p", {}).get("B027")]
        if pr:
            avg = (local("gas/index.json") or {}).get("avg", {}).get((gas_code(g) or "00")[:2], {}).get("B027", [0])[0]
            diff = f"으로 {E(sido)} 평균보다 {abs(avg - min(pr)):,.0f}원 {'쌉니다' if min(pr) <= avg else '비쌉니다'}" if avg else "입니다"
            out.append(f"주유소 {len(st)}곳 중 오늘 휘발유 최저가는 {min(pr):,}원{diff}.")
    if sales:
        d, n, u, ar, fl, p = sales[0]
        out.append(f"최근 아파트 매매는 {ymd(d)} {E(n)} 전용 {ar:.0f}㎡ {won(p)}원 거래이고, 모두 {len(sales):,}건의 매매 기록이 있습니다.")
    if wins:
        out.append(f"로또 1등이 가장 많이 나온 판매점은 「{E(wins[0]['n'])}」({wins[0].get('w', 0)}회)입니다.")
    if evs:
        out.append(f"지금 열리고 있거나 곧 열릴 행사는 {len(evs)}건입니다.")
    if nben:
        out.append(f"{E(gu)}와 {E(sido)}에서 받을 수 있는 지원금·혜택은 {nben}건을 모아 두었습니다.")
    return " ".join(out)


def build_hub(g, counts, ph, st, evs, wins, sales, nben):
    code, gu = g["code"], g["gu"]
    path = f"/dongne/{code}/"
    cats = "".join(f'<a class="cat" href="/dongne/{code}/{c}/">{ico(c)}<div><b>{E(CATD[c][1])}</b><small>{counts.get(c, 0):,}곳</small></div></a>' for c, _, _ in CATS if counts.get(c))
    left = f'<div class="sec rv">{sh(gu, "동네 가게")}<div class="cats c4">{cats}</div></div>'
    boxes = ""
    if st:
        top = [s for s in st if s.get("p", {}).get("B027")][:5]
        boxes += (f'<div class="card box rv"><h3>{ico("gas")}<b>휘발유</b> 싼 주유소<a href="/gas/{code}/">전체 {len(st)}곳 ›</a></h3><ul class="li">' +
                  "".join(f'<li><span>{E(s["n"])}</span><span class="r"><b>{s["p"]["B027"]:,}</b>원</span></li>' for s in top) + "</ul></div>")
    if ph:
        boxes += (f'<div class="card box rv" style="margin-top:14px"><h3>{ico("pharm")}<b>문 연 약국</b><a href="/pharmacy/{code}/">지금 확인 ›</a></h3>'
                  f'<p style="margin:0" class="muted">{E(gu)} 약국·달빛어린이병원 <b class="g">{len(ph)}</b>곳의 오늘 운영 시간을 지금 시간 기준으로 보여 드립니다.</p></div>')
    if wins:
        boxes += (f'<div class="card box rv" style="margin-top:14px"><h3>{ico("lotto")}<b>로또</b> 명당<a href="/lotto/{code}/">순위 ›</a></h3><ul class="li">' +
                  "".join(f'<li><span>{E(w["n"])}</span><span class="r s">1등 <b class="g">{w.get("w", 0)}</b>회</span></li>' for w in wins[:3]) + "</ul></div>")
    summ = hub_summary(g, counts, ph, st, evs, wins, sales, nben)
    hub = f'<p class="txt rv" style="margin:0 0 26px">{summ}</p><div class="hub"><div>{left}'
    if sales:
        hub += (f'<div class="sec rv">{sh("최근", "아파트 실거래", ("전체 보기", f"/deals/{code}/"))}<div class="tw"><table class="t" style="min-width:520px"><tbody>' +
                "".join(f'<tr><td class="c muted">{md(d)}</td><td class="nm">{E(n)}</td><td class="num">{ar:.0f}㎡</td><td class="c muted">{fl}층</td><td class="num"><b>{won(p)}</b></td></tr>' for d, n, u, ar, fl, p in sales[:7]) +
                "</tbody></table></div></div>")
    hub += f'</div><div>{boxes}'
    if nben:
        hub += f'<a class="card box rv" style="display:block;margin-top:14px" href="/benefit/{code}/"><h3>{ico("benefit")}<b>지원금·혜택</b></h3><p style="margin:0" class="muted">{E(gu)}·{E(g["sido"])}에서 받을 수 있는 지원 <b class="g">{nben}</b>건 ›</p></a>'
    hub += "</div></div>"
    if evs:
        hub += f'<div class="sec rv" style="margin-top:10px">{sh(gu, "축제·행사", ("전체 " + str(len(evs)) + "건", f"/events/{code}/"))}<div class="ev">{ev_cards(evs[:6] if len(evs) >= 6 else evs[:3] if len(evs) >= 3 else evs)}</div></div>'
    total = sum(counts.values())
    hub += (f'<div class="sec rv"><div class="appb"><img src="/img/logo.png" alt=""><div><h3><b>{E(gu)} 생활정보</b>, 휴대폰에서는 앱으로</h3>'
            f'<p>단지 앞 버스·지하철 도착, 내 차 주차 위치, 가까운 공중화장실까지 — 다니면서 쓰는 기능은 니즈콕 앱에 있습니다.</p></div>'
            f'<a class="btn" href="{PLAY}" rel="noopener">플레이스토어에서 받기</a></div></div>')
    page(path, f"{g['name']} 생활정보", f"{g['name']} 지금 문 연 약국, 주유소 최저가, 동네 가게 {total:,}곳 전화번호·위치, 아파트 실거래가, 축제·행사, 지원금까지 한곳에서.",
         hub, feat="hub", code=code, head_title=f"{g['sido']} {gu} 생활정보 – 문 연 약국·주유소 최저가·동네 가게 | 니즈콕",
         crumbs=[("동네 가게", "/dongne/"), (g["name"], path)], lab="우리 동네 생활정보",
         h1=f"<b>{E(g['sido'])} {E(gu)}</b> 생활정보", sub=f"가게 {total:,}곳부터 약국·주유소·실거래가·행사까지, 내게 필요한 것만 골라 보세요.")


# ---------------- 기능 첫 화면 (동네 고르기) ----------------
def sido_list(regs, feat, ok=None):
    by = defaultdict(list)
    for g in regs:
        if ok is None or g["code"] in ok:
            by[g["sido"]].append(g)
    pre = "dongne" if feat == "dongne" else feat
    return '<div class="sido">' + "".join(
        f'<div class="sn">{E(s)}</div><div class="gl">' + "".join(f'<a href="/{pre}/{g["code"]}/">{E(g["gu"])}</a>' for g in gs) + "</div>"
        for s, gs in by.items()) + "</div>"


FEAT_TEXT = {
    "dongne": ("우리 동네 가게, 업종별 전화번호·위치", "병원·약국·세탁소·미용실·학원·철물점까지 전국 동네 가게를 업종별로 정리했습니다. 동네를 고르면 업종별 가게 목록과 주소, 전화번호, 지도를 바로 볼 수 있습니다."),
    "pharmacy": ("지금 문 연 약국, 밤·주말·공휴일에도", "지금 시간 기준으로 영업 중인 약국과 달빛어린이병원, 응급실 운영 기관을 동네별로 보여 드립니다. 요일별·공휴일 운영 시간도 함께 확인하세요."),
    "gas": ("오늘 기름값, 싼 주유소부터", "한국석유공사 오피넷 가격을 하루 세 번 받아 휘발유·경유·고급휘발유·LPG 가격을 싼 순서로 보여 드립니다."),
    "deals": ("우리 동네 아파트, 최근 실거래가", "국토교통부 실거래가 공개시스템의 아파트 매매와 전세·월세 거래를 동네별로 최근 순서대로 정리했습니다."),
    "events": ("우리 동네 축제·공연·전시", "한국관광공사 행사 정보와 공연 자료를 모아 지금 열리고 있거나 곧 열리는 행사를 동네별로 보여 드립니다."),
    "benefit": ("받을 수 있는 지원금·혜택", "보조금24의 공공서비스 정보에서 우리 구·시·도가 주는 지원을 골라 분야별로 정리했습니다."),
    "lotto": ("로또 당첨번호와 동네 명당", "동행복권 1등 당첨 판매점 자료로 동네별 명당 순위를 만들고, 최근 당첨번호도 함께 보여 드립니다."),
}


def build_feat_index(regs, feat, ok, extra=""):
    k, n, ic, d = FEATD[feat]
    t1, t2 = FEAT_TEXT[feat]
    body = (f'<div class="card pad" style="display:flex;align-items:center;gap:16px;margin-bottom:28px;flex-wrap:wrap">{ico(ic)}'
            f'<div style="flex:1;min-width:200px"><b style="font-size:15px">내 동네로 바로 가기</b><br><span class="muted">한 번 고르면 다음에도 기억해 둡니다.</span></div>'
            f'<a class="btn g" href="#" data-pick>동네 고르기</a></div>{extra}'
            f'<div class="sec">{sh("전국", "동네 목록")}{sido_list(regs, feat, ok)}</div><div class="txt"><p>{E(t2)}</p></div>')
    page(f"/{feat}/", n, t2, body, feat=feat, head_title=f"{n} – 전국 동네별 | 니즈콕", crumbs=[(n, f"/{feat}/")],
         lab=n, h1=f"<b>{E(t1.split(',')[0])}</b>{',' + E(t1.split(',', 1)[1]) if ',' in t1 else ''}", sub=E(d))


def build_lotto_index(regs, ok, draws):
    last = draws[-10:][::-1] if draws else []
    rows = "".join(f'<tr><td class="c"><b>{d[0]}회</b></td><td class="c muted">{d[1]}</td><td>{balls(d[2], d[3])}</td>'
                   f'<td class="num">{won(round(d[4][0][1] / 10000)) + "원" if d[4] and d[4][0][1] else "–"}</td><td class="c">{d[4][0][0] if d[4] else ""}명</td></tr>' for d in last)
    extra = f'<div class="sec">{sh("최근", "당첨번호")}<div class="tw"><table class="t"><thead><tr><th class="c">회차</th><th class="c">추첨일</th><th>당첨번호</th><th class="num">1등 1인당</th><th class="c">1등</th></tr></thead><tbody>{rows}</tbody></table></div></div>' if rows else ""
    build_feat_index(regs, "lotto", ok, extra)


# ---------------- 앱 기능별 소개 페이지 (12-12 대표님: 서비스마다 검색에 따로 나오게) ----------------
# (주소, 이름, 아이콘, 검색 제목, 설명, 큰 제목 굵은 부분, 큰 제목 나머지, 할 수 있는 것, 묻고 답하기)
SERVICES = [
    ("bus", "실시간 버스 도착", "bus", "실시간 버스 도착 정보 – 버스 위치·정류장 도착 시간 | 니즈콕",
     "우리 단지 앞 정류장 버스가 몇 분 뒤 오는지 실시간으로. 전국 시내버스 도착 정보와 노선, 정류장 위치를 니즈콕 한 화면에서 보세요.",
     "단지 앞 버스", ", 몇 분 뒤 오나",
     ["가장 가까운 정류장의 버스 도착 시간을 실시간으로", "노선을 누르면 지금 버스가 어디쯤 오는지 한눈에", "자주 타는 정류장·노선을 홈 첫 화면에 고정", "휴대폰 바탕화면 위젯으로 앱을 켜지 않고 확인"],
     [("전국 어디서나 되나요?", "서울·경기·인천·부산 등 공공 버스 정보가 제공되는 전국 시내버스를 보여 드립니다."),
      ("정류장을 직접 찾아야 하나요?", "집이나 지금 위치를 기준으로 가까운 정류장을 자동으로 찾아 드립니다.")]),
    ("subway", "지하철 도착·노선도", "subway", "지하철 노선도·실시간 도착 시간·환승 경로 | 니즈콕",
     "가까운 역 지하철이 몇 분 뒤 오는지, 어디서 갈아타는지까지. 수도권·부산 등 광고 없는 깔끔한 노선도와 출발→도착 경로를 니즈콕에서.",
     "지하철", ", 몇 분 뒤·어디서 환승",
     ["가까운 역 다음 열차를 분 단위로(놓치지 않게 내림 표시)", "출발역→도착역, 몇 호선·어디서 갈아타는지 경로 안내", "광고 없는 깔끔한 도식 노선도", "옆 역을 눌러 그 역 도착 정보도 바로"],
     [("노선도에 광고가 나오나요?", "아니요. 니즈콕 노선도는 광고 없이 깔끔하게 볼 수 있습니다."),
      ("처음 가는 길도 알 수 있나요?", "출발역과 도착역만 고르면 갈아타는 역과 노선을 순서대로 보여 드립니다.")]),
    ("weather", "날씨·미세먼지", "weather", "오늘 날씨·미세먼지 – 시간별·주간 날씨 예보 | 니즈콕",
     "지금 우리 동네 날씨와 미세먼지, 시간별·주간 예보, 생활 지수까지 한 화면에. 가족이 사는 지역 날씨도 저장해 두고 바로 보세요.",
     "우리 동네 날씨", ", 여기서 끝",
     ["지금 기온·하늘·강수 확률과 시간별 예보", "일주일 이상 주간 예보", "미세먼지·초미세먼지와 자외선 등 생활 지수", "부모님 댁·여행지 등 다른 지역 날씨 저장"],
     [("날씨 앱을 따로 깔아야 하나요?", "니즈콕 날씨 화면 하나로 예보·미세먼지·생활 지수를 모두 볼 수 있게 만들었습니다.")]),
    ("toilet", "가까운 공중화장실", "toilet", "공중화장실 위치 찾기 – 가까운 개방 화장실 | 니즈콕",
     "급할 때 지금 위치에서 가장 가까운 공중화장실을 바로. 전국 공중화장실 위치와 개방 시간, 길안내를 니즈콕에서 찾으세요.",
     "가까운 공중화장실", ", 급할 때 바로",
     ["열자마자 가장 가까운 한 곳을 크게, 바로 길안내", "개방 시간 확인 — 닫힌 곳은 아래로", "전국 공중화장실 위치", "휴대폰 앱 아이콘을 꾹 눌러 바로가기"],
     [("전국 어디서나 되나요?", "지자체가 공개한 전국 공중화장실 위치를 바탕으로 찾아 드립니다.")]),
    ("parking", "공영주차장·내 차 위치", "parking", "가까운 공영주차장 찾기·내 차 주차 위치 기록 | 니즈콕",
     "근처 공영주차장 위치와 요금, 운영 시간을 지도에서. 아파트 지하주차장에서 내 차를 어디 댔는지 한 번 눌러 기록해 두세요.",
     "공영주차장", "과 내 차 주차 위치",
     ["가까운 공영주차장의 요금·운영 시간·위치", "「여기 세웠어요」 한 번으로 내 차 위치 기록", "아파트 지하주차장 층·구역 메모", "바탕화면 위젯에서 바로 기록"],
     [("내 차 위치는 어떻게 기록하나요?", "차에서 내릴 때 위젯이나 앱에서 「여기 세웠어요」를 누르면 됩니다.")]),
    ("charger", "전기차 충전소", "charger", "가까운 전기차 충전소 – 급속·완속, 지금 비어 있는 곳 | 니즈콕",
     "우리 동네 전기차 충전소 위치와 급속·완속 충전기, 지금 사용 가능한 곳을 지도에서 확인하세요.",
     "전기차 충전소", ", 지금 비어 있는 곳",
     ["가까운 충전소 위치를 지도로", "급속·완속 구분", "충전기 사용 가능 여부", "길안내 연결"],
     [("어떤 충전소가 나오나요?", "환경부 공개 자료의 전국 공용 충전소를 보여 드립니다.")]),
    ("traffic", "실시간 교통·CCTV", "traffic", "실시간 교통 상황·도로 CCTV – 우리 동네 정체 구간 | 니즈콕",
     "출근길 막히는지 지금 바로. 원활·서행·정체 색 도로와 교통 CCTV, 이웃 제보로 우리 동네 교통 상황을 확인하세요.",
     "실시간 교통", ", 지금 막히나",
     ["원활·서행·정체를 색 도로로", "가까운 교통 CCTV 영상", "사고·공사 이웃 제보", "자주 가는 길 저장"],
     [("CCTV는 어디 것이 나오나요?", "공공기관이 공개한 도로 교통 CCTV를 보여 드립니다.")]),
    ("trash", "쓰레기 배출·분리수거", "recycle", "쓰레기 배출 요일·분리수거 방법 – 우리 동네 기준 | 니즈콕",
     "오늘 버려도 되는지, 무엇을 어떻게 분리배출하는지. 우리 동네 쓰레기 배출 요일과 분리수거 방법을 니즈콕에서.",
     "쓰레기 배출", ", 오늘 버려도 되나",
     ["우리 동네 생활·음식물·재활용 배출 요일", "품목별 분리배출 방법 검색", "대형 폐기물 신고 안내", "배출일 알림"],
     [("동네마다 다르지 않나요?", "지자체 공개 자료로 시·군·구별 배출 요일을 보여 드립니다.")]),
    ("school", "학교 생활", "school", "학교 급식 식단표·시간표·학사일정 – 우리 아이 학교 생활 | 니즈콕",
     "오늘 급식 메뉴, 이번 주 시간표, 방학·시험 학사일정까지. 우리 아이 학교를 한 번 골라 두면 니즈콕에서 매일 바로 확인됩니다.",
     "학교 생활", ", 급식·시간표·학사일정",
     ["오늘·이번 주 급식 식단표와 알레르기 표시", "학년·반 시간표", "방학·시험·행사 학사일정", "여러 자녀 학교를 함께 저장"],
     [("어느 학교까지 되나요?", "나이스(교육정보) 자료가 있는 전국 초·중·고등학교를 볼 수 있습니다.")]),
    ("baby", "육아 정보", "baby", "야간 소아과·달빛어린이병원·수유실 찾기 – 육아 정보 | 니즈콕",
     "밤에 아이가 아플 때 갈 곳부터 수유실, 놀이터, 어린이집·유치원, 예방접종, 육아 지원금까지 우리 동네 육아 정보를 한곳에.",
     "우리 동네 육아", ", 필요한 곳 한곳에",
     ["밤·주말 진료 소아과와 달빛어린이병원", "가까운 수유실·놀이터", "어린이집·유치원 찾기", "예방접종·육아 지원금 안내"],
     [("밤에 아이가 아프면 어디로 가나요?", "지금 진료 중인 달빛어린이병원과 응급실을 가까운 순서로 보여 드립니다.")]),
    ("medical", "의료·안전", "hosp", "응급실 실시간 병상·야간 진료 병원 찾기 | 니즈콕",
     "응급실 실시간 빈 병상, 밤·주말 진료 병원, 아이 진료, 문 연 약국까지. 급할 때 필요한 의료·안전 정보를 니즈콕에서.",
     "의료·안전", ", 급할 때 갈 곳",
     ["응급실 실시간 빈 병상", "밤·주말·공휴일 진료 병의원", "달빛어린이병원 등 아이 진료", "지금 문 연 약국"],
     [("응급실 병상 정보는 실시간인가요?", "국립중앙의료원 공개 자료로 응급실 가용 병상을 보여 드립니다.")]),
    ("culture", "우리동네 문화", "culture", "이번 주말 공연·전시·축제 일정·도서관 – 우리동네 문화 | 니즈콕",
     "이번 주말 뭐 하지? 우리 동네 공연·전시·축제와 도서관, 문화 강좌, 영화관까지 동네 문화 정보를 한곳에서.",
     "우리동네 문화", ", 이번 주말 뭐 하지",
     ["지금 열리는 공연·전시·축제", "가까운 도서관과 운영 시간", "문화 강좌·체험", "문화누리카드 사용처"],
     [("어떤 행사가 나오나요?", "한국관광공사·문화 공공 자료의 행사 정보를 동네별로 보여 드립니다.")]),
    ("pet", "반려동물", "pet", "24시 동물병원·애견미용·반려동물 동반 여행지 찾기 | 니즈콕",
     "가까운 동물병원과 24시 동물병원, 애견미용·펫호텔·용품점, 반려동물 동반 여행지까지. 우리 아이 수첩도 니즈콕에서.",
     "우리 동네 반려동물", ", 필요한 곳 한곳에",
     ["동물병원·24시 동물병원", "애견미용·펫호텔·용품점", "반려동물 동반 여행지", "우리 아이 수첩(접종·기록)"],
     [("24시 동물병원도 나오나요?", "네, 밤에 진료하는 동물병원을 가까운 순서로 보여 드립니다.")]),
    ("schedule", "일정·달력", "schedule", "달력 위젯·일정 관리 – 휴대폰 바탕화면 달력 | 니즈콕",
     "일정 있는 날이 표시되는 작은 달력과 그날 일정을 한눈에. 휴대폰 바탕화면 달력 위젯으로 앱을 켜지 않고 확인하세요.",
     "일정·달력", ", 바탕화면에서 바로",
     ["일정 있는 날이 표시되는 월 달력", "다가오는 일정을 첫 화면 맨 위에", "바탕화면 달력 위젯", "기념일 계산·알림"],
     [("일정 없이 달력만 써도 되나요?", "네, 일정이 없어도 바탕화면 달력 위젯으로 쓸 수 있습니다.")]),
    ("community", "동네 이야기", "board", "아파트 단지 소통방·동네 커뮤니티 – 동네 이야기 | 니즈콕",
     "우리 단지 주민끼리, 우리 동네 이웃끼리, 전국 누구와도. 나눔·소식·추천을 주고받는 니즈콕 동네 이야기.",
     "동네 이야기", ", 이웃과 소통",
     ["우리 단지 주민끼리 소통방", "아파트·주택 이웃이 함께하는 우리 동네", "전국톡", "니즈콕 새 소식"],
     [("글은 누구나 볼 수 있나요?", "네, 글 보기는 로그인 없이 누구나 할 수 있습니다.")]),
]
SVCD = {s[0]: s for s in SERVICES}


def build_services():
    links = lambda me: "".join(f'<a href="/{k}/">{ico(ic)}{E(n)}</a>' for k, n, ic, *_ in SERVICES if k != me)
    for k, n, ic, t, desc, h_b, h_r, can, faq in SERVICES:
        lis = "".join(f"<li>{E(x)}</li>" for x in can)
        qa = "".join(f'<h3 style="font-size:15px;margin:16px 0 3px">{E(q)}</h3><p style="margin:0">{E(a)}</p>' for q, a in faq)
        body = (f'<div class="card pad" style="display:flex;align-items:center;gap:18px;margin-bottom:32px;flex-wrap:wrap"><img src="/img/i/{ic}.png" alt="{E(n)}" style="width:76px;height:76px">'
                f'<div style="flex:1;min-width:220px"><b style="font-size:16px">{E(n)}</b><br><span class="muted">{E(desc)}</span></div>'
                f'<a class="btn" href="/app/">PC에서 바로 쓰기</a><a class="btn g" href="{PLAY}" rel="noopener">앱 설치하기</a></div>'
                f'<div class="sec rv">{sh("이런 걸", "할 수 있어요")}<div class="txt"><ul>{lis}</ul></div></div>'
                f'<div class="sec rv">{sh("자주 묻는", "질문")}<div class="txt">{qa}</div></div>'
                f'<div class="sec rv">{sh("니즈콕", "다른 기능", ("전체 기능", "/features/"))}<div class="mg">{links(k)}</div></div>')
        ld = [{"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in faq]}]
        page(f"/{k}/", n, desc, body, feat=k, head_title=t, crumbs=[("전체 기능", "/features/"), (n, f"/{k}/")],
             lab="니즈콕 기능", h1=f"<b>{E(h_b)}</b>{E(h_r)}", sub=E(desc), ld=ld)
    # 전체 기능 모음
    tiles = "".join(f'<a class="ft" href="/{k}/" data-mylink="/{k}/{{c}}/">{ico(ic)}<b>{E(n)}</b><span>{E(d)}</span></a>' for k, n, ic, d in FEATS)
    tiles += "".join(f'<a class="ft" href="/{k}/">{ico(ic)}<b>{E(n)}</b><span>{E(dsc.split(".")[0])}</span></a>' for k, n, ic, _, dsc, *_ in SERVICES)
    tiles += f'<a class="ft" href="/postcode.html">{ico("post")}<b>우편번호 찾기</b><span>도로명·지번 주소로 우편번호</span></a>'
    d = "실시간 버스 도착, 지하철 노선도, 문 연 약국, 응급실 병상, 주유소 최저가, 공중화장실, 공영주차장, 학교 급식 식단표까지 — 니즈콕 기능 전체."
    page("/features/", "니즈콕 전체 기능", d, f'<div class="feat">{tiles}</div>', feat="features",
         head_title="니즈콕 기능 – 실시간 버스 도착·지하철 노선도·문 연 약국", crumbs=[("전체 기능", "/features/")],
         lab="니즈콕", h1="<b>필요한 것만</b> 골라 콕", sub=E(d))


# ---------------- 첫 화면 ----------------
def build_home(regs):
    tiles = (f'<a class="ft big" href="/dongne/" data-mylink="/dongne/{{c}}/">{ico("search")}<div><em>전국 {sum(g["count"] for g in regs):,}곳</em><b>동네 가게</b><span>병원·세탁소·미용실·학원 전화번호와 위치</span></div></a>'
             f'<a class="ft big" href="/pharmacy/" data-mylink="/pharmacy/{{c}}/">{ico("pharm")}<div><em>지금 시간 기준</em><b>문 연 약국</b><span>밤·주말·공휴일 약국과 달빛어린이병원·응급실</span></div></a>')
    for k, n, ic, d in FEATS[2:]:
        tiles += f'<a class="ft" href="/{k}/" data-mylink="/{k}/{{c}}/">{ico(ic)}<b>{E(n)}</b><span>{E(d)}</span></a>'
    tiles += f'<a class="ft" href="/postcode.html">{ico("post")}<b>우편번호 찾기</b><span>도로명·지번 주소로 우편번호</span></a>'
    body = (f'<div class="sec rv">{sh("PC에서 쓰는", "니즈콕")}<div class="feat">{tiles}</div></div>'
            f'<div class="sec rv"><div class="appb"><img src="/img/logo.png" alt=""><div><h3><b>다니면서 쓰는 기능</b>은 앱에서</h3>'
            '<p>단지 앞 버스 도착, 지하철 몇 분 뒤, 내 차 주차 위치, 가까운 공중화장실, 바탕화면 위젯까지 — 휴대폰에서는 니즈콕 앱으로.</p></div>'
            f'<a class="btn" href="{PLAY}" rel="noopener">플레이스토어에서 받기</a></div></div>'
            f'<div class="sec rv">{sh("니즈콕", "기능 바로가기", ("전체 기능", "/features/"))}<div class="mg">'
            + "".join(f'<a href="/{k}/">{ico(ic)}{E(n)}</a>' for k, n, ic, *_ in SERVICES) + '</div></div>'
            f'<div class="sec rv">{sh("전국", "동네 바로가기")}{sido_list(regs, "dongne")}</div>')
    hero = ('<section class="hero"><div class="wrap"><div><span class="k">우리 동네 생활정보 · 니즈콕</span>'
            '<h1><b>우리 동네</b>,<br>필요한 것만 <b>콕</b></h1>'
            '<p>버스·지하철 실시간 도착부터 지금 문 연 약국, 주유소 최저가,<br>아파트 실거래가, 축제·행사, 지원금까지.<br>필요한 것만 골라 콕 — 니즈콕을 PC에서도.</p>'
            f'<div class="acts"><a class="btn g" href="/dongne/" data-mylink="/dongne/{{c}}/">우리 동네 보기</a><a class="btn" href="{PLAY}" rel="noopener">앱 설치하기</a></div></div>'
            '<div class="card pick"><h3><b>동네</b>를 골라 주세요</h3><p>한 번 고르면 다음에 와도 기억해 둡니다.</p>'
            '<select id="selSido" aria-label="시·도"></select><select id="selGu" aria-label="시·군·구"></select>'
            '<button class="btn g" id="goGu" type="button">이 동네 생활정보 보기</button></div></div></section>')
    script = ""  # 넘기기는 모든 페이지 공통 REDIR 로 (12-09)
    ld = [{"@context": "https://schema.org", "@type": "WebSite", "name": "니즈콕", "url": SITE + "/"},
          {"@context": "https://schema.org", "@type": "MobileApplication", "name": "니즈콕", "operatingSystem": "ANDROID", "applicationCategory": "LifestyleApplication",
           "offers": {"@type": "Offer", "price": "0", "priceCurrency": "KRW"}, "url": PLAY,
           "description": "실시간 버스 도착, 지하철 도착 시간·노선도, 문 연 약국, 주유소 최저가, 날씨, 공중화장실, 내 차 주차 위치, 아파트 실거래가",
           "featureList": ["버스 실시간 도착", "지하철 실시간 도착·노선도", "길찾기", "문 연 약국", "주유소 최저가", "날씨·미세먼지", "공중화장실 찾기", "내 차 주차 위치", "아파트 실거래가", "축제·행사", "지원금·혜택", "학교 생활", "동네 가게"]}]
    # page() 는 제목 띠를 따로 그리므로 hero 를 본문 앞에 직접 넣는다
    URLS.append("/")
    page("/__home_tmp/", "니즈콕", "", body, feat="home")
    URLS.remove("/__home_tmp/")
    p = os.path.join(OUT, "__home_tmp", "index.html")
    doc = open(p, encoding="utf-8").read()
    shutil.rmtree(os.path.dirname(p))
    doc = doc.replace("<main>", hero + "<main>", 1)
    # 12-12 대표님: 대문(needzkok.com)으로 들어온 사람은 PC도 앱 소개 화면(/app/, 태블릿 틀)으로.
    #  휴대폰·태블릿·폴드 펼침은 /app/ 에서 바로 앱 화면이 뜬다. 검색 로봇과 ?site=1 은 이 대문 그대로 본다.
    #  기능별·동네별 페이지는 검색해서 들어온 사람이 찾던 내용을 바로 보도록 넘기지 않는다 (PC 기준).
    home_redir = """<script>(function(){var q=location.search;if(/bot|crawl|spider|yeti|daum|bing|google/i.test(navigator.userAgent)||/[?&]site=1/.test(q))return;location.replace('/app/'+q)})();</script>"""
    assert REDIR in doc
    doc = doc.replace(REDIR, home_redir, 1)
    t = "니즈콕 – 실시간 버스 도착 · 지하철 노선도 · 문 연 약국"
    desc = "실시간 버스 도착 정보, 광고 없는 지하철 노선도, 지금 문 연 약국, 주유소 최저가, 공영주차장까지 니즈콕에서."
    doc = re.sub(r"<title>.*?</title>", f"<title>{E(t)}</title>", doc, count=1)
    doc = re.sub(r'(<meta name="description" content=")[^"]*', r"\g<1>" + E(desc), doc, count=1)
    doc = re.sub(r'(<meta property="og:title" content=")[^"]*', r"\g<1>" + E(t), doc, count=1)
    doc = re.sub(r'(<meta property="og:description" content=")[^"]*', r"\g<1>" + E(desc), doc, count=1)
    doc = doc.replace(f'{SITE}/__home_tmp/', f'{SITE}/')
    doc = doc.replace('<link rel="stylesheet" href="/site.css', "".join(f'<script type="application/ld+json">{json.dumps(x, ensure_ascii=False)}</script>' for x in ld) + script + '<link rel="stylesheet" href="/site.css', 1)
    open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(doc)


# ---------------- 실행 ----------------
VER = NOW.strftime("%m%d%H%M")


def main():
    os.makedirs(OUT, exist_ok=True)
    # 정적 파일
    shutil.copy(os.path.join(ROOT, "site", "static", "site.css"), os.path.join(OUT, "site.css"))
    shutil.copy(os.path.join(ROOT, "site", "static", "site.js"), os.path.join(OUT, "site.js"))
    os.makedirs(os.path.join(OUT, "img", "i"), exist_ok=True)
    for f in os.listdir(os.path.join(ROOT, "assets", "icons")):
        if f.endswith(".png"):
            shutil.copy(os.path.join(ROOT, "assets", "icons", f), os.path.join(OUT, "img", "i", f))
    shutil.copy(os.path.join(ROOT, "brand", "favicon.png"), os.path.join(OUT, "img", "favicon.png"))
    shutil.copy(os.path.join(ROOT, "brand", "Icon-192.png"), os.path.join(OUT, "img", "logo.png"))
    shutil.copy(os.path.join(ROOT, "brand", "Icon-512.png"), os.path.join(OUT, "img", "og.png"))

    rd = os.path.join(ROOT, "site", "static", "root")  # 검색엔진 소유 확인 파일 등
    for f in os.listdir(rd) if os.path.isdir(rd) else []:
        shutil.copy(os.path.join(rd, f), os.path.join(OUT, f))

    regs = load_regions()
    by = defaultdict(list)
    for g in regs:
        by[g["sido"]].append([g["code"], g["gu"]])
    json.dump([{"s": s, "g": v} for s, v in by.items()], open(os.path.join(OUT, "regions.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))

    draws = (local("lotto/draws.json") or {}).get("draws", [])
    draw = draws[-1] if draws else None
    ok = defaultdict(set)
    todo = [g for g in regs if not LIMIT or g["code"] in LIMIT]
    for i, g in enumerate(todo):
        shops = shops_of(g)
        counts = {}
        for c, _, _ in CATS:
            lst = [s for s in shops if c in s.get("c", []) and not (c == "car" and FUEL_RE.search(f'{s.get("s", "")} {s["n"]}'))]
            lst.sort(key=lambda s: s["n"])
            counts[c] = len(lst)
            if lst:
                build_cat(g, c, lst)
        ph = pharm_of(g)
        if ph:
            build_pharmacy(g, ph, er_of(g))
            ok["pharmacy"].add(g["code"])
        st = build_gas(g)
        if st:
            ok["gas"].add(g["code"])
        evs = events_of(g)
        build_events(g, evs)
        if evs:
            ok["events"].add(g["code"])
        wins = lotto_of(g)
        build_lotto(g, wins, draw)
        if wins:
            ok["lotto"].add(g["code"])
        sales, rents, upd = deals_of(g)
        build_deals(g, sales, rents, upd)
        if sales or rents:
            ok["deals"].add(g["code"])
        nben = build_benefit(g)
        if nben:
            ok["benefit"].add(g["code"])
        build_hub(g, counts, ph, st, evs, wins, sales, nben)
        print(f"[{i + 1}/{len(todo)}] {g['name']} 가게 {len(shops):,} 약국 {len(ph)} 주유소 {len(st or [])} 행사 {len(evs)} 거래 {len(sales)}", flush=True)

    done = {g["code"] for g in todo}
    built = [g for g in regs if g["code"] in done]
    build_feat_index(built, "dongne", None)
    for f in ("pharmacy", "gas", "events", "deals", "benefit"):
        build_feat_index(built, f, ok[f])
    build_lotto_index(built, ok["lotto"], draws)
    build_services()
    build_home(built)

    # 검색엔진용
    with open(os.path.join(OUT, "sitemap.xml"), "w", encoding="utf-8") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n')
        day = NOW.strftime("%Y-%m-%d")
        for u in sorted(set(URLS)):
            f.write(f"<url><loc>{SITE}{u}</loc><lastmod>{day}</lastmod></url>\n")
        f.write("</urlset>\n")
    open(os.path.join(OUT, "robots.txt"), "w").write(f"#DaumWebMasterTool:73e22e10ce1167620a566c6bff2298491c315b5fe0b2ef89d625cd192df9b625:4uCzzLUqxujtcV2gmf/uxw==\nUser-agent: *\nAllow: /\nDisallow: /app/\nDisallow: /board.html\nDisallow: /stats.html\nDisallow: /checkup/\nSitemap: {SITE}/sitemap.xml\n")
    print("페이지", len(set(URLS)), "개 →", OUT)


if __name__ == "__main__":
    main()
