# 12-12 아이 진료(소아과) 자료 점검 — 송도 기준
import os, json, urllib.request, urllib.parse, re
K = os.environ.get('DATA_GO_KR_KEY', '')
k = K if '%' in K else urllib.parse.quote(K, safe='')
lat, lng = '37.389', '126.640'
def get(u):
    try:
        with urllib.request.urlopen(u, timeout=20) as r: return r.status, r.read().decode('utf-8', 'replace')
    except Exception as e: return 0, str(e)
u1 = f'https://apis.data.go.kr/B551182/hospInfoServicev2/getHospBasisList?serviceKey={k}&pageNo=1&numOfRows=150&dgsbjtCd=11&xPos={lng}&yPos={lat}&radius=5000&_type=json'
s, b = get(u1); print('HIRA', s, len(b)); print(b[:600])
try:
    j = json.loads(b); it = j['response']['body']['items']; it = it['item'] if isinstance(it, dict) else it
    print('HIRA count', len(it) if isinstance(it, list) else it); print([x.get('yadmNm') for x in (it or [])][:10])
except Exception as e: print('HIRA parse', e)
u2 = f'https://apis.data.go.kr/B552657/HsptlAsembySearchService/getHsptlMdcncLcinfoInqire?serviceKey={k}&WGS84_LON={lng}&WGS84_LAT={lat}&pageNo=1&numOfRows=300'
s, b = get(u2); print('NMC', s, len(b)); print(b[:800])
items = re.findall(r'<item>(.*?)</item>', b, re.S); print('NMC count', len(items))
for x in items[:5]: print(re.sub(r'\s+',' ',x)[:300])
