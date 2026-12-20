// 「홈 편집」 (본부 방만 고침): 사용자가 단지 홈 카드의 순서를 바꾸고, 안 보고 싶은 카드·생활 도구를 끈다.
// 설정은 이 휴대폰에만 저장 (prefs: home.order · home.hide · home.hideTools)
import 'dart:convert';

import 'package:flutter/material.dart';

import '../features/bus/go_page.dart' show GoBar;
import '../features/trash/row_card.dart' show TrashRowCard;
import '../features/registry.dart';
import 'data.dart';
import 'here.dart';
import 'feature.dart';
import 'theme.dart';
import 'ui.dart';

/// 바뀌면 홈이 다시 그려진다
final homeLayoutTick = ValueNotifier<int>(0);

List<String> _order = [];
Set<String> _hide = {};
Set<String> _on = {}; // 처음엔 꺼져 있는 한 줄 카드(r:) 중 사용자가 켠 것
Map<String, String> _size = {}; // 사용자가 바꾼 크기: big · icon (11-26 홈 두 단계)
bool _loaded = false;

Future<void> loadHomeLayout() async {
  if (_loaded) return;
  _loaded = true;
  try {
    final o = await prefGet('home.order');
    if (o != null && o.isNotEmpty) _order = List<String>.from(jsonDecode(o));
    final h = await prefGet('home.hide');
    if (h != null && h.isNotEmpty) _hide = Set<String>.from(jsonDecode(h));
    final t = await prefGet('home.on');
    if (t != null && t.isNotEmpty) _on = Set<String>.from(jsonDecode(t));
    final z = await prefGet('home.size');
    if (z != null && z.isNotEmpty) _size = Map<String, String>.from(jsonDecode(z));
    _keepSubwayMap();
    // 12-06 대표님: 반려동물 배너가 맨 위 그림 바로 밑에 붙어 있던 것 → 큰 카드들 중 맨 아래로 (한 번만 옮김)
    if (await prefGet('home.petLow') == null) {
      if (_order.remove('m:pet')) _order.insert(_afterLastMain(), 'm:pet');
      await prefSet('home.petLow', '1');
      if (_order.isNotEmpty) await prefSet('home.order', jsonEncode(_order));
    }
  } catch (_) {}
  homeLayoutTick.value++;
}

// 12-07 대표님: 「지하철 노선도」는 처음엔 꺼 둠 — 예전에 이미 홈을 꾸며 둔 분은 보이던 그대로 둔다
void _keepSubwayMap() {
  if (_order.contains('m:subway') && !_hide.contains('m:subway')) _on.add('m:subway');
}

Future<void> _save() async {
  await prefSet('home.order', jsonEncode(_order));
  await prefSet('home.hide', jsonEncode(_hide.toList()));
  await prefSet('home.on', jsonEncode(_on.toList()));
  await prefSet('home.size', jsonEncode(_size));
  homeLayoutTick.value++;
  homeLayoutSaved?.call(homeLayoutJson());
}

/// 홈 배치 한 묶음 (로그인한 분 설정 백업·되살리기, settings_sync.dart)
void Function(Map<String, dynamic>)? homeLayoutSaved;
Map<String, dynamic> homeLayoutJson() => {'order': _order, 'hide': _hide.toList(), 'on': _on.toList(), 'size': _size};
bool get homeLayoutTouched => _order.isNotEmpty || _hide.isNotEmpty || _on.isNotEmpty || _size.isNotEmpty;
Future<void> applyHomeLayout(Map j, {bool sync = false}) async {
  _order = List<String>.from(j['order'] ?? const []);
  _hide = Set<String>.from(j['hide'] ?? const []);
  _on = Set<String>.from(j['on'] ?? const []);
  _size = Map<String, String>.from(j['size'] ?? const {});
  _keepSubwayMap();
  if (sync) return _save(); // 12-20: 홈 카드 ⋮ 「되돌리기」 — 홈 편집과 똑같이 저장(백업 포함)
  final keep = homeLayoutSaved;
  homeLayoutSaved = null; // 되살릴 때는 다시 올리지 않음
  await _save();
  homeLayoutSaved = keep;
}

