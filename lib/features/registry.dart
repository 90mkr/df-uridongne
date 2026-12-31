// 기능 등록부 (본부 방만 고침)
// 기능 방이 새 기능을 만들면 본부 방에 「등록 요청」을 남기고, 본부 방이 여기에 한 줄 넣는다.
import '../core/feature.dart';
import '../core/nav.dart' show isIOS;
import '../core/remote.dart';
import 'alarm/feature.dart';
import 'anniv/feature.dart';
import 'baby/feature.dart';
import 'schedule/feature.dart';
import 'benefit/feature.dart';
import 'board/feature.dart';
import 'bus/feature.dart';
import 'charger/feature.dart';
import 'culture/feature.dart';
import 'deals/feature.dart';
import 'events/feature.dart';
import 'fun/feature.dart';
import 'gas/feature.dart';
import 'handy/feature.dart';
import 'lotto/feature.dart';
import 'medical/feature.dart';
import 'parking/feature.dart';
import 'pharmacy/feature.dart';
import 'pet/feature.dart';
import 'phonebook/feature.dart';
import 'postcode/feature.dart';
import 'roulette/feature.dart';
import 'school/feature.dart';
import 'subway/feature.dart';
import 'toilet/feature.dart';
import 'traffic/feature.dart';
import 'trash/feature.dart';
import 'weather/feature.dart';

// 단지 홈에서 처음부터 「크게 보기」인 칸 (11-26 홈 두 단계). 오늘 바뀌는 정보만 — 나머지는 아래 아이콘 줄.
// today(지금 우리 단지)는 늘 큰 카드. 이용자가 바꾸면 그쪽이 이김.
const kHomeBig = {'f:bus', 'm:gas', 'r:trash', 'm:pet', 'm:schedule'}; // 12-05 달력·일정 큰 칸

// 전체 기능 — 실제로 쓰는 목록은 아래 features (서버 app.json 「off」로 급히 숨긴 기능은 빠짐)
final List<Feature> allFeatures = [
  WeatherFeature(), // 머리 줄: 날씨·미세먼지
  TrashFeature(), // 맨 위: 오늘의 단지 소식
  BusFeature(), // 맨 아래 큰 카드: 단지 앞 버스
  RouletteFeature(), // 맨 아래 큰 카드: 오늘 뭐 먹지? 룰렛 (원판이 카드 밖으로)
  SubwayFeature(), // 맨 아래 큰 카드: 가까운 역 지하철 (시간표 기준)
  MedicalFeature(), // 생활 도구: 의료·안전 (응급실 실시간 빈 병상·아이 진료·병의원·약국, 12-10)
  PharmacyFeature(), // 반쪽: 지금 문 연 약국
  PhonebookFeature(), // 묶음: 동네 전화번호부
  DealsFeature(), // 한 줄: 우리 단지 최근 거래
  ToiletFeature(), // 생활 도구 맨 앞: 가까운 화장실 (급할 때, 11-25)
  PetFeature(), // 생활 도구: 우리 동네 반려동물 (테마 — 안에 칸 목록, 반려동물 방이 대표님 허락으로 등록 11-26)
  BabyFeature(), // 생활 도구: 우리 동네 육아 (테마 — 밤에 아이가 아프면·소아과·수유실·놀이터·어린이집·유치원·접종·지원금, 12-09 지금은 틀만)
  CultureFeature(), // 생활 도구: 우리동네 문화 (테마 — 행사·축제·공연·전시·도서관·강좌·영화관·공공시설·문화누리카드, 12-09 행사부터)
  TrafficFeature(), // 생활 도구: 실시간 교통 (색 도로·CCTV·이웃 제보, 12-09 — 지금은 화면 틀·예시 자료)
  GasFeature(), // 생활 도구
  ChargerFeature(),
  ParkingFeature(), // 생활 도구 + 홈: 가까운 공영주차장
  MyCarFeature(), // 생활 도구 + 홈: 내 차 어디 댔지 (주차장과 따로, 11-25)
  PostcodeFeature(),
  LottoFeature(),
  AnnivFeature(), // 생활 도구 + 홈 한 줄: 다가오는 기념일
  ScheduleFeature(), // 생활 도구: 일정 관리 (달력에 찍히고, 다가오면 첫 화면 소식 맨 위, 12-04)
  AlarmFeature(), // 생활 도구: 시계 앱 알람 넣기
  BoardFeature(), // 우리 단지 이야기 (소식·나눔·자유·업체 추천)
  EventsFeature(), // 생활 도구 + 홈 사진 카드: 주변 행사·축제 (주말엔 「지금 우리 단지」)
  SchoolFeature(), // 생활 도구 + 홈 한 줄(등록한 집만): 우리 아이 학교 생활(급식·시간표·학사일정·학교 정보)
  BenefitFeature(), // 생활 도구 + 커뮤니티 카드: 우리 동네 지원금·혜택 (청년정책 포함, 11-27 등록)
  ChecklistFeature(), // 편의 도구 2번: 체크리스트 (12-13)
  RulerFeature(), // 편의 도구 3번: 화면 자 (12-13)
  LevelFeature(), // 편의 도구 4번: 수평계 (12-13)
  SoundFeature(), // 편의 도구 5번: 소음 측정기 (12-13)
  TimerFeature(), // 편의 도구 6번: 타이머·스톱워치 (12-13)
  CalcFeature(), // 편의 도구 7번: 공학 계산기 (12-13)
  UnitFeature(), // 생활 도구 「편의 도구」 1번: 단위 변환 (12-12)
  FunFeature(), // 생활 도구: 재미 (게임 모음 8개, 12-03 대표님 요청 · 홈 편집에서 끌 수 있음)
];

// 아이폰 앱에서만 빼는 기능 — 복권: 애플 심사 지침 2.3.6 (복권 정보가 있으면 「도박」 → 18세 이상 등급) 12-31 대표님
const kIosOff = {'lotto'};

List<Feature> get features => [for (final f in allFeatures) if (!remoteOff(f.id) && !(isIOS && kIosOff.contains(f.id))) f];

Feature? featureById(String id) => features.where((f) => f.id == id).firstOrNull;
