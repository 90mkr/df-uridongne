// 지하철 자료 (지하철 담당: 본부, 대표님 요청 11-24)
// web/data/subway/st_<동네>.json — 동네 지하철역 위치 + 역별 시간표 (collector/features/subway.py 가 주 1회 모음)
// 인천1·2호선은 실시간 도착이 공개되지 않아 「시간표 기준」으로 다음 열차를 계산한다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data.dart';
import '../../core/dg.dart';
import '../../core/kk.dart';

class Departure {
  final int mins; // 지금부터 몇 분 뒤
  final String hhmm, end; // 출발 시각 「0532」, 종착역
  const Departure(this.mins, this.hhmm, this.end);
  String get minsText => mins <= 0 ? '곧 출발' : '$mins분';
  String get clock => '${hhmm.substring(0, 2)}:${hhmm.substring(2, 4)}';
}

class Station {
  final String name, line, id;
  final LatLng pos;
  final Map<String, List<(String, String)>> tt; // 「01U」 → [(hhmm, 종착)]
  final String prev, next2; // 앞 역(U 방향) · 뒤 역(D 방향) — 「이전역 ‹ 이 역 › 다음역」 띠
  const Station({required this.name, required this.line, required this.id, required this.pos, required this.tt, this.prev = '', this.next2 = ''});

  bool get hasTable => tt.isNotEmpty;

  // 이 역에서 떠나는 방향만 (끝역은 한 방향뿐 — 송도달빛축제공원·인천 등)
  List<String> get dirs => [for (final ud in ['U', 'D']) if (tt.keys.any((k) => k.endsWith(ud))) ud];

  // 오늘 요일 구분: 01 평일 · 02 토요일 · 03 일요일(공휴일도 일요일 시간표)
  static String dayCode(DateTime now) => now.weekday == DateTime.saturday ? '02' : (now.weekday == DateTime.sunday ? '03' : '01');

  /// 방향(U 상행 · D 하행)별 지금 이후 열차 n대
  List<Departure> next(String ud, DateTime now, {int n = 3}) {
    final list = tt['${dayCode(now)}$ud'] ?? tt['01$ud'] ?? const [];
    final cur = now.hour * 60 + now.minute;
    final out = <Departure>[];
    for (final (t, end) in list) {
      final m = int.tryParse(t.substring(0, 2))! * 60 + int.tryParse(t.substring(2, 4))!;
      if (m < cur) continue;
      out.add(Departure(m - cur, t, end));
      if (out.length >= n) break;
    }
    return out;
  }

  /// 행선지 이름 (「검단호수공원행」): 그 방향에서 가장 많이 가는 종착역
  String dest(String ud, DateTime now) {
    final t = towards(ud, now);
    return t.endsWith(' 방면') ? '${t.substring(0, t.length - 3)}행' : t;
  }

  /// 방향 이름: 그 방향 막차 종착역 기준 「계양 방면」
  String towards(String ud, DateTime now) {
    final list = tt['${dayCode(now)}$ud'] ?? tt['01$ud'] ?? const [];
    if (list.isEmpty) return ud == 'U' ? '상행' : '하행';
    final counts = <String, int>{};
    for (final (_, e) in list) {
      if (e.isNotEmpty) counts[e] = (counts[e] ?? 0) + 1;
    }
    if (counts.isEmpty) return ud == 'U' ? '상행' : '하행';
    final top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    return '${top.replaceAll(RegExp(r'역$'), '')} 방면';
  }

  /// 첫차 시각
  String first(String ud, DateTime now) {
    final list = tt['${dayCode(now)}$ud'] ?? const [];
    if (list.isEmpty) return '';
    final t = list.first.$1;
    return '${t.substring(0, 2)}:${t.substring(2, 4)}';
  }

  /// 막차 시각
  String last(String ud, DateTime now) {
    final list = tt['${dayCode(now)}$ud'] ?? const [];
    if (list.isEmpty) return '';
    final t = list.last.$1;
    return '${t.substring(0, 2)}:${t.substring(2, 4)}';
  }
}

final Map<String, List<Station>> _cache = {};

