# 본부께 — 설치·앱 열기 실시간 집계 (대표님 12-06 새벽 지시, 급함)

## 대표님 말씀 (요약)
- 니즈콕 쇼츠를 올렸는데, 플레이 콘솔은 설치 수가 하루~이틀 늦게 잡혀 반응을 바로 못 봄.
- **우리 쪽에 자체 집계를 달아, 설치가 생기면 바로(몇 초 안에) 보이게** 해 달라고 하심.
- 지금 앱은 설치·실행 기록을 전혀 남기지 않음 (firebase_analytics 없음, 실행 때 쓰는 칸도 없음).

## 부탁드리는 것 (공통 손질 — 본부만 고칠 수 있는 곳이라 요청드림)

### 1. 앱: 첫 실행 = 설치 1건, 하루 첫 실행 = 이용자 1명 기록
새 파일 `lib/core/installstat.dart` 를 만들고 `main.dart` 에서 앱이 뜬 뒤 한 번 `logLaunch();` (기다리지 않게 `unawaited`).
초안 코드는 같은 폴더 `stats-1206-installstat.dart.txt` 에 (코드 검사에 걸리지 않게 .txt — 옮길 때 확장자 .dart 로) 넣어 두었습니다.

- 기기마다 아무 뜻 없는 임의 번호 하나만 만듦 (개인정보 없음 — 이름·위치·광고 ID 안 씀).
- 첫 실행: `dn_installs/{기기번호}` 에 `at`(서버 시각) · `day`(YYYYMMDD) · `p`(android/ios) · `v`(앱 버전) · `src`(유입 경로) · `up`(업데이트로 넘어온 기존 사용자면 true)
  - **업데이트로 넘어온 기존 사용자**는 휴대폰에 이미 저장값이 있으니 `up: true` 로 표시 → 「새 설치」 숫자에서 뺌.
- 그날 첫 실행: `dn_opens/{YYYYMMDD_기기번호}` 에 `at` · `day` · `p` (하루 한 번만).
- 실패해도 앱은 그대로 (전부 try/catch).

### 2. 유입 경로 (쇼츠인지 검색인지)
- `pubspec.yaml` 에 `play_install_referrer` 추가 → 안드로이드 첫 실행 때 설치 리퍼러 문자열에서 `utm_source` 값만 `src` 에 넣음.
- 대표님은 유튜브 채널·인스타 프로필 링크를 아래처럼 꼬리표 붙은 주소로 바꾸시면 됨:
  - 유튜브: `https://play.google.com/store/apps/details?id=kr.designfeel.dongne&referrer=utm_source%3Dyoutube`
  - 인스타: `…&referrer=utm_source%3Dinstagram`
  - 꼬리표 없이 스토어에서 검색해 깔면 `google-play` 로 잡힘.

### 3. 규칙 (`firestore.dongne.rules` 에 추가, 콕플 규칙과 합쳐 게시)
```
    // 설치·이용 집계 (12-06): 앱이 만들기만 · 보기는 관리자
    match /dn_installs/{id} {
      allow create: if id.size() <= 24
        && request.resource.data.keys().hasOnly(['at', 'day', 'p', 'v', 'src', 'up'])
        && request.resource.data.at == request.time
        && request.resource.data.day is string && request.resource.data.day.size() == 8
        && request.resource.data.p in ['android', 'ios']
        && request.resource.data.v is string && request.resource.data.v.size() <= 20
        && request.resource.data.src is string && request.resource.data.src.size() <= 40
        && request.resource.data.up is bool;
      allow read, delete: if isAdmin();
    }
    match /dn_opens/{id} {
      allow create: if id.size() <= 34
        && request.resource.data.keys().hasOnly(['at', 'day', 'p'])
        && request.resource.data.at == request.time
        && request.resource.data.day is string && request.resource.data.day.size() == 8
        && request.resource.data.p in ['android', 'ios'];
      allow read, delete: if isAdmin();
    }
```
- 색인: `dn_installs` 의 `day` 오름 + `at` 내림 (오늘 목록), `dn_opens` 는 `day` 하나만이라 자동 색인으로 됨.

### 4. 관리자 화면 `web/stats.html` (needzkok.com/stats.html)
- 초안은 `stats-1206-stats.html` — 그대로 `web/stats.html` 로 옮기시면 됩니다.
- 관리자(dfmail@naver.com 등) 로그인 → 오늘 새 설치 / 최근 1시간 / 오늘 앱 연 사람 / 누적 설치, 시간대별 막대, 방금 들어온 설치 목록(유입 경로 포함). **새로고침 없이 실시간으로 바뀜.**
- 앱 웹 미리보기(needzkok.com)에서 이미 로그인돼 있으면 같은 로그인으로 바로 열림.

## 주의
- 이 기록은 **이 업데이트가 깔린 뒤 설치부터** 잡힙니다. 지금까지의 설치는 플레이 콘솔 숫자로만 봄.
- 플레이 「데이터 보안」 신고: 「앱 활동 — 앱 상호작용(분석용), 기기와 연결 안 됨 수준의 임의 번호」를 추가해야 할 수 있음 — 올리기 전 확인 부탁드립니다.
- 오늘 올리는 정식 업데이트에 같이 실어 주시면 쇼츠 반응을 바로 볼 수 있습니다.
