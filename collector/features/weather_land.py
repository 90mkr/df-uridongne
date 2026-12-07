# 날씨 하늘 띠 「땅 그림」 10장 받아 두기 (12-07 대표님: 동화풍 파스텔 아파트 단지 판으로 전부 교체)
# 이미 받아 둔 그림은 다시 받지 않는다. 받은 그림은 다듬어 assets/icons/w/land_*.webp 로 옮긴다.
import os, urllib.request

B = 'https://d8j0ntlcm91z4.cloudfront.net/user_3Mh8NDdSOu4pV2ngA5DPAqDOygz/'
L = {
    'winter_day': 'hf_20261207_082758_6c9b7c9b-bf85-412c-8318-e6f3b0bdbe45',
    'winter_night': 'hf_20261207_082957_d376b555-98e5-407b-bbc0-9dc5255f8896',
    'spring_day': 'hf_20261207_082954_3dc5d351-c22a-42b9-bf0a-43b2161a9c19',
    'spring_night': 'hf_20261207_082956_eb9cc3bf-0dac-4a3b-873b-c895713bc9b6',
    'summer_day': 'hf_20261207_082954_e9fa824f-4522-4195-a52d-aee6484edabf',
    'summer_night': 'hf_20261207_082955_bab42260-a957-4ac2-a18b-5bc8caa9d0ab',
    'autumn_day': 'hf_20261207_082954_624b1a2c-3515-4094-ac44-ea32b5622eae',
    'autumn_night': 'hf_20261207_082953_dd74c7b6-4d4d-4530-b52d-c8e83920bc09',
    'snow_day': 'hf_20261207_082958_1fa78d2b-bbd5-4c9e-a6f8-d084678631bc',
    'snow_night': 'hf_20261207_082957_8ee473b1-9be2-4b17-a9ff-b3caa7511354',
}
out = 'web/data/weather/land1207'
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