// 11-26 홈 두 단계: 한 줄 카드(r:)도 처음부터 보임 — 대부분 아이콘 줄에 들어가 홈이 길어지지 않음
// 12-05 대표님: 처음 깔면 열 수 있는 칸은 전부 켜 둠 (끄는 건 쉽고 여는 건 어려움 — 뭐가 있는지 처음부터 보이게)
const _defaultOff = <String>{'m:subway'}; // 12-07 대표님: 지하철 노선도는 처음엔 안 나오게 (홈 편집에서 켤 수 있음) // 예전: 처음엔 꺼 둘 것 (학교: 아이 학교를 등록하면 저절로 켜짐 · 반려동물: 테마 첫 화면에서 켜거나 우리 아이를 등록하면 켜짐)
/// 홈 맨 위 날씨 하늘 띠 켜고 끄기 칸 (12-07 대표님) — 순서 목록에는 없고 맨 위 고정
const kWeatherTopId = 'top:weather';
/// 12-15 대표님: 홈 편집(위젯 설정)에서 아예 빠지는 칸 — 알아서 나오고 빠짐 (문 연 약국: 저녁·주말에만)
const kAutoHome = {'m:pharmacy'};
// 12-15 대표님: 날씨 하늘 띠는 늘 맨 위 (켜고 끄기 없앰 — 예전에 꺼 둔 사람도 다시 보임) · 자동 칸은 끌 수 없음
bool isHidden(String id) => id != kWeatherTopId && !kAutoHome.contains(id) && (_hide.contains(id) || (_defaultOff.contains(id) && !_on.contains(id)));

// ---- 크게 보기 / 아이콘으로 (11-26) ----
// 기본값은 기능 등록부(registry.dart 의 kHomeBig)가 정함: 오늘 바뀌는 정보만 큰 카드, 나머지는 아이콘
bool canBeBig(String id) => !id.startsWith('i:');
bool isBig(String id) {
  if (!canBeBig(id)) return false;
  if (kAutoHome.contains(id)) return true; // 아이콘으로 줄여 둔 적이 있어도 큰 카드로
  final u = _size[id];
  if (u != null) return u == 'big';
  return true; // 12-05 대표님: 크게 볼 수 있는 칸은 처음부터 전부 크게(위젯으로) — 아이콘만 되는 칸(i:)은 아이콘 줄에
}

Future<void> setHomeSize(String id, bool big) async {
  if (big && !canBeBig(id)) return;
  _size[id] = big ? 'big' : 'icon';
  await _save();
}

/// 아이콘 줄 이름 (칸이 좁아 짧게)
const kHomeShort = {'weather': '날씨', 'board': '단지 이야기', 'events': '행사·축제', 'trash': '분리수거', 'pharmacy': '문 연 약국', 'postcode': '택배·우편', 'deals': '최근 거래', 'bus': '버스', 'roulette': '뭐 먹지?', 'school': '학교 생활', 'parking': '주차장', 'mycar': '내 차', 'toilet': '공중화장실', 'charger': '충전소', 'gas': '주유소', 'anniv': '기념일', 'subway': '지하철', 'phonebook': '동네 가게', 'pet': '반려동물', 'lotto': '로또', 'alarm': '알람', 'benefit': '지원금'};

/// 홈 아래 「전체 보기」 → 생활 도구 탭 (셸이 들음)
final homeToolsAsk = ValueNotifier<int>(0);

/// 기능 화면에서 「홈에 보이게」 (예: 학교 등록하면 학교 카드 켜기)
Future<void> setHomeCardOn(String id) async {
  if (!isHidden(id)) return;
  _setOn(id, true);
  if (id == 'm:pet' && _size[id] == null) _size[id] = 'big'; // 반려 배너는 켜면 큰 카드
  if (_order.isNotEmpty && id != kWeatherTopId) {
    _order.remove(id);
    // 12-06 대표님: 반려동물 배너는 큰 카드들 중 맨 아래로, 나머지는 맨 위 카드 바로 아래 (첫 화면에 보이게)
    _order.insert(id == 'm:pet' ? _afterLastMain() : 1.clamp(0, _order.length), id);
  }
  await _save();
}

/// 기능 화면에서 「홈에서 빼기」 (예: 반려동물 테마 첫 화면의 「홈에 띄우기」 끄기)
Future<void> setHomeCardOff(String id) async {
  if (isHidden(id)) return;
  _setOn(id, false);
  await _save();
}

