// 카카오 장소 찾기 — 「중간 다리」 /kk/ 경유 (본부 방만 고침)
// 카카오 정책: 장소 자료는 미리 긁어 모으지 말고 「필요한 순간에」 불러 쓴다.
// 카카오 결과는 저장·묶어 두기(캐시) 모두 안 됨 — 부를 때마다 새로 부르고 화면에만 보여 준다 (장소 번호·링크만 저장 가능).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'data.dart';
import 'dg.dart';
import 'keys.dart';

/// 마지막 실패 까닭 (12-13 대표님 화면: 「찾는 곳이 없어요」만 떠서 서버 탓인지 알 수 없었음) — 성공하면 ''
String kkLastErr = '';

/// 카카오 로컬 API 한 번 부르기. path 예: 'v2/local/search/keyword.json'
Future<Map?> kkGet(String path, Map<String, String> q, {int cache = 0}) async {
  if (kDataProxy.isEmpty) return null;
  final qs = Uri(queryParameters: {...q, if (cache > 0) '_c': '$cache'}).query;
  try {
    final r = await http.get(Uri.parse('$kDataProxy/kk/$path?$qs'), headers: dgHeaders).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) {
      var why = '';
      try {
        final e = jsonDecode(utf8.decode(r.bodyBytes));
        if (e is Map) why = '${e['message'] ?? e['msg'] ?? e['errorType'] ?? ''}';
      } catch (_) {
        why = utf8.decode(r.bodyBytes).trim();
      }
      kkLastErr = '${r.statusCode}${why.isEmpty ? '' : ' · ${why.length > 60 ? why.substring(0, 60) : why}'}';
      return null;
    }
    kkLastErr = '';
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    return j is Map ? j : null;
  } catch (e) {
    kkLastErr = '연결 안 됨';
    return null;
  }
}

/// 여러 쪽(최대 3쪽 × 15개)까지 모아 오기
Future<List<Map>> kkAll(String kind, Map<String, String> q, {int pages = 3, int cache = 0}) async {
  final out = <Map>[];
  for (var p = 1; p <= pages; p++) {
    final j = await kkGet('v2/local/search/$kind.json', {...q, 'page': '$p', 'size': '15'}, cache: cache);
    if (j == null) break;
    for (final d in (j['documents'] as List? ?? const [])) {
      if (d is Map) out.add(d);
    }
    if ((j['meta'] as Map?)?['is_end'] != false) break;
  }
  return out;
}

const _aptKinds = {'아파트', '주상복합', '오피스텔', '도시형생활주택'};
const _aptSkip = ['상가', '관리사무소', '부동산', '공인중개', '경로당', '어린이집', '주차', '놀이터', '독서실', '유치원', '헬스', '커뮤니티'];

/// 이 자리의 정확한 시군구 동네 (카카오 행정구역 → k<코드>) — 12-17 대표님 「동래구인데 연제구로 나와」
/// 알면 data.dart 에 적어 두어 areaAt 이 그걸 먼저 쓴다. 못 알면 null (네모 범위 어림 그대로)
Future<Area?> exactAreaOf(LatLng p) async {
  await loadAreas();
  final had = knownAreaId(p);
  if (had != null) return areaById(had);
  final r = await _areaDongAt(p);
  if (r == null) return null;
  rememberDong(p, r.$2);
  if (r.$1 != null) rememberArea(p, r.$1!.id);
  return r.$1;
}

/// 자리 → (동네, 법정동 이름). 카카오가 답하지 않으면 null
Future<(Area?, String)?> _areaDongAt(LatLng p) async {
  await loadAreas();
  final j = await kkGet('v2/local/geo/coord2regioncode.json', {'x': '${p.longitude}', 'y': '${p.latitude}'});
  var code = '', dong = '';
  for (final d in (j?['documents'] as List? ?? const [])) {
    if (d is Map && d['region_type'] == 'B') {
      code = '${d['code'] ?? ''}';
      dong = '${d['region_3depth_name'] ?? ''}'.trim();
    }
  }
  if (code.length < 5) return null;
  final c5 = code.substring(0, 5);
  var a = areaById('k$c5') ?? areaById('k${c5.substring(0, 4)}0') ?? (c5 == '28185' ? areaById('songdo') : null);
  if (a == null) {
    // 12-24: 둘 이상으로 나눈 큰 구 — 예전엔 여기서 못 찾아 네모 어림으로 넘어갔음 (구월동 → 간석)
    final parts = [for (final x in areas) if (x.id.startsWith('k${c5}_')) x];
    if (parts.isNotEmpty) {
      await loadAreaSplit();
      final id = splitAreaId(c5, p);
      a = parts.where((x) => x.id == id).firstOrNull ?? (parts..sort((x, y) => meters(p, x.center).compareTo(meters(p, y.center)))).first;
    }
  }
  return (a, dong);
}

