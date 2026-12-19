// 홈 맞춤 (본부 방, 12-19 대표님: 「창고에 많이 넣어 놨는데 로비·데스크에서 맞춰 주는 게 없다」)
// AI 없이 정해 둔 규칙만으로 (사용료 0원):
//   ② 시간·상황에 맞춰 홈 맨 위 카드 하나를 잠깐 올림 (출퇴근 버스·지하철, 점심 뭐 먹지, 주말 행사, 밤 약국)
//   ③ 이 휴대폰에서 많이 연 기능을 일주일에 한 번 위로 올리고 한 줄로 알림 (되돌리기 가능)
//   ④ 아직 안 써 본 기능을 일주일에 하나씩 「이번 주 추천」 카드·일요일 알림으로 소개
// 모두 이 휴대폰 안에서만 세고 저장한다 (서버로 보내는 것 없음).
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../features/registry.dart';
import 'data.dart';
import 'home_layout.dart';
import 'notify.dart';
import 'theme.dart';

String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 몇째 주 (월요일 시작) — 추천 기능·위로 올리기를 일주일에 한 번만 바꾸려고
int weekNo(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2026, 1, 5)).inDays ~/ 7;

// ───────────── 사용 횟수 (기능 id → 날짜별 횟수, 최근 28일만) ─────────────
Map<String, Map<String, int>> _uses = {};
bool _usesLoaded = false;

Future<void> _loadUses() async {
  if (_usesLoaded) return;
  _usesLoaded = true;
  try {
    final s = await prefGet('smart.uses');
    if (s != null && s.isNotEmpty) {
      final j = jsonDecode(s) as Map;
      _uses = {for (final e in j.entries) '${e.key}': {for (final d in (e.value as Map).entries) '${d.key}': (d.value as num).toInt()}};
    }
  } catch (_) {}
}

/// 기능 화면을 열 때마다 (openFeature · 하단 칸 · 찾기에서)
Future<void> countUse(String fid) async {
  await _loadUses();
  final now = DateTime.now();
  final today = _day(now);
  final m = _uses.putIfAbsent(fid, () => {});
  m[today] = (m[today] ?? 0) + 1;
  // 28일 넘은 것은 버림
  final cut = _day(now.subtract(const Duration(days: 28)));
  for (final v in _uses.values) {
    v.removeWhere((d, _) => d.compareTo(cut) < 0);
  }
  _uses.removeWhere((_, v) => v.isEmpty);
  try {
    await prefSet('smart.uses', jsonEncode(_uses));
  } catch (_) {}
}

/// 최근 [days]일 동안 연 횟수
Future<int> usedCount(String fid, {int days = 7}) async {
  await _loadUses();
  final cut = _day(DateTime.now().subtract(Duration(days: days)));
  return (_uses[fid] ?? const {}).entries.where((e) => e.key.compareTo(cut) > 0).fold<int>(0, (a, e) => a + e.value);
}

/// 한 번이라도 연 적이 있나 (28일 안 기록 + 예전부터 쓴 기능 표시)
Future<bool> everUsed(String fid) async {
  await _loadUses();
  if (_uses.containsKey(fid)) return true;
  final seen = await prefGet('smart.seen') ?? '';
  return seen.split(',').contains(fid);
}

Future<void> markSeen(String fid) async {
  final seen = (await prefGet('smart.seen') ?? '').split(',').where((x) => x.isNotEmpty).toSet()..add(fid);
  await prefSet('smart.seen', seen.join(','));
}

// ───────────── ② 시간·상황 맞춤: 지금 맨 위로 올릴 칸 ─────────────

/// 켜고 끄기 (홈 편집 맨 위) — 기본 켬
final homeSmartOn = ValueNotifier<bool>(true);

Future<void> loadHomeSmart() async {
  homeSmartOn.value = (await prefGet('smart.on')) != '0';
}