void _setOn(String id, bool v) {
  if (v) {
    _hide.remove(id);
    _on.add(id);
  } else {
    _hide.add(id);
    _on.remove(id);
  }
}

// 「내 차 어디 댔지」 같은 한 줄 카드가 따로 없는 기능의 한 줄 카드 제목·설명
const _rowTitles = {
  'weather': ('오늘', '날씨', '기온·미세먼지 한눈에'),
  'trash': ('오늘', '배출', '오늘 내놓을 쓰레기·분리수거'),
  'lotto': ('로또', '당첨 번호', '이번 회차 번호와 내 번호 맞춰 보기'),
  'postcode': ('택배 조회', '우편번호', '우리 단지 우편번호·택배 조회'), // 12-06 대표님: 「택배 우편번호」 → 「택배 조회 우편번호」
  'alarm': ('알람', '맞추기', '휴대폰 시계 앱에 알람을 넣어 드려요'),
};

class _RowCard extends StatelessWidget {
  final Feature f;
  final Complex c;
  const _RowCard({super.key, required this.f, required this.c});
  @override
  Widget build(BuildContext context) {
    // 12-06 대표님: 「오늘 배출」 카드는 분리수거 화면 「오늘의 배출」 칸처럼 (오늘은 ○○ 배출일이에요 + 시간 + 내일)
    if (f.id == 'trash') return TrashRowCard(c: c, onTap: () => openFeature(context, f));
    final t = _rowTitles[f.id];
    return FutureBuilder<Brief?>(
      future: f.brief(c, DateTime.now()),
      builder: (_, snap) {
        final b = snap.data;
        final sub = b == null ? (t?.$3 ?? '') : [b.bold, b.hot, b.rest].where((x) => x.isNotEmpty).join(' ').trim();
        return MainRowCard(
          icon: f.icon,
          bold: t?.$1 ?? f.name,
          thin: t?.$2 ?? '',
          sub: sub.isEmpty ? (t?.$3 ?? '') : sub,
          subLines: 1,
          trailing: const Icon(Icons.chevron_right_rounded, color: kSub),
          onTap: () => openFeature(context, f),
        );
      },
    );
  }
}

// 12-06 대표님: 반려동물 배너는 맨 위가 아니라 큰 카드들 중 맨 아래 (색도 튀고 매일 볼 정보가 아님)
const _topMain = <String>{};
const _lastMain = {'pet'};

/// 저장된 순서에서 마지막 큰 카드(m:) 바로 뒤 자리
int _afterLastMain() {
  final i = _order.lastIndexWhere((x) => x.startsWith('m:') && x != 'm:pet' && !isHidden(x));
  return i < 0 ? _order.length : i + 1;
}

// 본문 큰 카드 이름 (mainCard 는 기능 이름과 다르게 부름)
// 12-06 대표님: 주차장 카드가 「내 차 어디 댔지」와 같은 이름으로 보여 헷갈림 → 카드 제목 그대로 「주차 어디 하지」
const _mainNames = {'parking': '주차 어디 하지', 'mycar': '내 차 어디 댔지', 'charger': '충전소 찾기', 'gas': '제일 싼 주유소', 'anniv': '다가오는 기념일', 'school': '우리 아이 학교 생활', 'events': '주변 행사·축제', 'board': '우리 단지 이야기', 'pet': '오늘의 반려 생활', 'subway': '지하철 노선도', 'schedule': '달력·일정'};
// 같은 기능이 큰 카드·한 줄 카드 둘로 나올 때 홈 편집에서 헷갈리지 않게 (대표님 11-30 「지하철이 두 개」)
const _cardNames = {'subway': '지하철 시간표'};

/// 홈 한 칸
class HomeBlock {
  final String id; // today · f:<기능> · m:<기능> · r:<기능> · i:<기능>(아이콘만)
  final String name, icon;
  final bool half;
  final Widget Function(BuildContext context) build;
  const HomeBlock(this.id, this.name, this.icon, this.build, {this.half = false});
  String get fid => id.contains(':') ? id.substring(id.indexOf(':') + 1) : id;
}