Future<List<Station>> stationsOf(String areaId) async {
  if (areaId.isEmpty) return const [];
  final have = _cache[areaId];
  if (have != null) return have;
  final j = await getJson('${dataBase}subway/st_$areaId.json');
  final out = <Station>[];
  for (final x in (j is Map ? (j['st'] as List? ?? const []) : const [])) {
    if (x is! Map) continue;
    final lat = (x['y'] as num?)?.toDouble(), lng = (x['x'] as num?)?.toDouble();
    if (lat == null || lng == null) continue;
    final tt = <String, List<(String, String)>>{};
    final raw = x['tt'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is List) {
          tt['$k'] = [
            for (final r in v)
              if (r is List && r.isNotEmpty && '${r[0]}'.length == 4) ('${r[0]}', r.length > 1 ? '${r[1]}' : ''),
          ];
        }
      });
    }
    final nb = x['nb'] is List ? x['nb'] as List : const [];
    out.add(Station(
      name: '${x['n'] ?? ''}',
      line: '${x['l'] ?? ''}',
      id: '${x['id'] ?? ''}',
      pos: LatLng(lat, lng),
      tt: tt,
      prev: nb.isNotEmpty ? '${nb[0]}' : '',
      next2: nb.length > 1 ? '${nb[1]}' : '',
    ));
  }
  _cache[areaId] = out;
  return out;
}

/// 단지에서 가까운 역 (같은 역 다른 호선은 따로), 최대 km 안
Future<List<Station>> nearStations(Complex c, {double km = 2}) async {
  var all = await stationsOf(c.areaId);
  // 아직 역을 안 모은 동네(서울·부산 등 전국): 그 자리 둘레 역을 바로 찾고 오늘 시간표를 부른다 (대표님 11-29 신사동)
  if (!all.any((s) => meters(c.pos, s.pos) <= km * 1000)) all = await stationsLive(c.pos, km: km);
  final l = all.where((s) => meters(c.pos, s.pos) <= km * 1000).toList()..sort((a, b) => meters(c.pos, a.pos).compareTo(meters(c.pos, b.pos)));
  return l;
}

// 지도 앱에서 이 역 열기 (대표님 11-26: 길찾기처럼 지도 앱으로 바로 넘어가야 편함 — 예전 네이버 모바일 검색은 목록만 나옴)
// 길찾기 칸에서 「다음부터 이 지도로」 고른 앱이 있으면 그 앱, 없으면 카카오맵 → 네이버 지도 앱 → 카카오맵 웹 순서
String naverStationUrl(Station s) => 'https://map.kakao.com/link/search/${Uri.encodeComponent('${s.name}역 ${s.line}')}';