Future<void> setHomeSmart(bool v) async {
  homeSmartOn.value = v;
  await prefSet('smart.on', v ? '1' : '0');
  homeLayoutTick.value++;
}

/// 지금 시간에 맞춰 맨 위로 올릴 칸 id 와 한 줄 이유. [visible] = 지금 홈에 보이는 큰 카드 id 들 (순서대로)
/// [busFirst] — 출퇴근에 버스·지하철 중 이 휴대폰에서 더 많이 쓴 쪽 (같으면 버스)
({String id, String why})? situationalLift(DateTime now, List<String> visible, {bool busFirst = true}) {
  final h = now.hour;
  final weekend = now.weekday >= 6;
  String? pick(List<String> ids) => ids.where(visible.contains).firstOrNull;
  ({String id, String why})? r;
  if (!weekend && ((h >= 6 && h < 10) || (h >= 17 && h < 20))) {
    final id = pick(busFirst ? ['f:bus', 'f:subway', 'm:mycar'] : ['f:subway', 'f:bus', 'm:mycar']);
    if (id != null) r = (id: id, why: h < 12 ? '출근 시간이라 위로 올렸어요' : '퇴근 시간이라 위로 올렸어요');
  } else if (h >= 11 && h < 13) {
    final id = pick(['f:roulette']);
    if (id != null) r = (id: id, why: '점심 시간이라 위로 올렸어요');
  } else if (h >= 21 || h < 6) {
    final id = pick(['m:pharmacy']);
    if (id != null) r = (id: id, why: '늦은 시간이라 문 연 약국을 위로 올렸어요');
  } else if (weekend && h >= 9 && h < 18) {
    // 12-19: 주변 행사는 근처에 행사가 없으면 빈 카드라 올리지 않음 — 주말엔 문 연 약국
    final id = pick(['m:pharmacy']);
    if (id != null) r = (id: id, why: '주말이라 문 연 약국을 위로 올렸어요');
  }
  if (r == null || visible.isEmpty || visible.first == r.id) return null; // 이미 맨 위면 그대로
  return r;
}

// ───────────── ③ 일주일에 한 번, 많이 쓴 칸 위로 ─────────────

/// 홈 위 한 줄 알림 (「자주 쓰시는 ○○을 위로 올렸어요」) — null 이면 안 보임
final smartNotice = ValueNotifier<({String text, Map<String, dynamic> undo})?>(null);

/// 홈을 그린 뒤 하루 한 번 부른다. [base] = defaultBlocks(...)
Future<void> weeklyPromote(List<HomeBlock> base) async {
  try {
    final now = DateTime.now();
    final wk = weekNo(now);
    final last = int.tryParse(await prefGet('smart.promoWeek') ?? '');
    if (last == null) {
      await prefSet('smart.promoWeek', '$wk'); // 처음엔 일주일 동안 지켜본 뒤부터
      return;
    }
    if (last >= wk) return;
    await prefSet('smart.promoWeek', '$wk');
    final all = arrange(base, withHidden: true);
    final bigVisible = [for (final b in all) if (!isHidden(b.id) && isBig(b.id)) b.id];
    // 후보: 큰 카드가 될 수 있는 칸 중 지난 7일 3번 넘게 연 것, 많이 쓴 순
    final cands = <(HomeBlock, int)>[];
    final seenF = <String>{};
    for (final b in all) {
      if (!canBeBig(b.id) || b.id.startsWith('w:') || kAutoHome.contains(b.id) || !seenF.add(b.fid)) continue;
      final n = await usedCount(b.fid);
      if (n >= 3) cands.add((b, n));
    }
    if (cands.isEmpty) return;
    cands.sort((a, b) => b.$2.compareTo(a.$2));
    final (b, _) = cands.first;
    final at = bigVisible.indexOf(b.id);
    if (at >= 0 && at <= 1) return; // 이미 위쪽
    final undo = await moveBlockUp(b.id, base, at: 0);
    final name = kHomeShort[b.fid] ?? featureById(b.fid)?.name ?? b.name;
    smartNotice.value = (text: '자주 쓰시는 「$name」을 위로 올렸어요', undo: undo);
  } catch (_) {}
}