/// 기본 순서의 홈 칸들 (만들 수 있는 것만)
List<HomeBlock> defaultBlocks(BuildContext context, Complex c, {required Widget Function() today, required Widget Function(Feature f) card}) {
  List<Feature> at(Slot s) => features.where((f) => f.slot == s).toList()..sort((a, b) => a.order.compareTo(b.order));
  final out = <HomeBlock>[];
  for (final f in at(Slot.hero)) {
    out.add(HomeBlock('f:${f.id}', _cardNames[f.id] ?? f.name, f.icon, (_) => card(f)));
  }
  if (at(Slot.hero).isEmpty) out.add(HomeBlock('today', '지금 우리 단지', 'weather', (_) => today()));
  // 켜면 첫 화면 맨 위 카드 바로 아래에 오는 배너형 큰 카드 (반려동물 「오늘의 반려 생활」, 대표님 11-26)
  for (final f in features.where((f) => _topMain.contains(f.id))) {
    final w = f.mainCard(context, baseFor(c, f.id));
    // 12-02 대표님: 단지를 바꿔도 홈 카드가 예전 단지 자료 그대로 → 단지마다 새로 만들게 열쇠를 붙임
    if (w != null) out.add(HomeBlock('m:${f.id}', _mainNames[f.id] ?? f.name, f.icon, (_) => KeyedSubtree(key: ValueKey('m${f.id}${baseFor(c, f.id).id}'), child: w)));
  }
  // 12-01 대표님: 「어디로 가세요?」 길찾기 칸도 홈에 한 칸으로 (버스 화면에 있던 것과 같은 모양·같은 테두리)
  out.add(HomeBlock('w:go', '어디로 가세요? 길찾기', 'bus', (_) => GoBar(key: ValueKey('go${baseFor(c, 'bus').id}'), c: baseFor(c, 'bus'))));
  for (final f in at(Slot.half)) {
    out.add(HomeBlock('f:${f.id}', _cardNames[f.id] ?? f.name, f.icon, (_) => card(f), half: true));
  }
  for (final s in [Slot.section, Slot.wide]) {
    for (final f in at(s)) {
      out.add(HomeBlock('f:${f.id}', _cardNames[f.id] ?? f.name, f.icon, (_) => card(f)));
    }
  }
  int mo(Feature f) => _lastMain.contains(f.id) ? 1 << 20 : f.mainOrder;
  for (final f in [...features]..sort((a, b) => mo(a).compareTo(mo(b)))) {
    if (_topMain.contains(f.id)) continue;
    final w = f.mainCard(context, baseFor(c, f.id));
    // 12-02 대표님: 단지를 바꿔도 홈 카드가 예전 단지 자료 그대로 → 단지마다 새로 만들게 열쇠를 붙임
    if (w != null) out.add(HomeBlock('m:${f.id}', _mainNames[f.id] ?? f.name, f.icon, (_) => KeyedSubtree(key: ValueKey('m${f.id}${baseFor(c, f.id).id}'), child: w)));
  }
  // 한 줄 카드가 따로 없는 기능도 같은 모양 한 줄 카드로 (처음엔 꺼 둠)
  for (final f in features) {
    if (!f.ready || !_rowTitles.containsKey(f.id) || f.mainCard(context, c) != null) continue;
    final t = _rowTitles[f.id]!;
    out.add(HomeBlock('r:${f.id}', '${t.$1} ${t.$2}', f.icon, (_) => _RowCard(key: ValueKey(baseFor(c, f.id).id), f: f, c: baseFor(c, f.id))));
  }
  for (final f in at(Slot.tail)) {
    out.add(HomeBlock('f:${f.id}', _cardNames[f.id] ?? f.name, f.icon, (_) => card(f)));
  }
  // 홈 칸이 없는 기능은 아이콘 줄에만 (예: 화장실·로또·지원금)
  final have = {for (final b in out) b.fid};
  for (final f in [...features]..sort((a, b) => a.order.compareTo(b.order))) {
    if (have.contains(f.id) || f.slot == Slot.header || f.slot == Slot.info) continue;
    out.add(HomeBlock('i:${f.id}', f.name, f.icon, (_) => const SizedBox.shrink()));
  }
  return out;
}

