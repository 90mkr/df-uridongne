// 우리 동네 육아 — 칸 목록과 칸마다 이어 붙일 공공 자료 (12-09 대표님: 「틀부터」)
// 지금은 화면 틀만. 칸마다 `src` 의 자료를 붙이면 그 칸의 `ready` 를 true 로 바꾸고 전문 화면을 단다.
// 자료 신청·연결 순서는 plans/육아-자료.md

class BabyTile {
  final String id, name, sub, icon;
  final String intro; // 칸을 열면 맨 위 한 줄 (무엇을 해 주는 칸인지)
  final List<String> shows; // 이 칸에서 보여 줄 것
  final List<String> src; // 붙일 자료 (기관 · 자료 이름)
  final bool ready;
  const BabyTile({required this.id, required this.name, required this.sub, required this.icon, required this.intro, required this.shows, required this.src, this.ready = false});
}

// 순서: 급할 때 찾는 것 → 매일 쓰는 것 → 한 번 알아보는 것
const kBabyTiles = <BabyTile>[
  BabyTile(
    id: 'moon',
    name: '달빛어린이병원',
    sub: '밤·휴일 진료',
    icon: 'night',
    intro: '평일 밤과 주말·공휴일에 아이를 봐 주는 병원이에요.',
    shows: ['지금 문 연 곳을 가까운 순서로', '오늘 진료 끝나는 시간', '전화 한 번에 걸기 · 길찾기'],
    src: ['건강보험심사평가원 병원정보 (소아청소년과)', '국립중앙의료원 병·의원 오늘 진료시간'],
    ready: true,
  ),
  BabyTile(
    id: 'peds',
    name: '소아과',
    sub: '가까운 곳',
    icon: 'hosp',
    intro: '우리 단지 가까운 소아청소년과예요.',
    shows: ['지금 진료 중인지 · 점심시간', '토요일·야간 진료 여부', '전문의 수'],
    src: ['건강보험심사평가원 병원정보 (진료과목: 소아청소년과)', '국립중앙의료원 병·의원 진료시간'],
    ready: true,
  ),
  BabyTile(
    id: 'nursing',
    name: '수유실',
    sub: '기저귀 갈이대',
    icon: 'bottle',
    intro: '밖에서 급할 때 가장 가까운 수유실부터 보여 드려요.',
    shows: ['가장 가까운 한 곳 크게 + 길안내', '아빠도 쓸 수 있는지 · 기저귀 갈이대 · 젖병 소독기', '운영 시간 (닫힌 곳은 아래·흐리게)'],
    src: ['지자체·공공기관 수유실 자료 (전국 단일 자료가 없어 모아서 씀)', '이웃 제보로 채우기'],
  ),
  BabyTile(
    id: 'play',
    name: '놀이터',
    sub: '실내·실외',
    icon: 'slide',
    intro: '아이 데리고 갈 놀이터를 지도로 보여 드려요.',
    shows: ['실내·실외 나눠 보기', '안전점검 결과 (통과한 곳만 고르기)', '오늘 미세먼지·날씨에 맞춰 실내 추천'],
    src: ['행정안전부 어린이놀이시설 정보', '행정안전부 안전정보 통합공개 (놀이시설 점검 결과)'],
    ready: true,
  ),
  BabyTile(
    id: 'daycare',
    name: '어린이집',
    sub: '정원·빈자리',
    icon: 'daycare',
    intro: '우리 단지 둘레 어린이집을 한눈에 비교해요.',
    shows: ['국공립·민간·가정 나눠 보기', '정원과 지금 다니는 아이 수', '통학 차량 · 평가인증'],
    src: ['한국사회보장정보원 어린이집 정보 (어린이집정보공개포털 열쇠 따로)'],
  ),
  BabyTile(
    id: 'kinder',
    name: '유치원',
    sub: '공시정보 비교',
    icon: 'school',
    intro: '유치원 알리미 공시정보로 비교해 드려요.',
    shows: ['국공립·사립 · 학급 수', '방과후 과정 · 급식 · 통학 차량', '교사 수와 근속 연수'],
    src: ['한국교육학술정보원 유치원 공시정보 (유치원 알리미 열쇠 따로)'],
  ),
  BabyTile(
    id: 'vaccine',
    name: '예방접종',
    sub: '접종 병원',
    icon: 'syringe',
    intro: '국가예방접종을 무료로 맞을 수 있는 가까운 병원이에요.',
    shows: ['접종 가능한 백신별로 고르기', '우리 아이 개월 수에 맞는 다음 접종', '보건소 연결'],
    src: ['질병관리청 어린이 국가예방접종 위탁의료기관'],
  ),
  BabyTile(
    id: 'money',
    name: '지원금',
    sub: '출산·육아',
    icon: 'benefit',
    intro: '우리 구에서 받을 수 있는 출산·육아 지원만 골라 보여 드려요.',
    shows: ['부모급여·아동수당·첫만남이용권', '우리 구 출산 축하금', '신청 방법과 마감'],
    src: ['행정안전부 공공서비스(혜택) 정보 — 지원금·혜택 칸과 같은 자료 (이미 승인)'],
  ),
];
