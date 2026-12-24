// 공통 자료 (본부 방만 고침): 동네(지역) · 단지 · 내 위치 · 자료 받기 · 기억해 두기
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jcache_stub.dart' if (dart.library.io) 'jcache_io.dart';
import 'kk.dart';
import 'remote.dart';

// 자동 제작이 모아 둔 자료 파일 주소 (web/data/ → 미리보기 주소의 data/)
const kSiteUrl = 'https://needzkok.com/'; // 자체 주소 (12-06, 옛 github.io 주소는 깃허브가 여기로 넘겨 줌)
const kDataUrl = '${kSiteUrl}data/';
const kKokpleDataUrl = 'https://90mkr.github.io/df-app-lab/data/';
const kKokpleWeb = 'https://90mkr.github.io/df-app-lab/';

// 자료는 저장소 main 에서 바로 받는다 (자료를 모아 올리면 미리보기 게시를 기다리지 않고 곧바로 보임 — 5분 안팎 캐시)
const kRawDataUrl = 'https://raw.githubusercontent.com/90mkr/df-uridongne/main/web/data/';
String get dataBase => kRawDataUrl;
// 전국 동네·가게·아파트 (공공데이터로 매주 새로 만듦, 본부 「전국 자료」) — 서버 설정 app.json 의 store 로 바꿀 수 있음 (R2)
const kStoreUrl = 'https://raw.githubusercontent.com/90mkr/df-uridongne/store/';
String get storeBase {
  final s = remoteCfg.value.store;
  return s.isEmpty ? kStoreUrl : (s.endsWith('/') ? s : '$s/');
}

// JSON 받기 (실패하면 null). 10분 단위로 새로 받는다.
Future<dynamic> getJson(String url, {Duration timeout = const Duration(seconds: 20)}) async {
  try {
    final sep = url.contains('?') ? '&' : '?';
    final r = await http.get(Uri.parse('$url${sep}t=${DateTime.now().millisecondsSinceEpoch ~/ 600000}')).timeout(timeout);
    if (r.statusCode != 200) return null;
    return jsonDecode(utf8.decode(r.bodyBytes));
  } catch (_) {
    return null;
  }
}

// ---------------- 휴대폰에 저장해 두고 쓰는 자료 (대표님 12-14) ----------------
// 정류장·가게·지하철 시간표·단지처럼 잘 안 바뀌는 자료는 한 번 받으면 휴대폰에 두고 maxAge 동안 다시 받지 않는다.
// → 화면이 바로 뜨고, 서버(깃허브·중간 다리)·공공데이터 한도를 덜 쓴다.
// 기간이 지나면 새로 받아 덮어쓴다. 새로 받기에 실패하면(인터넷 약함) 지난 자료라도 보여 준다.
// 버스 도착·실시간 열차·날씨·게시판 글처럼 계속 바뀌는 것에는 쓰지 않는다.
const kKeepDay = Duration(days: 1); // 동네 가게
const kKeepWeek = Duration(days: 7); // 노선·역·지하철 시간표
const kKeepMonth = Duration(days: 30); // 정류장 위치·단지·동네 목록

// 주소 → 파일 이름 (32비트 FNV-1a 두 번, 앱을 다시 켜도 같은 값 · 웹 빌드에서도 넘치지 않는 수만 씀)
String jcacheKey(String url) {
  int f(int seed) {
    var h = seed;
    for (final c in utf8.encode(url)) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }
  return '${f(0x811c9dc5).toRadixString(16).padLeft(8, '0')}${f(0x01234567).toRadixString(16).padLeft(8, '0')}';
}

bool _pruned = false;