// 처음 깔았을 때(또는 「처음대로」) 홈 기본 순서 — 홈 편집에 보이는 이름 기준.
// 12-07 대표님: 1 버스 · 2 지하철 · 3 문 연 약국 · 4 오늘 배출 · 5 주유소, 나머지는 자주 쓰는 순서 (지하철 노선도는 꺼 둠)
// 목록에 없는 칸은 「다가오는 기념일」 바로 뒤에 원래 순서대로 들어감 (반려 배너는 큰 카드 맨 아래, 12-06)
const kDefaultHomeOrder = [
  '단지 앞 버스', '지하철 시간표', '지금 문 연 약국', '오늘 배출', '제일 싼 주유소',
  '어디로 가세요? 길찾기', '달력·일정', '우리 단지 이야기', '내 차 어디 댔지', '동네 가게',
  '우리 아이 학교 생활', '주변 행사·축제', '주차 어디 하지', '충전소 찾기', '다가오는 기념일',
  '택배 조회 우편번호', '오늘 뭐 먹지?', '로또 당첨 번호', '알람 맞추기', '오늘의 반려 생활',
  '지하철 노선도', // 처음엔 꺼 둠 — 켜면 여기
  '가까운 공중화장실', '지원금·혜택', '재미', // 아이콘 줄
];

List<HomeBlock> _byDefaultOrder(List<HomeBlock> base) {
  final gap = kDefaultHomeOrder.indexOf('다가오는 기념일') + 0.5;
  double key(int i) {
    final b = base[i];
    final k = kDefaultHomeOrder.indexOf(b.name);
    if (k >= 0) return k.toDouble();
    if (b.id == 'today' || base.indexOf(b) == 0) return -1; // 맨 위 고정 칸은 그대로 맨 위
    return gap + i / 1000;
  }
  final idx = List<int>.generate(base.length, (i) => i)..sort((a, b) => key(a).compareTo(key(b)));
  return [for (final i in idx) base[i]];
}

/// 사용자 순서 적용 (새로 생긴 칸은 기본 자리 근처에 끼움). hidden 포함 여부 선택
List<HomeBlock> arrange(List<HomeBlock> base, {bool withHidden = false}) {
  if (_order.isEmpty) {
    final d = _byDefaultOrder(base);
    return withHidden ? d : d.where((b) => !isHidden(b.id)).toList();
  }
  final byId = {for (final b in base) b.id: b};
  final out = <HomeBlock>[];
  for (final id in _order) {
    final b = byId.remove(id);
    if (b != null) out.add(b);
  }
  // 새 칸: 기본 순서에서 바로 앞 칸 뒤에
  for (var i = 0; i < base.length; i++) {
    final b = base[i];
    if (!byId.containsKey(b.id)) continue;
    final prev = i == 0 ? null : base[i - 1].id;
    final at = prev == null ? 0 : out.indexWhere((x) => x.id == prev) + 1;
    out.insert(at.clamp(0, out.length), b);
    byId.remove(b.id);
  }
  return withHidden ? out : out.where((b) => !isHidden(b.id)).toList();
}

// ---- 홈 편집 (홈 화면 그 자리에서: 작은 막대로 줄여 끌어 옮기기 · ⊖ 끄기 · ⊕ 켜기) ----

/// 내 정보 탭 등에서 「홈 편집」을 열어 달라고 할 때 (셸이 홈 탭으로 넘기고, 홈이 편집 모드로)
final homeEditAsk = ValueNotifier<int>(0);

void setHomeOrder(List<HomeBlock> visible, List<HomeBlock> hidden) {
  _order = [for (final b in visible) b.id, for (final b in hidden) b.id];
  _save();
}

void hideBlock(String id, List<HomeBlock> visible, List<HomeBlock> hidden) {
  _setOn(id, false);
  final v = visible.where((b) => b.id != id).toList();
  final h = [...visible.where((b) => b.id == id), ...hidden];
  setHomeOrder(v, h);
}

void showBlock(String id, List<HomeBlock> visible, List<HomeBlock> hidden) {
  _setOn(id, true);
  final v = [...visible, ...hidden.where((b) => b.id == id)]; // 켜면 맨 아래에 붙는다
  final h = hidden.where((b) => b.id != id).toList();
  setHomeOrder(v, h);
}

void resetHomeLayout() {
  _order = [];
  _hide = {};
  _on = {};
  _size = {};
  _save();
}

