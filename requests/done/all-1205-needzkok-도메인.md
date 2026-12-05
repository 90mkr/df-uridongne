# 본부께 — 니즈콕 전용 도메인 needzkok.com 연결 (대표님 12-05 구입, 등록처 hosting.kr)

## 정한 것
- 영문 표기는 **needzkok** (NEEDZ + KOK, 「필요한 걸 콕」) 로 통일. 코드 곳곳의 「needskok」(지하철 수집기 이름표 등)도 기회 될 때 needzkok 으로.
- 도메인: **needzkok.com** — 기능별 검색 안내 페이지(needzkok.com/약국 …), 개인정보처리방침, 앱 바로 열기(앱 링크 확인 파일)를 둘 집.
- 검색 노출 계획: 문서 「니즈콕 검색 노출 작업 계획」(https://claude.ai/artifact/HVKxxdNWXvsnVdNLbwh3Kv)

## 본부께 부탁 (공통 — 자동 제작)
1. `build.yml` 웹 만들기의 `--base-href /df-uridongne/` → `/` , 그리고 `build/web/CNAME` 파일에 `needzkok.com` 한 줄.
   (깃허브 저장소 설정 → Pages → Custom domain 에 needzkok.com 을 넣는 것과 **같은 날** 해야 함 — 하나만 바뀌면 미리보기가 깨짐)
2. `.github/shot/shot.py` · check.yml 의 `/df-uridongne/` 주소도 같이.
3. 나중에(앱 바로 열기): `web/.well-known/assetlinks.json` (안드로이드) · `apple-app-site-association` (아이폰).

## 대표님 몫 (날씨 방이 안내드림)
- hosting.kr DNS: needzkok.com A 레코드 4개(185.199.108.153 / 109.153 / 110.153 / 111.153), www CNAME → 90mkr.github.io
- 깃허브 저장소 설정 → Pages → Custom domain = needzkok.com, 「Enforce HTTPS」 켜기 (이 세션은 그 설정을 못 바꿈)
