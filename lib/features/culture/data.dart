// 우리동네 문화 — 칸 목록과 칸마다 이어 붙일 공공 자료 (12-09 대표님: 「우리동네 문화란을 만들어 행사 넣고」)
// 「행사·축제」 칸은 이미 돌아가는 주변 행사·축제(events) 화면을 연다.
// 나머지 칸은 준비 화면 — 자료를 붙이면 그 칸의 ready 를 true 로 바꾸고 전문 화면을 단다.
// 자료 신청·연결 순서는 plans/문화-자료.md

class CultureTile {
  final String id, name, sub, icon;
  final String intro; // 칸을 열면 맨 위 한 줄
  final List<String> shows; // 이 칸에서 보여 줄 것
  final List<String> src; // 붙일 자료 (기관 · 자료 이름)
  final bool ready;
  const CultureTile({required this.id, required this.name, required this.sub, required this.icon, required this.intro, required this.shows, required this.src, this.ready = false});
}

// 순서: 이번 주 갈 곳 → 늘 가는 곳 → 배우기·빌리기
const kCultureTiles = <CultureTile>[
  CultureTile(
    id: 'events',
    name: '행사·축제',
    sub: '30km 안',
    icon: 'event',
    intro: '우리 단지 둘레에서 열리는 축제·행사예요.',
    shows: ['진행 중·이번 주말 행사', '지도로 보기', '이웃이 알리는 동네 소식'],
    src: ['한국관광공사 행사정보', '전국문화축제표준데이터', '이웃 제보'],
    ready: true,
  ),
  CultureTile(
    id: 'show',
    name: '공연',
    sub: '연극·뮤지컬',
    icon: 'show',
    intro: '우리 동네 공연장에서 하는 공연을 날짜순으로 보여 드려요.',
    shows: ['지금 하는 공연 · 곧 막 올리는 공연', '연극·뮤지컬·클래식·국악·아동 나눠 보기', '무료 공연만 골라 보기', '공연장 길찾기 · 예매 바로가기'],
    src: ['예술경영지원센터 공연예술통합전산망(KOPIS) 공연목록·공연시설', '한국문화정보원 한눈에보는문화정보 (공연·전시)'],
    ready: true,
  ),
  CultureTile(
    id: 'exhibit',
    name: '전시',
    sub: '미술관·박물관',
    icon: 'museum',
    intro: '가까운 박물관·미술관과 지금 하는 전시예요.',
    shows: ['지금 하는 전시 · 끝나는 날', '관람 시간 · 쉬는 날 · 관람료 (어린이·어른)', '오늘 문 열었는지'],
    src: ['전국박물관미술관정보표준데이터', '한국문화정보원 한눈에보는문화정보 (전시)'],
    ready: true,
  ),
  CultureTile(
    id: 'library',
    name: '도서관',
    sub: '쉬는 날·좌석',
    icon: 'library',
    intro: '가까운 도서관이 오늘 여는지부터 보여 드려요.',
    shows: ['오늘 여는지 · 문 닫는 시간 · 쉬는 날', '열람 좌석 수 · 대출 권수·기간', '우리 동네 인기 대출 책', '도서관 강좌'],
    src: ['전국도서관표준데이터', '국립중앙도서관 도서관 정보나루 (인기 대출·소장 여부, 열쇠 따로)'],
    ready: true,
  ),
  CultureTile(
    id: 'class',
    name: '문화강좌',
    sub: '배우기',
    icon: 'class',
    intro: '주민센터·평생학습관·도서관에서 여는 강좌예요.',
    shows: ['지금 접수 중인 강좌 (마감 가까운 순)', '요일·시간 · 수강료 (무료만 보기)', '어린이·어른·어르신 나눠 보기', '신청 바로가기'],
    src: ['전국평생학습강좌표준데이터', '각 지자체 도서관 문화강좌'],
    ready: true,
  ),
  CultureTile(
    id: 'movie',
    name: '영화관',
    sub: '할인 수요일',
    icon: 'movie',
    intro: '가까운 영화관과 요즘 많이 보는 영화예요.',
    shows: ['가까운 영화관 · 길찾기 · 예매 바로가기', '어제 박스오피스 순위', '영화 할인 수요일 알림'],
    src: ['영화진흥위원회 박스오피스 (KOBIS, 열쇠 따로)', '전국 영화상영관 인허가 자료'],
    ready: true,
  ),
  CultureTile(
    id: 'rent',
    name: '공공시설 예약',
    sub: '강당·체육관',
    icon: 'hall',
    intro: '주민이 빌려 쓸 수 있는 공공시설이에요.',
    shows: ['강의실·강당·회의실·체육시설 나눠 보기', '사용료 · 수용 인원', '예약 바로가기 (공유누리)'],
    src: ['행정안전부 공유누리 공공개방자원 정보'],
  ),
  CultureTile(
    id: 'card',
    name: '문화누리카드',
    sub: '쓸 수 있는 곳',
    icon: 'card',
    intro: '문화누리카드로 결제할 수 있는 가까운 가맹점이에요.',
    shows: ['서점·영화관·공연장 등 업종별 가맹점', '받을 수 있는 분 · 신청 방법'],
    src: ['한국문화예술위원회 문화누리카드 가맹점 정보'],
  ),
];

// 문화가 있는 날 (문화요일): 2026년 4월부터 매주 수요일.
// 영화 할인은 매월 둘째·마지막 수요일 오후 5~9시만.
DateTime nextWednesday(DateTime now) {
  final d = DateTime(now.year, now.month, now.day);
  return d.add(Duration(days: (DateTime.wednesday - d.weekday + 7) % 7));
}

bool movieWednesday(DateTime wed) {
  final secondWed = wed.day >= 8 && wed.day <= 14;
  final lastWed = wed.add(const Duration(days: 7)).month != wed.month;
  return secondWed || lastWed;
}
