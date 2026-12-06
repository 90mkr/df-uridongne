# 날씨 하늘 띠 「땅 그림」 10장 한 번 받아 두기 (12-06 대표님: 계절·낮밤·눈 땅 그림)
# 이미 받아 둔 그림은 다시 받지 않는다. 받은 그림은 날씨 방이 다듬어 앱 그림으로 옮긴다.
import os, urllib.request

B = 'https://d8j0ntlcm91z4.cloudfront.net/user_3Mh8NDdSOu4pV2ngA5DPAqDOygz/'
L = {
    'spring_day': 'hf_20261206_132414_5092662f-bcd4-4c9f-ac5e-0340a111d289',
    'spring_night': 'hf_20261206_132522_0443d664-2a77-4bab-ae29-d65c6b5af678',
    'summer_day': 'hf_20261206_132520_f7479554-8a29-4596-9b08-5c85d29ae0f7',
    'summer_night': 'hf_20261206_132518_a325bc36-4a26-4655-b563-04f8f1b66678',
    'autumn_day': 'hf_20261206_132519_6d5cfd7c-a90f-4d0d-9efd-96bfca487334',
    'autumn_night': 'hf_20261206_132519_d02ec790-b43a-4a1c-a216-743c665de741',
    'winter_day': 'hf_20261206_132519_817e6bc8-233e-4578-b00a-366cf153efaa',
    'winter_night': 'hf_20261206_132521_20da8dcd-96c6-4112-aba9-3686c33e28e9',
    'snow_day': 'hf_20261206_132522_971f9e35-c57f-4496-9d8b-09b447b38a90',
    'snow_night': 'hf_20261206_132518_afca1d1f-c20b-4478-bd41-4d8309e84659',
}
out = 'web/data/weather/land'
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