Future<void> openNaverStation(Station s) async {
  final q = Uri.encodeComponent('${s.name}역 ${s.line}');
  if (!kIsWeb) {
    final pick = await prefGet('bus.goApp') ?? '';
    final kakao = 'kakaomap://search?q=$q&p=${s.pos.latitude},${s.pos.longitude}';
    final naver = 'nmap://search?query=$q&appname=kr.designfeel.dongne';
    for (final u in pick == 'naver' ? [naver, kakao] : [kakao, naver]) {
      try {
        if (await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
    }
  }
  await launchUrl(Uri.parse(naverStationUrl(s)), mode: LaunchMode.externalApplication);
}


// ---------------- 그 자리에서 찾기 (전국) ----------------
// 역 위치: 카카오 지하철역 분류(SW8) — 저장하지 않고 부를 때마다 새로
// 역 번호·시간표: 국토교통부 TAGO 지하철정보 (다리가 하루 묶어 둠 — 시간표는 잘 안 바뀜)
const _tago = 'https://apis.data.go.kr/1613000/SubwayInfoService/';
final Map<String, String> _tagoId = {}; // 「신사|3호선」 → TAGO 역 번호 ('' = 못 찾음)
final Map<String, List<(String, String)>> _tagoTt = {}; // 「역번호|0103U」 → 시간표

Future<List<Map>> _tagoItems(String op, Map<String, String> q, {int cache = 86400}) async {
  try {
    final r = await dgGet('$_tago$op?${Uri(queryParameters: {...q, '_type': 'json', 'numOfRows': '400', 'pageNo': '1'}).query}', cache: cache);
    if (r.statusCode != 200) {
      debugPrint('[TAGO] $op ${r.statusCode}');
      return const [];
    }
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (j is Map && j['response'] is! Map) debugPrint('[TAGO] $op ${utf8.decode(r.bodyBytes).substring(0, 200.clamp(0, r.bodyBytes.length))}');
    final items = (((j is Map ? j['response'] : null) as Map?)?['body'] as Map?)?['items'];
    final it = items is Map ? items['item'] : null;
    if (it is List) return [for (final x in it) if (x is Map) x];
    if (it is Map) return [it];
  } catch (_) {}
  return const [];
}

String _shortName(String placeName) {
  final n = placeName.split(' ').first;
  return n.endsWith('역') && n.length > 2 ? n.substring(0, n.length - 1) : n;
}

String _lineOf(Map d) {
  final w = '${d['place_name'] ?? ''}'.split(' ');
  if (w.length > 1) return w.sublist(1).join(' ').trim();
  final cn = '${d['category_name'] ?? ''}';
  return cn.split('>').last.trim();
}

Future<String> _findId(String name, String line) async {
  final key = '$name|$line';
  final have = _tagoId[key];
  if (have != null) return have;
  final found = await _tagoItems('getKwrdFndSubwaySttnList', {'subwayStationName': name}, cache: 604800);
  debugPrint('[역찾기] $name|$line → ${found.length}건 ${found.map((f) => '${f['subwayRouteName']}:${f['subwayStationId']}').join(',')}');
  final digits = line.replaceAll(RegExp(r'\D'), '');
  final words = line.replaceAll(RegExp(r'[0-9호선\s]'), '');
  Map? best;
  for (final f in found) {
    final rn = '${f['subwayRouteName'] ?? ''}';
    if (digits.isNotEmpty && !rn.contains(digits)) continue;
    if (digits.isEmpty && words.length >= 2 && !rn.contains(words.substring(0, 2))) continue;
    best = f;
    break;
  }
  best ??= found.length == 1 ? found.first : null;
  final id = '${best?['subwayStationId'] ?? ''}';
  _tagoId[key] = id;
  return id;
}

Future<List<(String, String)>> _todayTable(String id, String day, String ud) async {
  final key = '$id|$day$ud';
  final have = _tagoTt[key];
  if (have != null) return have;
  final rows = await _tagoItems('getSubwaySttnAcctoSchdulList', {'subwayStationId': id, 'dailyTypeCode': day, 'upDownTypeCode': ud});
  String hhmm(Object? v) {
    final t = '${v ?? ''}'.replaceAll(RegExp(r'\D'), '');
    return t.length >= 4 ? t.substring(0, 4) : '';
  }
  final out = <(String, String)>[];
  for (final r in rows) {
    final t = hhmm(r['depTime']).isNotEmpty ? hhmm(r['depTime']) : hhmm(r['arrTime']);
    if (t.isNotEmpty && t != '0000') out.add((t, '${r['endSubwayStationNm'] ?? ''}'.trim()));
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  debugPrint('[시간표] $id $day$ud → ${rows.length}줄 ${out.length}개');
  _tagoTt[key] = out;
  return out;
}

/// 이 자리 둘레 역 (가까운 순, 호선별 따로) — 가까운 4곳은 오늘 시간표까지
Future<List<Station>> stationsLive(LatLng p, {double km = 2}) async {
  final docs = await kkAll('category', {
    'category_group_code': 'SW8',
    'x': '${p.longitude}',
    'y': '${p.latitude}',
    'radius': '${(km * 1000).round().clamp(100, 20000)}',
    'sort': 'distance',
  }, pages: 2);
  final seen = <String>{};
  final out = <Station>[];
  final day = Station.dayCode(DateTime.now());
  final jobs = <Future<void>>[];
  for (final d in docs) {
    final name = _shortName('${d['place_name'] ?? ''}');
    final line = _lineOf(d);
    final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
    if (name.isEmpty || lat == null || lng == null || !seen.add('$name|$line')) continue;
    final i = out.length;
    out.add(Station(name: name, line: line, id: '', pos: LatLng(lat, lng), tt: const {}));
    if (i >= 4) continue;
    jobs.add(() async {
      final id = await _findId(name, line);
      if (id.isEmpty) return;
      final r = await Future.wait([_todayTable(id, day, 'U'), _todayTable(id, day, 'D')]);
      final tt = <String, List<(String, String)>>{if (r[0].isNotEmpty) '${day}U': r[0], if (r[1].isNotEmpty) '${day}D': r[1]};
      out[i] = Station(name: name, line: line, id: id, pos: LatLng(lat, lng), tt: tt);
    }());
  }
  await Future.wait(jobs);
  return out;
}
