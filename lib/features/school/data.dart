// 학교 생활 자료 — 급식·학사일정 (미리 모음) + 시간표·학급·학교 정보 (화면 열 때 나이스에서 바로) (대표님 11-24, 12-09 「학교 급식 → 학교 생활」)
// web/data/school/sc_<동네>.json — collector/features/school.py 가 모음 (나이스 공개 자료: 학교가 미리 올린 식단·일정)
// 「우리 아이 학교」는 이 휴대폰에만 저장 (prefs: school.mine)
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/keys.dart';

class Meal {
  final List<String> dishes;
  final String cal;
  const Meal(this.dishes, this.cal);
}

class School {
  final String name, kind, code, atpt; // kind: 초·중·고 · atpt: 교육청 코드
  final LatLng pos;
  final Map<String, Meal> meals; // YYYYMMDD
  final List<(String, String)> events; // (YYYYMMDD, 행사)
  final String area; // 「부산 동래구」 — 전국 검색으로 고른 다른 지역 학교만 (12-15)
  const School({required this.name, required this.kind, required this.code, this.atpt = '', required this.pos, required this.meals, required this.events, this.area = ''});

  String get id => code.isEmpty ? name : code;
  bool get hasData => meals.isNotEmpty || events.isNotEmpty;

  /// 오늘(또는 다음 급식일) 급식
  (DateTime, Meal)? mealOn(DateTime from, {int look = 7}) {
    for (var i = 0; i <= look; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      final m = meals[ymd(d)];
      if (m != null) return (d, m);
    }
    return null;
  }

  /// 앞으로 n일 안의 쉬는 날·주요 행사
  List<(DateTime, String)> eventsWithin(DateTime from, int days) {
    final out = <(DateTime, String)>[];
    final end = DateTime(from.year, from.month, from.day + days);
    final start = DateTime(from.year, from.month, from.day);
    for (final (d, n) in events) {
      final t = DateTime.tryParse(d);
      if (t == null || t.isBefore(start) || t.isAfter(end)) continue;
      out.add((t, n));
    }
    return out;
  }
}

