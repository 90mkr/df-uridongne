# 날씨 하늘 띠 「땅 그림」 10장 받아 두기 (12-07 저녁 대표님: 아파트는 오른쪽에만 모은 판으로 다시)
# 이미 받아 둔 그림은 다시 받지 않는다. 받은 그림은 다듬어 assets/icons/w/land_*.webp 로 옮긴다.
import os, urllib.request

B = 'https://d8j0ntlcm91z4.cloudfront.net/user_3Mh8NDdSOu4pV2ngA5DPAqDOygz/'
L = {
    'winter_day': 'hf_20261207_113424_85f534b0-2187-40b8-99f1-5ff314657c56',
    'winter_night': 'hf_20261207_114319_384e76e3-7a6b-4c0c-bedf-7e04344ec71b',
    'spring_day': 'hf_20261207_114312_de307968-de09-4a72-9b34-9f14a391e17b',
    'spring_night': 'hf_20261207_114318_9b9136c0-bc3d-456c-8940-528470fe3ff0',
    'summer_day': 'hf_20261207_114316_5a2c8228-dbd7-41bf-ad6f-9075efe1325a',
    'summer_night': 'hf_20261207_114317_17b9cb4b-f1af-459a-a076-6ee766208c23',
    'autumn_day': 'hf_20261207_114318_3bfe4c81-0469-482b-b2e2-9e032c01e925',
    'autumn_night': 'hf_20261207_114318_4409a3fc-7534-467e-bfe1-18c6634f0c0c',
    'snow_day': 'hf_20261207_114313_34c92359-1b3b-481e-8b5c-555f1bcab469',
    'snow_night': 'hf_20261207_114317_46ea8e7f-919d-42e1-9ab4-f34cb4f4dc1a',
}
out = 'web/data/weather/land1207b'
os.makedirs(out, exist_ok=True)
for k, f in L.items():
    p = f'{out}/{k}.png'
    if os.path.exists(p):
        continue
    try:
        req = urllib.request.Request(B + f + '.png', headers={'User-Agent': 'Mozilla/5.0'})
        data = urllib.request.urlopen(req, timeout=60).read()
        open(p, 'wb').write(data)
        print('땅 그림', k, len(data))
    except Exception as e:
        print('!! 땅 그림 실패', k, e)

# 12-07 밤 대표님: 홈 맨 위 단지 그림(날씨 하늘을 껐을 때) — 낮고 넓은 판 + 제자리에서만 움직이는 영상
H = {
    'hero_wide.png': 'hf_20261207_141219_7290bea4-975e-4581-a763-29721497596c.png',
    'hero_wide.mp4': 'hf_20261207_142940_bf8ae2a6-a932-42ca-b7a5-89e6eeebf58d.mp4',
}
hout = 'web/data/weather/hero1207'
os.makedirs(hout, exist_ok=True)
for k, f in H.items():
    p = f'{hout}/{k}'
    if os.path.exists(p):
        continue
    try:
        req = urllib.request.Request(B + f, headers={'User-Agent': 'Mozilla/5.0'})
        data = urllib.request.urlopen(req, timeout=120).read()
        open(p, 'wb').write(data)
        print('단지 그림', k, len(data))
    except Exception as e:
        print('!! 단지 그림 실패', k, e)