Future<dynamic> getJsonKept(String url, Duration maxAge, {Duration timeout = const Duration(seconds: 20)}) async {
  if (kIsWeb) return getJson(url, timeout: timeout);
  if (!_pruned) {
    _pruned = true;
    diskPrune(const Duration(days: 45)); // 다른 동네를 둘러본 자료가 쌓이지 않게 — 기다리지 않음
  }
  final key = jcacheKey(url);
  final kept = await diskRead(key);
  dynamic old;
  if (kept != null) {
    try {
      old = jsonDecode(kept.$1);
    } catch (_) {
      old = null;
    }
    if (old != null && kept.$2 < maxAge) return old;
  }
  try {
    final sep = url.contains('?') ? '&' : '?';
    final r = await http.get(Uri.parse('$url${sep}t=${DateTime.now().millisecondsSinceEpoch ~/ 600000}')).timeout(timeout);
    if (r.statusCode != 200) return old;
    final body = utf8.decode(r.bodyBytes);
    final j = jsonDecode(body);
    diskWrite(key, body);
    return j;
  } catch (_) {
    return old;
  }
}

// ---------------- 거리 ----------------
double meters(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180;
  final dLng = (b.longitude - a.longitude) * math.pi / 180;
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.latitude * math.pi / 180) * math.cos(b.latitude * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

String distText(double m) => m < 1000 ? '${(m / 10).round() * 10}m' : '${(m / 1000).toStringAsFixed(1)}km';

// ---------------- 동네 (콕플과 같은 id·범위) ----------------
class Area {
  final String id, name, sido, gu;
  final double lat, lng;
  final List<double> bbox; // [서경, 남위, 동경, 북위]
  final bool ready;
  Area(this.id, this.name, this.sido, this.gu, this.lat, this.lng, this.bbox, this.ready);
  LatLng get center => LatLng(lat, lng);
  bool contains(LatLng p) => p.longitude >= bbox[0] && p.longitude <= bbox[2] && p.latitude >= bbox[1] && p.latitude <= bbox[3];
}

List<Area> areas = [];

Future<void> loadAreas() async {
  if (areas.isNotEmpty) return;
  final j = await getJsonKept('${storeBase}regions.json', kKeepWeek) ?? await getJsonKept('${dataBase}regions.json', kKeepWeek);
  if (j is! Map) return;
  final out = <Area>[];
  for (final s in (j['sido'] as List? ?? const [])) {
    for (final a in (s['areas'] as List? ?? const [])) {
      final b = a['bbox'];
      if (b is! List || b.length != 4) continue;
      out.add(Area('${a['id']}', '${a['name']}', '${s['name']}', '${a['gu'] ?? ''}', (a['lat'] as num).toDouble(), (a['lng'] as num).toDouble(),
          [for (final x in b) (x as num).toDouble()], a['ready'] == true));
    }
  }
  areas = out;
}

// 12-17 대표님 제보 「동래구인데 연제구·해운대구로 나와」: 시군구 범위(bbox)는 네모라 옆 구와 크게 겹쳐
// 가운데가 가까운 구가 뽑혔음 → 카카오 행정구역으로 정확한 구를 알아 두면(exactAreaOf) 그걸 먼저 씀
final Map<String, String> _exactArea = {};
String areaKey(LatLng p) => '${p.latitude.toStringAsFixed(3)},${p.longitude.toStringAsFixed(3)}';
void rememberArea(LatLng p, String id) => _exactArea[areaKey(p)] = id;
String? knownAreaId(LatLng p) => _exactArea[areaKey(p)];
final Map<String, String> _exactDong = {};
void rememberDong(LatLng p, String dong) => _exactDong[areaKey(p)] = dong;
String knownDong(LatLng p) => _exactDong[areaKey(p)] ?? '';

// 12-24 대표님 「구월동인데 왜 간석으로 잡혀」: 가게가 많은 큰 구는 동네를 둘 이상으로 나눴는데(남동구 구월·간석, 강남구 넷 등 18곳)
// 네모 범위로 골라 열 곳 중 한 곳꼴로 옆 동네가 됨 → 100m 칸 경계 지도(collector/area_split.py)로 고른다
Map areaSplit = const {};
Future<void> loadAreaSplit() async {
  if (areaSplit.isNotEmpty) return;
  final j = await getJsonKept('${storeBase}area_split.json', kKeepWeek) ?? await getJsonKept('${dataBase}area_split.json', kKeepWeek);
  if (j is Map) areaSplit = j;
}

/// 시군구 코드 5자리 + 자리 → 나눈 동네 id (지도 밖이거나 안 나눈 구면 null)
String? splitAreaId(String sgg, LatLng p) {
  final m = areaSplit[sgg];
  if (m is! Map) return null;
  final step = (m['s'] as num).toDouble();
  final rows = m['rows'] as List, ids = m['ids'] as List;
  final i = ((p.latitude - (m['y'] as num)) / step).floor();
  var j = ((p.longitude - (m['x'] as num)) / step).floor();
  if (i < 0 || i >= rows.length || j < 0) return null;
  for (final r in RegExp(r'(\d+)([a-z])').allMatches('${rows[i]}')) {
    j -= int.parse(r.group(1)!);
    if (j < 0) return '${ids[r.group(2)!.codeUnitAt(0) - 97]}';
  }
  return null;
}

Area? areaAt(LatLng p) {
  final k = _exactArea[areaKey(p)];
  if (k != null) {
    final a = areaById(k);
    if (a != null) return a;
  }
  Area? best;
  var bd = 30000.0;
  for (final a in areas) {
    // 범위가 겹치면(시군구 경계) 범위 안 동네 가운데 가운데가 가장 가까운 곳
    final d = a.contains(p) ? meters(p, a.center) - 1e7 : meters(p, a.center);
    if (d < bd) {
      bd = d;
      best = a;
    }
  }
  return best;
}

Area? areaById(String id) => areas.where((a) => a.id == id).firstOrNull;

// ---------------- 단지 ----------------
// 단지 = 이름·주소·위치 + 속한 동네 id. 모든 기능은 「지금 고른 단지」를 기준으로 보여 준다.
class Complex {
  final String id; // 카카오 장소 번호 (직접 넣은 단지는 'my_…')
  final String name, addr, areaId;
  final double lat, lng;
  final String dong; // 법정동 「구월동」 (12-24: 큰 구를 나눈 동네는 이름이 옆 동네로 보여 동 이름을 따로 둠)
  const Complex({required this.id, required this.name, required this.addr, required this.areaId, required this.lat, required this.lng, this.dong = ''});
  LatLng get pos => LatLng(lat, lng);
  Area? get area => areaById(areaId);
  // 아파트가 아닌 집(주택·빌라 등, 11-25): 단지 게시판 없이 동네 게시판만
  bool get isHome => id.startsWith('home_');

  // 12-24 대표님 「너무 아파트 위주, 빌라·주택은 생각 안 하는 듯」: 사는 곳에 맞는 말 — 화면마다 「단지」로 못 박지 말고 이걸 쓴다
  bool get _hereId => id.startsWith('here_');
  String get mine => _hereId ? '지금 있는 곳' : isHome ? '우리 집' : '우리 단지';
  String get fromWord => _hereId ? '여기서' : isHome ? '집에서' : '단지에서';
  String get front => _hereId ? '내 주변' : isHome ? '집 앞' : '단지 앞';
  String get around => _hereId ? '지금 있는 곳' : isHome ? '집' : '단지'; // 「○○ 3km 안」

  // 「송도」 + 「○○아파트」처럼 앞 동네 이름과 단지 이름을 나눠 보여 줄 때
  // 준비된 동네가 아니면 주소의 시·군·구에서 (예: 「부산 해운대구 …」 → 「해운대」)
  String get town {
    final a = area;
    // 주택, 그리고 둘 이상으로 나눈 큰 구(「남동구 구월」·「남동구 간석」)는 실제 동 이름으로 (12-24)
    if (dong.isNotEmpty && isHome) return dong; // 머리 줄이 좁아 집 이름이 잘리지 않게 동만
    if (dong.isNotEmpty && a != null && a.id.contains('_')) return '${a.gu} $dong'.trim();
    if (a != null) return a.name.split('/').first;
    final w = addr.split(' ');
    if (w.length < 2) return '';
    var g = w[1];
    if (g.length > 2 && (g.endsWith('구') || g.endsWith('시') || g.endsWith('군'))) g = g.substring(0, g.length - 1);
    return g;
  }

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'a': addr, 'ar': areaId, 'y': lat, 'x': lng, if (dong.isNotEmpty) 'd': dong};
  static Complex? fromJson(dynamic j) {
    if (j is! Map || j['y'] == null || j['x'] == null) return null;
    return Complex(
        id: '${j['id']}', name: '${j['n'] ?? ''}', addr: '${j['a'] ?? ''}', areaId: '${j['ar'] ?? ''}', lat: (j['y'] as num).toDouble(), lng: (j['x'] as num).toDouble(), dong: '${j['d'] ?? ''}');
  }
}