/// 고른 집·단지의 동네와 동 이름을 정확히 붙여 돌려준다 (못 알아내면 그대로)
Future<Complex> settled(Complex c) async {
  if (c.id.startsWith('here_')) return c;
  final r = await _areaDongAt(c.pos);
  if (r == null) return c;
  final a = r.$1;
  // 동네 범위 밖(빈칸)으로 둔 단지는 그대로 — 준비된 동네에 든 단지만 바로잡음
  final id = a == null || (c.areaId.isEmpty && !a.ready) ? c.areaId : a.id;
  if (id == c.areaId && r.$2 == c.dong) return c;
  return Complex(id: c.id, name: c.name, addr: c.addr, areaId: id, lat: c.lat, lng: c.lng, dong: r.$2);
}

/// 저장된 단지의 동네가 네모 범위 어림으로 잘못 붙어 있으면 바로잡아 저장 (앱 켤 때)
Future<void> fixComplexArea() async {
  final c = complex.value;
  if (c == null) return;
  final n = await settled(c);
  final now = complex.value;
  if (identical(n, c) || now == null || now.id != c.id) return;
  await setComplex(n);
}

/// 자리 → (도로명, 지번, 건물 이름)
Future<(String, String, String)?> addressAt(LatLng p) async {
  final j = await kkGet('v2/local/geo/coord2address.json', {'x': '${p.longitude}', 'y': '${p.latitude}'});
  final docs = j?['documents'];
  if (docs is! List || docs.isEmpty || docs.first is! Map) return null;
  final d = docs.first as Map;
  final r = d['road_address'] is Map ? d['road_address'] as Map : const {}, a = d['address'] is Map ? d['address'] as Map : const {};
  return ('${r['address_name'] ?? ''}'.trim(), '${a['address_name'] ?? ''}'.trim(), '${r['building_name'] ?? ''}'.trim());
}

/// 주택·빌라 찾기 결과 한 줄
class HouseHit {
  String name; // 건물 이름 (없으면 빈칸)
  final String road, jibun;
  final double lat, lng;
  HouseHit(this.name, this.road, this.jibun, this.lat, this.lng);
  String get title => name.isNotEmpty ? name : (road.isNotEmpty ? road : jibun);
  // 건물 이름이 제목이면 도로명, 지번은 「구월동 201-119」만 짧게 — 두 주소를 늘 같이 보여 어디인지 바로 알게
  String get sub {
    final jb = RegExp(r'(\S+(?:동|리|가|읍|면)\s+(?:산\s*)?\d+(?:-\d+)?)$').firstMatch(jibun)?.group(1) ?? jibun;
    return [if (name.isNotEmpty && road.isNotEmpty) road, if (road.isNotEmpty || name.isNotEmpty) jb].where((x) => x.isNotEmpty).join(' · ');
  }
}

