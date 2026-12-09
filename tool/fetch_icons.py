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

items = json.load(open(LIST, encoding='utf-8'))
src = open(ICONS, encoding='utf-8').read()
for name, url in items.items():
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    im = Image.open(io.BytesIO(urllib.request.urlopen(req, timeout=60).read()))
    if max(im.size) > 900: im.thumbnail((900, 900))
    cut(im).save(f'assets/icons/{name}.png', optimize=True)
    if f"'{name}'" not in src.split('const kColorPng')[1].split('};')[0]:
        src = src.replace("const kColorPng = {\n", f"const kColorPng = {{\n  '{name}', // 입체 아이콘 (12-09 힉스필드)\n", 1)
    print('넣음', name)
open(ICONS, 'w', encoding='utf-8').write(src)
