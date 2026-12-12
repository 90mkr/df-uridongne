# 수도권 도식 노선도 계산 (12-12 대표님: 광고 없는 깔끔한 노선도)
순서: build_graph.py (철도산업정보센터 역 순서 + 좌표) → layout2.py 0.006 1.5 1 0.45 1.0 (환승역 뼈대 SGD 배치) → octi.py 1.0 (가로·세로·45도 칸 맞춤) → render.py octi.json out.png 30 (그림 확인)
남은 일: 강남·교대 일대 몰림, 같은 줄에 겹치는 노선 떼기, 이름표 자리, 앱(어두운 바탕) 그리기

## 부산 (12-12)
환승역이 적어 계산보다 손 배치가 깔끔 — hubs_busan.json 에 환승역·끝역 칸 자리를 적고:
build_region.py busan → layout2.py 0.01 1.0 1 0.8 1.0 → octi.py 1.0 0 hubs_busan.json → export.py busan
(이름이 같은 다른 역은 「이름@호선」: 동해선 좌천)
대구·광주·대전도 같은 순서 (hubs_<권역>.json, 광주·대전은 한 노선이라 두 끝역만)