String ymd(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
bool isOff(String ev) => RegExp('휴업|방학|휴교|개교기념|재량').hasMatch(ev);

final Map<String, List<School>> _cache = {};

Future<List<School>> schoolsOf(String areaId) async {
  if (areaId.isEmpty) return const [];
  final have = _cache[areaId];
  if (have != null) return have;
  final j = await getJson('${dataBase}school/sc_$areaId.json');
  final out = <School>[];
  for (final x in (j is Map ? (j['sc'] as List? ?? const []) : const [])) {
    if (x is! Map) continue;
    final lat = (x['y'] as num?)?.toDouble(), lng = (x['x'] as num?)?.toDouble();
    if (lat == null || lng == null) continue;
    final meals = <String, Meal>{};
    final m = x['meal'];
    if (m is Map) {
      m.forEach((k, v) {
        if (v is Map) meals['$k'] = Meal([for (final d in (v['m'] as List? ?? const [])) '$d'], '${v['cal'] ?? ''}');
      });
    }
    final ev = <(String, String)>[for (final e in (x['ev'] as List? ?? const [])) if (e is List && e.length > 1) ('${e[0]}', '${e[1]}')];
    out.add(School(name: '${x['n'] ?? ''}', kind: '${x['k'] ?? ''}', code: '${x['c'] ?? ''}', atpt: '${x['a'] ?? ''}', pos: LatLng(lat, lng), meals: meals, events: ev));
  }
  _cache[areaId] = out;
  return out;
}

Future<List<School>> nearSchools(Complex c, {double km = 3}) async {
  final all = await schoolsOf(c.areaId);
  return all.where((s) => meters(c.pos, s.pos) <= km * 1000).toList()..sort((a, b) => meters(c.pos, a.pos).compareTo(meters(c.pos, b.pos)));
}

// ---- 전국 학교 이름 검색 (12-15 대표님: 부산 대명여고처럼 단지 3km 밖 학교가 검색에도 안 나옴) ----
// 손주·자녀가 다른 지역 학교에 다니는 집도 고를 수 있게. 목록은 검색할 때만 한 번 받음.
List<School>? _names;
School _fromRow(List r) => School(
      name: '${r[0]}',
      kind: '${r[1]}',
      code: '${r[2]}',
      atpt: '${r[3]}',
      pos: LatLng((r[4] as num).toDouble(), (r[5] as num).toDouble()),
      meals: <String, Meal>{}, // 나이스에서 바로 받아 채움 (const 이면 안 됨)
      events: <(String, String)>[],
      area: r.length > 6 ? '${r[6]}' : '',
    );

Future<List<School>> searchSchools(String q) async {
  final k = q.replaceAll(' ', '');
  if (k.length < 2) return const [];
  if (_names == null) {
    try {
      final j = await getJson('${dataBase}school/_names.json');
      _names = [for (final r in (j is List ? j : const [])) if (r is List && r.length > 5) _fromRow(r)];
    } catch (_) {
      return const [];
    }
  }
  return _names!.where((s) => schoolMatch(s, q)).take(40).toList();
}

/// 학교 이름 찾기 — 줄임말도 (12-15 대표님: 「대명여고」로 찾으면 「대명여자고등학교」가 안 나옴)
/// 대명여자고등학교 → 대명여고 · 동래중학교 → 동래중 · 내성초등학교 → 내성초 · 부산○○ → ○○ 도
String schoolShort(String n) => n
    .replaceAll(' ', '')
    .replaceAll('여자고등학교', '여고')
    .replaceAll('여자중학교', '여중')
    .replaceAll('남자고등학교', '남고')
    .replaceAll('남자중학교', '남중')
    .replaceAll('초등학교', '초')
    .replaceAll('중학교', '중')
    .replaceAll('고등학교', '고');

bool schoolMatch(School s, String q) {
  final k = q.replaceAll(' ', '');
  if (k.isEmpty) return true;
  final full = s.name.replaceAll(' ', '');
  final short = schoolShort(s.name);
  final ks = schoolShort(k); // 「대명여자고」처럼 반쯤 줄여 써도
  final area = s.area.replaceAll(' ', '');
  return full.contains(k) || short.contains(k) || short.contains(ks) || (area.isNotEmpty && '$area$short'.contains(ks));
}

// 다른 지역에서 고른 학교는 그 학교 자료를 이 휴대폰에 따로 적어 둠 (동네 파일엔 없으니)
Future<Map<String, School>> farSchools() async {
  try {
    final s = await prefGet('school.far');
    if (s == null || s.isEmpty) return {};
    final m = jsonDecode(s);
    if (m is! Map) return {};
    return {for (final e in m.entries) if (e.value is List) '${e.key}': _fromRow(e.value as List)};
  } catch (_) {
    return {};
  }
}

Future<void> rememberFar(School s) async {
  final all = await farSchools();
  all[s.id] = s;
  await prefSet('school.far', jsonEncode({for (final x in all.values) x.id: [x.name, x.kind, x.code, x.atpt, x.pos.latitude, x.pos.longitude, x.area]}));
}

// 우리 아이 학교 (여러 곳 가능)
final mySchools = ValueNotifier<List<String>>(const []);
bool _loaded = false;

Future<List<String>> loadMySchools() async {
  if (_loaded) return mySchools.value;
  _loaded = true;
  try {
    final s = await prefGet('school.mine');
    if (s != null && s.isNotEmpty) mySchools.value = List<String>.from(jsonDecode(s));
  } catch (_) {}
  return mySchools.value;
}

Future<void> setMySchools(List<String> ids) async {
  mySchools.value = List.unmodifiable(ids);
  await prefSet('school.mine', jsonEncode(ids));
}

Future<List<School>> mySchoolList(Complex c) async {
  final ids = await loadMySchools();
  if (ids.isEmpty) return const [];
  final all = await schoolsOf(c.areaId);
  final far = await farSchools(); // 12-15: 다른 지역 학교도 홈 카드에
  final out = [for (final id in ids) ...all.where((s) => s.id == id).followedBy([if (!all.any((s) => s.id == id) && far[id] != null) far[id]!]).take(1)];
  await Future.wait([for (final s in out) loadLive(s)]);
  return out;
}

// 급식·학사일정을 나이스에서 바로 받기 (12-09) — 모아 둔 자료가 비거나 오래돼도 우리 아이 학교는 늘 최신으로
final Map<String, DateTime> _live = {};
String _dish(String t) => t.replaceAll(RegExp(r'\([0-9.\s]*\)'), '').replaceAll(RegExp(r'[*#@]'), '').trim();

Future<void> loadLive(School s) async {
  if (s.atpt.isEmpty || s.code.isEmpty) return;
  final at = _live[s.id];
  if (at != null && DateTime.now().difference(at).inMinutes < 30) return;
  _live[s.id] = DateTime.now();
  final now = DateTime.now();
  final to = now.add(const Duration(days: 21));
  final r = await Future.wait([
    neisRows('mealServiceDietInfo', {..._base(s), 'MLSV_FROM_YMD': ymd(now), 'MLSV_TO_YMD': ymd(to)}, size: 100),
    neisRows('SchoolSchedule', {..._base(s), 'AA_FROM_YMD': ymd(now), 'AA_TO_YMD': ymd(now.add(const Duration(days: 60)))}, size: 200),
  ]);
  for (final m in r[0]) {
    if (!'${m['MMEAL_SC_NM'] ?? '중식'}'.contains('중식')) continue;
    final dishes = [for (final t in '${m['DDISH_NM'] ?? ''}'.split(RegExp(r'<br\s*/?>'))) if (_dish(t).isNotEmpty) _dish(t)];
    if (dishes.isNotEmpty) s.meals['${m['MLSV_YMD']}'] = Meal(dishes, '${m['CAL_INFO'] ?? ''}'.trim());
  }
  if (r[1].isNotEmpty) {
    final have = {for (final e in s.events) '${e.$1}|${e.$2}'};
    for (final e in r[1]) {
      final n = '${e['EVENT_NM'] ?? ''}'.trim();
      final d = '${e['AA_YMD'] ?? ''}';
      if (n.isEmpty || n == '토요휴업일' || !have.add('$d|$n')) continue;
      s.events.add((d, n));
    }
    s.events.sort((a, b) => a.$1.compareTo(b.$1));
  }
}

// 급식 알림 (학교마다): 켜면 아침 「지금 우리 단지」 카드에 오늘 급식을 맨 위로 (11-25)
Future<bool> mealAlarmOn(String id) async => (await prefGet('school.alarm.$id')) == '1';
Future<void> setMealAlarm(String id, bool on) => prefSet('school.alarm.$id', on ? '1' : '');

// ---------------- 나이스 바로 부르기 (시간표·학급·학교 정보, 12-09) ----------------
// 열쇠(NEIS_KEY)가 있으면 한 번에 많이, 없으면 견본 호출(5건)이라 시간표는 다 안 나올 수 있음
const _neis = 'https://open.neis.go.kr/hub/';
final Map<String, (DateTime, List<Map>)> _nc = {};

Future<List<Map>> neisRows(String op, Map<String, String> q, {int size = 1000}) async {
  final p = {'Type': 'json', 'pIndex': '1', 'pSize': kNeisKey.isEmpty ? '5' : '$size', if (kNeisKey.isNotEmpty) 'KEY': kNeisKey, ...q};
  final url = Uri.parse(_neis + op).replace(queryParameters: p);
  final ck = url.toString();
  final have = _nc[ck];
  if (have != null && DateTime.now().difference(have.$1).inMinutes < 30) return have.$2;
  try {
    final r = await http.get(url).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return const [];
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final out = <Map>[];
    final blk = j is Map ? j[op] : null;
    if (blk is List) {
      for (final part in blk) {
        if (part is Map && part['row'] is List) out.addAll([for (final x in part['row']) if (x is Map) x]);
      }
    }
    _nc[ck] = (DateTime.now(), out);
    return out;
  } catch (_) {
    return const [];
  }
}

/// 학년도 (1·2월은 지난해 학년도)
int schoolYear(DateTime d) => d.month < 3 ? d.year - 1 : d.year;

Map<String, String> _base(School s) => {'ATPT_OFCDC_SC_CODE': s.atpt, 'SD_SCHUL_CODE': s.code};

/// 학년별 반 목록 {학년: [반…]}
Future<Map<int, List<String>>> classesOf(School s) async {
  if (s.atpt.isEmpty || s.code.isEmpty) return const {};
  final rows = await neisRows('classInfo', {..._base(s), 'AY': '${schoolYear(DateTime.now())}'});
  final out = <int, Set<String>>{};
  for (final r in rows) {
    final g = int.tryParse('${r['GRADE'] ?? ''}');
    final c = '${r['CLASS_NM'] ?? ''}'.trim();
    if (g == null || c.isEmpty) continue;
    out.putIfAbsent(g, () => <String>{}).add(c);
  }
  int n(String x) => int.tryParse(x) ?? 999;
  return {for (final g in (out.keys.toList()..sort())) g: (out[g]!.toList()..sort((a, b) => n(a) != n(b) ? n(a).compareTo(n(b)) : a.compareTo(b)))};
}

class Lesson {
  final String ymd;
  final int period;
  final String subject;
  const Lesson(this.ymd, this.period, this.subject);
}

String _cleanSub(String s) => s.replaceAll(RegExp(r'^[-\s]+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// 한 주(월~금) 시간표
Future<List<Lesson>> weekLessons(School s, String grade, String cls, DateTime monday) async {
  if (s.atpt.isEmpty || s.code.isEmpty) return const [];
  final op = const {'초': 'elsTimetable', '중': 'misTimetable', '고': 'hisTimetable'}[s.kind];
  if (op == null) return const [];
  final fri = DateTime(monday.year, monday.month, monday.day + 4);
  final rows = await neisRows(op, {
    ..._base(s),
    'AY': '${schoolYear(monday)}',
    'GRADE': grade,
    'CLASS_NM': cls,
    'TI_FROM_YMD': ymd(monday),
    'TI_TO_YMD': ymd(fri),
  });
  // 한 번에 다 안 온 날(견본 호출 5건 제한 등)은 그날만 따로 다시 받는다 (12-09 대표님: 「1교시 것만 나와」)
  final all = [...rows];
  final got = {for (final r in rows) '${r['ALL_TI_YMD'] ?? ''}'};
  if (rows.length < 20) {
    final miss = [for (var i = 0; i < 5; i++) DateTime(monday.year, monday.month, monday.day + i)].where((d) => !got.contains(ymd(d)));
    final more = await Future.wait([
      for (final d in miss) neisRows(op, {..._base(s), 'AY': '${schoolYear(monday)}', 'GRADE': grade, 'CLASS_NM': cls, 'ALL_TI_YMD': ymd(d)}),
    ]);
    for (final m in more) {
      all.addAll(m);
    }
  }
  final seen = <String>{};
  final out = <Lesson>[];
  for (final r in all) {
    final d = '${r['ALL_TI_YMD'] ?? ''}';
    final p = int.tryParse('${r['PERIO'] ?? ''}');
    final sub = _cleanSub('${r['ITRT_CNTNT'] ?? ''}');
    if (d.isEmpty || p == null || sub.isEmpty || !seen.add('$d-$p')) continue;
    out.add(Lesson(d, p, sub));
  }
  out.sort((a, b) => a.ymd != b.ymd ? a.ymd.compareTo(b.ymd) : a.period.compareTo(b.period));
  return out;
}

/// 학교 기본 정보 (주소·전화·홈페이지·개교기념일 등)
Future<Map?> schoolInfo(School s) async {
  if (s.atpt.isEmpty || s.code.isEmpty) return null;
  final rows = await neisRows('schoolInfo', _base(s), size: 5);
  return rows.isEmpty ? null : rows.first;
}

// 우리 아이 학년·반 (학교마다) — 「school.classes」 = {학교id: "3-2"} · 로그인하면 함께 백업
final Map<String, String> _classes = {};
bool _clsLoaded = false;

Future<(String, String)?> myClass(String id) async {
  if (!_clsLoaded) {
    _clsLoaded = true;
    try {
      final s = await prefGet('school.classes');
      if (s != null && s.isNotEmpty) _classes.addAll(Map<String, String>.from(jsonDecode(s)));
    } catch (_) {}
  }
  final v = _classes[id];
  if (v == null || !v.contains('-')) return null;
  final i = v.indexOf('-');
  return (v.substring(0, i), v.substring(i + 1));
}

Future<void> setMyClass(String id, String grade, String cls) async {
  _classes[id] = '$grade-$cls';
  await prefSet('school.classes', jsonEncode(_classes));
}