// ---- 처음 질문 3개로 홈 맞추기 (12-19 대표님: 「창고형」 → 안내 데스크처럼 내게 맞는 것만 앞에) ----
// 다니는 방법 · 아이 · 반려동물 세 가지 답으로 홈 순서·켜고 끄기를 한 번에 정한다. 이 휴대폰에만 저장, 언제든 다시 할 수 있음.

/// 다니는 방법: bus(버스·지하철) · car(자가용) · ev(전기차) · both(둘 다)
/// 아이: student(학교 다니는 아이) · little(어린 아이) · none
class HomeFit {
  final String move, kid;
  final bool pet;
  const HomeFit({required this.move, required this.kid, required this.pet});
  Map<String, dynamic> toJson() => {'move': move, 'kid': kid, 'pet': pet};
  static HomeFit? fromJson(Map j) => j['move'] == null ? null : HomeFit(move: '${j['move']}', kid: '${j['kid'] ?? 'none'}', pet: j['pet'] == true);
}

const kHomeFitKey = 'home.fit';

Future<HomeFit?> loadHomeFit() async {
  try {
    final s = await prefGet(kHomeFitKey);
    if (s == null || s.isEmpty) return null;
    return HomeFit.fromJson(jsonDecode(s));
  } catch (_) {
    return null;
  }
}

/// 답에 맞춘 홈 순서 (앞에 둘 칸) · 끌 칸 · 켤 칸 — 화면 없이 계산만 (시험에서도 씀)
({List<String> first, Set<String> hide, Set<String> on}) homeFitPlan(HomeFit f) {
  final first = <String>[];
  final hide = <String>{};
  final on = <String>{};
  switch (f.move) {
    case 'bus':
      first.addAll(['f:bus', 'f:subway', 'w:go']);
      hide.addAll(['m:gas', 'm:charger', 'm:parking', 'm:mycar']);
    case 'car':
      first.addAll(['m:mycar', 'm:gas', 'm:parking', 'w:go']);
      hide.add('m:charger');
    case 'ev':
      first.addAll(['m:mycar', 'm:charger', 'm:parking', 'w:go']);
      hide.add('m:gas');
    default: // both
      first.addAll(['f:bus', 'f:subway', 'm:mycar', 'm:gas', 'w:go']);
      hide.add('m:charger');
  }
  first.add('r:trash');
  if (f.kid == 'student') {
    first.add('m:school');
    on.add('m:school');
  } else {
    hide.add('m:school');
    if (f.kid == 'little') first.add('i:baby'); // 육아는 아이콘 줄 맨 앞
  }
  first.addAll(['m:schedule', 'f:phonebook', 'm:board']);
  if (f.pet) {
    first.add('m:pet');
    on.add('m:pet');
  } else {
    hide.add('m:pet');
  }
  return (first: first, hide: hide, on: on);
}

/// 답대로 홈을 꾸민다. [base] = defaultBlocks(...) 그대로
Future<void> applyHomeFit(HomeFit f, List<HomeBlock> base) async {
  final plan = homeFitPlan(f);
  final def = [for (final b in _byDefaultOrder(base)) b.id];
  final first = [for (final id in plan.first) if (def.contains(id)) id];
  _order = [...first, ...def.where((id) => !first.contains(id))];
  _hide = {...plan.hide};
  _on = {...plan.on};
  _size = {};
  _keepSubwayMap();
  await prefSet(kHomeFitKey, jsonEncode(f.toJson()));
  await _save();
}

// ---- 자주 쓰는 칸 위로 (③) · 빈자리 없이 위로 올리기 ----

/// 이 칸을 큰 카드 묶음의 [at] 번째로 옮기고(꺼져 있으면 켜고), 옮기기 전 배치를 돌려준다 (되돌리기용)
Future<Map<String, dynamic>> moveBlockUp(String id, List<HomeBlock> base, {int at = 0}) async {
  final before = homeLayoutJson();
  if (isHidden(id)) _setOn(id, true);
  final all = [for (final b in arrange(base, withHidden: true)) b.id];
  all.remove(id);
  final bigIdx = [for (var i = 0; i < all.length; i++) if (isBig(all[i]) && !isHidden(all[i])) i];
  final pos = bigIdx.isEmpty ? 0 : (at < bigIdx.length ? bigIdx[at] : bigIdx.last + 1);
  all.insert(pos.clamp(0, all.length), id);
  _order = all;
  await _save();
  return jsonDecode(jsonEncode(before));
}
