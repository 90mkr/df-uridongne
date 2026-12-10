"""힉스필드 등에서 뽑은 아이콘 그림을 받아 흰 바탕을 지우고 192px 로 맞춰 assets/icons/<이름>.png 에 넣는다.
목록: requests/icons-fetch.json  {"이름": "그림 주소", ...}  — 「아이콘 받아 넣기」 자동 작업이 돌림 (12-09)."""
import json, re, urllib.request, io, sys
from collections import deque
from PIL import Image

LIST = 'requests/icons-fetch.json'
ICONS = 'lib/core/icons.dart'

def cut(im):
    im = im.convert('RGB'); w, h = im.size; px = im.load()
    d = lambda p: max(255 - p[0], 255 - p[1], 255 - p[2])
    TH = 40
    bg = bytearray(w * h); q = deque()
    for x in range(w):
        for y in (0, h - 1): q.append((x, y))
    for y in range(h):
        for x in (0, w - 1): q.append((x, y))
    while q:
        x, y = q.popleft(); i = y * w + x
        if bg[i] or d(px[x, y]) >= TH: continue
        bg[i] = 1
        for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
            if 0 <= nx < w and 0 <= ny < h and not bg[ny*w+nx]: q.append((nx, ny))
    out = Image.new('RGBA', (w, h)); op = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if bg[y*w+x]:
                a = d((r, g, b)) / TH
                if a <= 0.02: op[x, y] = (0, 0, 0, 0); continue
                # 흰 바탕을 빼고 남은 색 (부드러운 그림자·빛 번짐 유지)
                f = lambda c: max(0, min(255, int(255 - (255 - c) / a)))
                op[x, y] = (f(r), f(g), f(b), int(a * 255 * 0.85))
            else:
                op[x, y] = (r, g, b, 255)
    bb = out.getbbox()
    if bb: out = out.crop(bb)
    s = max(out.size); sq = Image.new('RGBA', (s, s)); sq.paste(out, ((s - out.size[0]) // 2, (s - out.size[1]) // 2))
    return sq.resize((192, 192), Image.LANCZOS)

# ---- 색 맞추기 (12-10 대표님: 「뽑은 아이콘이 늘 색이 안 맞는다, 색값을 미리 체크해 둬라」) ----
# 기준 = 업종 아이콘들의 초록 평균 (색상·채도·밝기). 새 그림의 초록만 이 값으로 옮긴다 (노랑·빨강 같은 다른 색은 그대로).
import colorsys
REF = ['hosp', 'pharm', 'food', 'laundry', 'hair', 'acad', 'hardware', 'repair', 'kids', 'cafe', 'mart', 'bank', 'car', 'flower', 'public', 'realty', 'pet']
TOL = (0.012, 0.06, 0.06)  # 이 안이면 손대지 않음


def green_avg(im):
    hs = []
    for r, g, b, a in im.convert('RGBA').getdata():
        if a > 200:
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s > 0.35 and 0.2 < h < 0.5:
                hs.append((h, s, v))
    if len(hs) < 50:
        return None
    return tuple(sum(x[k] for x in hs) / len(hs) for k in range(3))


def target():
    vals = []
    for n in REF:
        try:
            v = green_avg(Image.open(f'assets/icons/{n}.png'))
            if v: vals.append(v)
        except Exception:
            pass
    return tuple(sum(v[k] for v in vals) / len(vals) for k in range(3)) if vals else (0.365, 0.575, 0.575)


def match_green(im, T):
    cur = green_avg(im)
    if not cur or all(abs(cur[k] - T[k]) <= TOL[k] for k in range(3)):
        return im, cur
    dh, ks, kv = T[0] - cur[0], T[1] / cur[1], T[2] / cur[2]
    im = im.convert('RGBA'); px = im.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = px[x, y]
            if not a: continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 0.22 < h < 0.5 and s > 0.15:
                w = min(1, (s - 0.15) / 0.2)
                h += dh * w; s *= 1 + (ks - 1) * w; v *= 1 + (kv - 1) * w
                px[x, y] = tuple(int(round(c * 255)) for c in colorsys.hsv_to_rgb(h, min(1, s), min(1, v))) + (a,)
    return im, cur


items = json.load(open(LIST, encoding='utf-8'))
T = target()
print('기준 초록', [round(x, 3) for x in T])
src = open(ICONS, encoding='utf-8').read()
for name, url in items.items():
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    im = Image.open(io.BytesIO(urllib.request.urlopen(req, timeout=60).read()))
    if max(im.size) > 900: im.thumbnail((900, 900))
    out, before = match_green(cut(im), T)
    out.save(f'assets/icons/{name}.png', optimize=True)
    print(' ', name, '색', [round(x, 3) for x in before] if before else '초록 없음', '→', [round(x, 3) for x in (green_avg(out) or ())])
    if f"'{name}'" not in src.split('const kColorPng')[1].split('};')[0]:
        src = src.replace("const kColorPng = {\n", f"const kColorPng = {{\n  '{name}', // 입체 아이콘 (12-09 힉스필드)\n", 1)
    print('넣음', name)
open(ICONS, 'w', encoding='utf-8').write(src)
