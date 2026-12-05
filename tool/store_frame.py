import sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
F = '/home/claude/df-uridongne/assets/fonts/Pretendard-'
W, H = 1320, 2868
GREEN = (2, 122, 78)
items = [
  ('01-home', '우리 동네,', '필요한 것만 콕', '단지 하나만 고르면 생활 정보가 한 화면에'),
  ('02-trash', '오늘은', '무엇을 버리는 날?', '쓰레기·분리수거 요일과 시간을 한눈에'),
  ('03-pharmacy', '지금', '문 연 약국', '밤에도 주말에도 가까운 곳부터'),
  ('04-gas', '내 주변', '가장 싼 주유소', '휘발유·경유·LPG 값을 바로 비교'),
  ('05-weather', '오늘 날씨와', '미세먼지', '우리 단지 기준으로 시간별 예보까지'),
  ('06-phonebook', '동네 가게', '전화번호부', '필요한 가게를 찾아 바로 전화'),
  ('07-toilet', '급할 때', '가까운 화장실', '내 위치에서 가까운 공중화장실'),
]
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
for name, l1, l2, sub in items:
    p = os.path.join(src, name + '.png')
    if not os.path.exists(p):
        continue
    bg = Image.new('RGB', (W, H), (244, 248, 245))
    d = ImageDraw.Draw(bg)
    # 위쪽 글
    f1 = ImageFont.truetype(F + 'Light.otf', 92)
    f2 = ImageFont.truetype(F + 'Bold.otf', 118)
    f3 = ImageFont.truetype(F + 'Regular.otf', 50)
    y = 210
    d.text((W // 2, y), l1, font=f1, fill=(40, 46, 44), anchor='mt')
    y += 128
    d.text((W // 2, y), l2, font=f2, fill=GREEN, anchor='mt')
    y += 170
    d.text((W // 2, y), sub, font=f3, fill=(110, 118, 114), anchor='mt')
    # 화면 (아래로 넘치게)
    sc = Image.open(p).convert('RGB')
    sw = 1040
    sh = int(sc.height * sw / sc.width)
    sc = sc.resize((sw, sh), Image.LANCZOS)
    top = 760
    r = 70
    # 기기 테두리
    bez = 22
    frame = Image.new('RGBA', (sw + bez * 2, sh + bez * 2), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle((0, 0, sw + bez * 2 - 1, sh + bez * 2 - 1), r + bez, fill=(22, 24, 24, 255))
    m = Image.new('L', (sw, sh), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, sh - 1), r, fill=255)
    frame.paste(sc, (bez, bez), m)
    # 그림자
    sh_img = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh_img).rounded_rectangle(((W - sw) // 2 - bez, top - bez + 18, (W + sw) // 2 + bez, top + sh + bez + 18), r + bez, fill=(0, 40, 20, 55))
    sh_img = sh_img.filter(ImageFilter.GaussianBlur(40))
    bg = Image.alpha_composite(bg.convert('RGBA'), sh_img)
    bg.alpha_composite(frame, ((W - sw) // 2 - bez, top - bez))
    bg.convert('RGB').save(os.path.join(out, name + '.png'))
    print('ok', name)