// ───────────── ④ 이번 주 추천 기능 ─────────────

/// 소개할 순서와 한 줄 설명 — 생활에 바로 도움 되는 것부터
const kTipLines = <String, String>{
  'mycar': '아파트 지하주차장, 차 댄 곳을 한 번 눌러 기억해요',
  'toilet': '급할 때 가장 가까운 공중화장실을 바로 찾아요',
  'medical': '지금 응급실 빈 병상·밤에 여는 병원을 한눈에',
  'traffic': '지금 길이 막히는지 색으로 한눈에 봐요',
  'go': '어디 가세요? 버스·지하철 갈아타는 길을 알려 드려요',
  'trash': '오늘 내놓을 쓰레기·분리수거 요일을 알려 드려요',
  'school': '우리 아이 급식·시간표·학사일정을 한 화면에',
  'baby': '밤에 아이가 아플 때 갈 곳·소아과·놀이터까지',
  'culture': '우리 동네 공연·전시·도서관 강좌를 모았어요',
  'benefit': '우리 구에서 받을 수 있는 지원금·혜택 찾기',
  'postcode': '택배 조회와 우리 단지 우편번호를 바로',
  'schedule': '달력에 일정을 넣으면 그날 아침 홈에 알려 드려요',
  'anniv': '기념일을 넣어 두면 사흘 전에 알려 드려요',
  'parking': '가까운 공영주차장·요금을 지도에서 바로',
  'gas': '우리 동네 제일 싼 주유소를 찾아요',
  'charger': '지금 비어 있는 전기차 충전기를 찾아요',
  'events': '이번 주말 우리 동네 행사·축제',
  'timer': '타이머·스톱워치를 따로 깔 필요 없어요',
  'unit': '평↔㎡, 근↔g 단위 바로 바꾸기',
  'level': '휴대폰을 수평계로 — 액자 걸 때 딱',
  'sound': '층간소음, 몇 데시벨인지 재 봐요',
  'lotto': '이번 회차 당첨 번호·내 번호 맞춰 보기',
  'fun': '사다리·룰렛 같은 간단한 놀이 모음',
};

/// 이번 주에 소개할 기능 id (없으면 null). [onHome] = 지금 홈 큰 카드로 보이는 기능 id
Future<String?> tipOfWeek(Set<String> onHome) async {
  if (await prefGet('smart.tipOff') == '${weekNo(DateTime.now())}') return null; // 이번 주 「닫기」
  final ids = kTipLines.keys.where((id) => id == 'go' ? featureById('bus') != null : featureById(id) != null).toList();
  final fresh = <String>[];
  for (final id in ids) {
    if (onHome.contains(id)) continue;
    if (await everUsed(id)) continue;
    fresh.add(id);
  }
  if (fresh.isEmpty) return null;
  return fresh[weekNo(DateTime.now()) % fresh.length];
}

Future<void> closeTipThisWeek() => prefSet('smart.tipOff', '${weekNo(DateTime.now())}');

/// 일요일 오전 11시 「이번 주 추천」 알림 (앱을 열 때마다 다음 일요일 것으로 다시 맞춤)
const _tipNoteId = 919190;
Future<void> scheduleTipNote(String? fid) async {
  if (kIsWeb) return;
  try {
    await cancelNote(_tipNoteId);
    if (fid == null) return;
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day, 11);
    while (d.weekday != DateTime.sunday || !d.isAfter(now)) {
      d = d.add(const Duration(days: 1));
    }
    final name = fid == 'go' ? '길찾기' : (featureById(fid)?.name ?? '');
    await scheduleNote(_tipNoteId, d, '이번 주 $kAppName 추천 · $name', kTipLines[fid] ?? '', channel: 'tip', channelName: '이번 주 추천 기능');
  } catch (_) {}
}
