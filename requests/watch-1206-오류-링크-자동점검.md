# 본부께 — 오류·링크 자동 점검 보강 (대표님 12-06 10:06 「오류나 링크 자동체크는?」)

## 지금 있는 것
- 「전국 점검」(probe-check.yml): 매일 06:20·11:50, 대표 동네 20곳을 크롬 미리보기로 열어 기능마다 자료가 나오는지 보고 needzkok.com/checkup/ 에 점검표를 올림.
- 앱 안 「오류·개선 신청」(사용자가 직접 보내는 것).

## 빠진 것 (부탁드리는 것)
### 1. 점검에서 빨간 칸이 나오면 바로 알림
- 전국 점검 결과에 실패가 하나라도 있으면 `dn_admin` 푸시 + dfmail@naver.com 메일: 「⚠ 니즈콕 점검: 약국(부산) 자료 없음 외 2건 — needzkok.com/checkup/」
- 지금은 점검표를 사람이 열어 봐야 알 수 있음.

### 2. 링크 점검 (같은 일에 붙여서 하루 1번)
- needzkok.com 첫 화면, policy/privacy·terms·delete·sources, board.html, postcode.html
- 플레이스토어 주소(kr.designfeel.dongne) — 앱이 내려가거나 주소가 바뀌면 바로 알림
- web/data/<기능>/ 자료 파일이 최근에 새로 모아졌는지(예: 주유소 24시간, 업체 8일 넘게 안 바뀌면 「수집 멈춤」)
- 앱·웹 안의 바깥 링크(카카오맵 넘기기, 유튜브 영상, 정부24 상세) 표본 몇 개 — 404·5xx 면 알림

### 3. 실제 사용자 오류 자동 수집 (앱 업데이트 필요)
- `FlutterError.onError` + `PlatformDispatcher.instance.onError` 로 잡은 오류를 Firestore `dn_errors` 에 하루 기기당 같은 오류 1번만(화면 이름·앱 버전·첫 줄만, 개인정보 없음).
- 규칙: 앱은 만들기만, 보기는 관리자.
- needzkok.com/stats.html(요청 stats-1206)에 「오늘 오류 N건 · 가장 많은 오류 5개」 칸 추가.
- 같은 오류가 하루 10번 넘으면 관리자 푸시.
- (선택) 안드로이드 강제 종료까지 보려면 Firebase Crashlytics — 패키지 추가·데이터 보안 신고 수정 필요.

### 4. 열쇠 만료 (requests/keys-1206 과 같은 알림 길로 합치면 됨)