final Map<String, List<Complex>> _apts = {};

// 동네의 아파트 단지 목록 (자동 제작이 store 의 apt_<동네>.json 으로 모아 둠)
// 비어 있으면 (11-26 전국 자료처럼 좌표를 못 찾아 빈 목록이 올라온 경우) → main 의 예전 자료 → 그것도 없으면 카카오로 바로 찾기 (저장 안 함)
List<Complex> _aptList(dynamic j, Area a) => <Complex>[
      for (final x in (j is Map ? (j['apts'] as List? ?? const []) : const []))
        if (x is Map && x['y'] != null && x['x'] != null)
          Complex(id: '${x['id']}', name: '${x['n']}', addr: '${x['a'] ?? ''}', areaId: a.id, lat: (x['y'] as num).toDouble(), lng: (x['x'] as num).toDouble())
    ];

Future<List<Complex>> complexesOf(Area a) async {
  final have = _apts[a.id];
  if (have != null) return have;
  var list = _aptList(await getJsonKept('${storeBase}apt_${a.id}.json', kKeepMonth), a);
  if (list.isEmpty) list = _aptList(await getJsonKept('${dataBase}apt_${a.id}.json', kKeepMonth), a);
  if (list.isEmpty) {
    final live = await kkComplexes(near: a.center);
    return [for (final c in live) Complex(id: c.id, name: c.name, addr: c.addr, areaId: a.id, lat: c.lat, lng: c.lng)];
  }
  _apts[a.id] = list;
  return list;
}