/// 주소 찾기 결과와 건물 이름 찾기 결과를 한 집에 한 줄로 합침
/// (12-24 대표님: 같은 집이 「인주대로618번길 15」와 「부원A주택」 두 줄로 따로, 주소도 서로 엇갈려 나왔음)
List<HouseHit> mergeHouses(List<Map> addrs, List<Map> places) {
  String k(String s) => s.replaceAll(RegExp(r'\s'), '');
  final out = <HouseHit>[];
  HouseHit? same(String road, String jibun) => out.where((h) => (road.isNotEmpty && k(h.road) == k(road)) || (jibun.isNotEmpty && k(h.jibun) == k(jibun))).firstOrNull;
  void add(String name, String road, String jibun, dynamic y, dynamic x, {bool living = true}) {
    final lat = double.tryParse('$y'), lng = double.tryParse('$x');
    if (lat == null || lng == null) return;
    final h = same(road, jibun);
    if (h == null) {
      out.add(HouseHit(name, road, jibun, lat, lng));
    } else if (h.name.isEmpty && living) {
      h.name = name; // 같은 주소의 가게 이름은 집 이름으로 쓰지 않음
    }
  }

  for (final d in addrs) {
    // 동 이름만·길 이름만 찾은 것은 동네 한가운데라 집 자리로 쓸 수 없음
    if ('${d['address_type']}' == 'REGION' || '${d['address_type']}' == 'ROAD') continue;
    final r = d['road_address'] is Map ? d['road_address'] as Map : const {}, a = d['address'] is Map ? d['address'] as Map : const {};
    add('${r['building_name'] ?? ''}'.trim(), '${r['address_name'] ?? ''}'.trim(), '${a['address_name'] ?? (r.isEmpty ? d['address_name'] : null) ?? ''}'.trim(), d['y'], d['x']);
  }
  for (final d in places) {
    final n = '${d['place_name'] ?? ''}'.trim(), c = '${d['category_name'] ?? ''}';
    final living = c.contains('주거시설') || RegExp(r'주택|빌라|연립|맨션|하이츠|빌리지|원룸|다가구|다세대').hasMatch('$c $n');
    add(n, '${d['road_address_name'] ?? ''}'.trim(), '${d['address_name'] ?? ''}'.trim(), d['y'], d['x'], living: living);
  }
  return out;
}

// 단지가 어느 동네 소속인지: 준비된 동네 범위 안이면 그 동네, 아니면 빈칸(그 자리에서 불러오기 모드)
String areaIdAt(LatLng p) {
  final a = areaAt(p);
  return a != null && a.ready && a.contains(p) ? a.id : '';
}

/// 전국 어디든 단지 찾기 — 이름(q)으로, 또는 위치(near) 둘레로
Future<List<Complex>> kkComplexes({String q = '', LatLng? near}) async {
  await loadAreas();
  final docs = <Map>[];
  if (q.trim().isNotEmpty) {
    final t = q.trim();
    docs.addAll(await kkAll('keyword', {'query': t, if (near != null) 'x': '${near.longitude}', if (near != null) 'y': '${near.latitude}'}));
    if (!t.contains('아파트')) docs.addAll(await kkAll('keyword', {'query': '$t 아파트'}, pages: 2));
  } else if (near != null) {
    for (final kw in ['아파트', '주상복합', '오피스텔']) {
      docs.addAll(await kkAll('keyword', {'query': kw, 'x': '${near.longitude}', 'y': '${near.latitude}', 'radius': '2500', 'sort': 'distance'}, pages: kw == '아파트' ? 3 : 1));
    }
  }
  final seen = <String>{};
  final out = <Complex>[];
  for (final d in docs) {
    final name = '${d['place_name'] ?? ''}'.trim();
    final cname = '${d['category_name'] ?? ''}';
    final last = cname.split('>').last.trim();
    if (!_aptKinds.contains(last) || _aptSkip.any(name.contains)) continue;
    final id = '${d['id']}';
    final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
    if (lat == null || lng == null || !seen.add(id)) continue;
    final p = LatLng(lat, lng);
    out.add(Complex(id: id, name: name, addr: '${d['road_address_name'] ?? ''}'.isNotEmpty ? '${d['road_address_name']}' : '${d['address_name'] ?? ''}', areaId: areaIdAt(p), lat: lat, lng: lng));
  }
  if (near != null) out.sort((a, b) => meters(near, a.pos).compareTo(meters(near, b.pos)));
  return out;
}

/// 이 자리의 시군구 코드 5자리 (예: 강남구 11680) — 전국 동네(k<코드>)면 그대로, 아니면 카카오 행정구역으로 (대표님 11-29 전국)
final Map<String, String> _sgg = {};
Future<String> sggOf(Complex c) async {
  final m = RegExp(r'^k(\d{5})').firstMatch(c.areaId);
  if (m != null) return m.group(1)!;
  if (c.areaId == 'songdo') return '28185';
  final key = '${c.lat.toStringAsFixed(3)},${c.lng.toStringAsFixed(3)}';
  final have = _sgg[key];
  if (have != null) return have;
  final j = await kkGet('v2/local/geo/coord2regioncode.json', {'x': '${c.lng}', 'y': '${c.lat}'});
  var code = '';
  for (final d in (j?['documents'] as List? ?? const [])) {
    if (d is Map && d['region_type'] == 'B') code = '${d['code'] ?? ''}';
  }
  code = code.length >= 5 ? code.substring(0, 5) : '';
  if (code.isNotEmpty) _sgg[key] = code;
  return code;
}