// 지금 고른 단지 (앱 전체가 이걸 바라본다)
final complex = ValueNotifier<Complex?>(null);

Future<void> loadSavedComplex() async {
  try {
    final s = (await SharedPreferences.getInstance()).getString('complex');
    if (s != null) complex.value = Complex.fromJson(jsonDecode(s));
  } catch (_) {}
}

Future<void> setComplex(Complex c) async {
  complex.value = c;
  try {
    await (await SharedPreferences.getInstance()).setString('complex', jsonEncode(c.toJson()));
  } catch (_) {}
}

// ---------------- 내 위치 ----------------
final myPos = ValueNotifier<LatLng?>(null);

// fine: 「지금 있는 곳을 우리 집으로」처럼 자리가 정확해야 할 때 (보통은 100m 안팎이면 충분)
Future<LatLng?> myLocation({bool ask = true, bool fine = false}) async {
  try {
    if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied && ask) perm = await Geolocator.requestPermission();
    if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return null;
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: fine ? LocationAccuracy.best : LocationAccuracy.medium, timeLimit: const Duration(seconds: 12)),
    );
    final p = LatLng(pos.latitude, pos.longitude);
    myPos.value = p;
    return p;
  } catch (_) {
    return null;
  }
}

// 거리를 잴 기준점: 단지 (없으면 내 위치)
LatLng? get basePos => complex.value?.pos ?? myPos.value;

// ---------------- 기능별 작은 기억 칸 ----------------
// 기능 방은 자기 이름을 앞에 붙여 쓴다. 예: prefGet('bus.pinned')
Future<String?> prefGet(String key) async {
  try {
    return (await SharedPreferences.getInstance()).getString(key);
  } catch (_) {
    return null;
  }
}

Future<void> prefSet(String key, String value) async {
  try {
    await (await SharedPreferences.getInstance()).setString(key, value);
  } catch (_) {}
  prefChanged?.call(key);
}

/// 휴대폰 설정이 바뀔 때 알림 (로그인한 분 설정 백업, settings_sync.dart)
void Function(String key)? prefChanged;
