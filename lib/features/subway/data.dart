// 지하철 자료 (지하철 담당: 본부, 대표님 요청 11-24)
// web/data/subway/st_<동네>.json — 동네 지하철역 위치 + 역별 시간표 (collector/features/subway.py 가 주 1회 모음)
// 인천1·2호선은 실시간 도착이 공개되지 않아 「시간표 기준」으로 다음 열차를 계산한다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data.dart';
import '../../core/nav.dart';
import '../../core/dg.dart';
import '../../core/keys.dart';
import '../../core/kk.dart';

/// 시간표 시각 「2401」 → 「00:01」 (자정 넘은 열차는 시간표에 24시 넘게 들어 있음)
String hm24(String t) {
  if (t.length < 4) return t;
  final h = (int.tryParse(t.substring(0, 2)) ?? 0) % 24;
  return '${h.toString().padLeft(2, '0')}:${t.substring(2, 4)}';
}

class Departure {
  final int mins; // 지금부터 몇 분 뒤
  final String hhmm, end; // 출발 시각 「0532」, 종착역
  final int secs; // 남은 초 (12-14 대표님: 시간표 기준이니 초 단위로 실시간 카운트)
  const Departure(this.mins, this.hhmm, this.end, [this.secs = -1]);
  // 12-14 화면: 밤에 「252분」처럼 나옴 — 한 시간 넘게 남으면 분 대신 출발 시각(첫차 05:29)
  // 10분 안이면 「4분 33초」처럼 초까지 (1초마다 줄어듦)
  String get minsText {
    if (mins <= 0 && secs <= 30) return '곧 출발';
    if (mins >= 60) return clock;
    if (secs >= 0 && mins < 10) return '$mins분 ${(secs % 60).toString().padLeft(2, '0')}초';
    return '$mins분';
  }
  String get clock => hm24(hhmm); // 「2401」 → 「00:01」 (12-16)
}

class Station {
  final String name, line, id;
  final LatLng pos;
  final Map<String, List<(String, String)>> tt; // 「01U」 → [(hhmm, 종착)]
  final String prev, next2; // 앞 역(U 방향) · 뒤 역(D 방향) — 「이전역 ‹ 이 역 › 다음역」 띠
  // 서울·수도권 실시간 역의 하루 전체 시간표 (12-11 대표님 — 홈에서 지도 앱으로 날리지 말고 앱 안 「전체 시간표」로). tt 는 실시간 곧 올 열차
  final Map<String, List<(String, String)>> full;
  const Station({required this.name, required this.line, required this.id, required this.pos, required this.tt, this.prev = '', this.next2 = '', this.full = const {}});

  bool get hasTable => tt.isNotEmpty || full.isNotEmpty;

  /// 하루 전체 시간표가 있나 (실시간만 받은 역은 없음) — 「전체 시간표」 줄을 띄울지
  bool get hasFull => full.isNotEmpty || (id != 'sw' && tt.isNotEmpty);

  /// 「전체 시간표」 창에 넘길 시간표 역 (실시간 역이면 하루 시간표로 바꿔서)
  Station get asTable => full.isEmpty ? this : Station(name: name, line: line, id: 'swt', pos: pos, tt: full, prev: prev, next2: next2);

  // 이 역에서 떠나는 방향만 (끝역은 한 방향뿐 — 송도달빛축제공원·인천 등)
  List<String> get dirs => [for (final ud in ['U', 'D']) if (tt.keys.any((k) => k.endsWith(ud)) || full.keys.any((k) => k.endsWith(ud))) ud];

  // 오늘 요일 구분: 01 평일 · 02 토요일 · 03 일요일(공휴일도 일요일 시간표)
  static String dayCode(DateTime now) => now.weekday == DateTime.saturday ? '02' : (now.weekday == DateTime.sunday ? '03' : '01');

  /// 방향(U 상행 · D 하행)별 지금 이후 열차 n대
  // 12-16 대표님 (밤 12시 3분 예술회관: 홈 카드에 아침 열차만, 전체 시간표엔 3대 더 있었음):
  //   자정 넘은 열차는 시간표에 「2401」(24시 01분)로 들어 있는데, 0시 3분을 하루 처음(0시)으로 세어
  //   아침 5시 열차가 먼저 걸렸음 → 새벽 0~3시는 전날 시간표의 연장으로 셈 (전체 시간표 창·막차 계산과 같은 기준)
  List<Departure> next(String ud, DateTime now, {int n = 3}) {
    // 12-06 대표님: 2분 40초 남았으면 3분이 아니라 2분 (올림 말고 내림 — 그래야 안 놓침). 초까지 따져 셈
    final clock = now.hour * 3600 + now.minute * 60 + now.second;
    final night = now.hour < 4;
    final svc = dayCode(night ? now.subtract(const Duration(hours: 4)) : now); // 운행일 (새벽은 전날)
    final cur = night ? clock + 86400 : clock;
    final out = <Departure>[];
    // after: 이보다 이른 열차는 건너뜀 · base: 남은 시간 기준 · wrap: 0~3시 표기(0001)를 24시 넘김으로
    void scan(List<(String, String)> list, int after, int base, bool wrap) {
      for (final (t, end) in list) {
        if (out.length >= n) return;
        if (t.length < 4) continue;
        var h = int.tryParse(t.substring(0, 2));
        final mi = int.tryParse(t.substring(2, 4));
        if (h == null || mi == null) continue;
        if (wrap && h < 4) h += 24;
        final six = t.length >= 6;
        final dep = h * 3600 + mi * 60 + (six ? int.tryParse(t.substring(4, 6)) ?? 0 : 0);
        // 시간표는 분 단위라 그 분이 시작되고 30초까지는 「곧 출발」로 남겨 둠
        if (dep + (six ? 0 : 30) < after) continue;
        out.add(Departure(dep <= base ? 0 : (dep - base) ~/ 60, t.substring(0, 4), end, dep <= base ? 0 : dep - base));
      }
    }

    if (id == 'sw') {
      scan(_of(dayCode(now), ud), clock, clock, false); // 실시간 곧 올 열차 (지금 시각 그대로)
    } else {
      scan(_ofIn(tt, svc, ud), cur, cur, true);
    }
    // 12-14 대표님 (저녁 7시 압구정·한남 「오늘 열차 끝 · 막차 18:57」인데 전체 시간표엔 열차가 있음):
    //   서울 실시간은 방향마다 곧 올 열차 한두 대뿐이고, 받아 둔 묶음이 지나면 비어 버림 → 모자라면 하루 시간표로 채움
    if (out.length < n && full.isNotEmpty) {
      final after = out.isEmpty ? cur : cur + out.last.secs + 90; // 실시간 열차와 겹치지 않게 그 뒤 열차부터
      scan(_ofIn(full, svc, ud), after, cur, true);
    }
    // 새벽에 전날 열차가 다 끝났으면 오늘 첫차부터 (예전처럼)
    if (night && out.isEmpty) {
      scan(_ofIn(full.isNotEmpty ? full : tt, dayCode(now), ud), clock, clock, false);
    }
    return out;
  }

  /// 이 열차가 방향 대표 종착역과 다른 곳까지만 가면 「계양행」, 같으면 '' (12-16 대표님: 막차 무렵 종점이 다름)
  String shortEnd(Departure d, String ud, DateTime now) {
    final e = cleanEnd(d.end);
    if (e.isEmpty) return '';
    final main = dest(ud, now).replaceAll(RegExp(r'행$'), '');
    return e == main ? '' : '$e행';
  }

  /// 열차 한 대의 행선지 (그 열차의 종착역, 없으면 방향 대표)
  String destOf(Departure d, String ud, DateTime now) {
    final e = cleanEnd(d.end);
    return e.isEmpty ? dest(ud, now) : '$e행';
  }

  /// 행선지 이름 (「검단호수공원행」): 그 방향에서 가장 많이 가는 종착역
  String dest(String ud, DateTime now) {
    final t = _main(ud, now);
    return t.endsWith(' 방면') ? '${t.substring(0, t.length - 3)}행' : t;
  }

  /// 방향 이름: 그 방향 막차 종착역 기준 「계양 방면」
  /// 2호선 본선은 두 방향 다 「성수 방면」이라 내선·외선을 붙임 (12-29)
  String towards(String ud, DateTime now) {
    final t = _main(ud, now);
    final city = id == 'bs' || id == 'dg'; // 부산·대구 2호선은 종점이 달라 해당 없음
    return t == '성수 방면' && !city && line.contains('2호선') ? '$t (${ud == 'U' ? '내선' : '외선'})' : t;
  }

  String _main(String ud, DateTime now) {
    final list = full.isNotEmpty ? asTable._of(dayCode(now), ud) : _of(dayCode(now), ud); // 실시간 역은 하루 시간표로 방향 이름
    if (list.isEmpty) return ud == 'U' ? '상행' : '하행';
    final counts = <String, int>{};
    for (final (_, e) in list) {
      if (okEnd(e)) counts[e] = (counts[e] ?? 0) + 1;
    }
    if (counts.isEmpty) return ud == 'U' ? '상행' : '하행';
    final top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    return '${top.replaceAll(RegExp(r'역$'), '')} 방면';
  }

  /// 그날(01 평일·02 토·03 일) 한 방향 전체 시간표 — 「전체 시간표」 창 (대표님 12-07)
  List<(String, String)> day(String code, String ud) => _of(code, ud);

  // 그날 시간표 — 토요일 표가 없는 노선(서울교통공사 등)은 휴일 표, 그것도 없으면 평일 표 (12-11)
  List<(String, String)> _of(String code, String ud) => _ofIn(tt, code, ud);
  static List<(String, String)> _ofIn(Map<String, List<(String, String)>> m, String code, String ud) => m['$code$ud'] ?? (code == '02' ? m['03$ud'] : null) ?? m['01$ud'] ?? const [];

  /// 이 역에 요일별 시간표가 따로 있나 (없으면 요일 고르기 칸을 숨김)
  bool hasDay(String code) => tt.keys.any((k) => k.startsWith(code));

  /// 첫차 시각
  String first(String ud, DateTime now) {
    final list = _of(dayCode(now), ud); // 12-15: 토요일 표가 없는 노선(동해선·서울 대부분)도 휴일 표로 첫차 (첫차는 오늘 아침)
    if (list.isEmpty) return '';
    return hm24(list.first.$1);
  }

  /// 막차의 행선지 (막차는 끝까지 안 가는 일이 많음 — 「계양행」, 12-16)
  String lastDest(String ud, DateTime now) {
    final src = full.isNotEmpty ? full : tt;
    final list = _ofIn(src, dayCode(now.hour < 4 ? now.subtract(const Duration(hours: 4)) : now), ud);
    final e = list.isEmpty ? '' : cleanEnd(list.last.$2);
    return e.isEmpty ? dest(ud, now) : '$e행';
  }

  /// 막차 시각
  String last(String ud, DateTime now) {
    if (full.isNotEmpty) return asTable.last(ud, now); // 12-14: 실시간 역의 막차는 실시간 마지막 열차가 아니라 하루 시간표 막차
    final list = _of(dayCode(now.hour < 4 ? now.subtract(const Duration(hours: 4)) : now), ud); // 새벽은 전날 밤 막차 (12-16)
    if (list.isEmpty) return '';
    return hm24(list.last.$1);
  }
}

final Map<String, List<Station>> _cache = {};

Future<List<Station>> stationsOf(String areaId) async {
  if (areaId.isEmpty) return const [];
  final have = _cache[areaId];
  if (have != null) return have;
  final j = await getJsonKept('${dataBase}subway/st_$areaId.json', kKeepWeek);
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
    final pick = await prefGet('bus.goApp') ?? (isIOS ? 'apple' : '');
    if (pick == 'apple' && await openAppleMaps(appleMapsSearch('${s.name}역 ${s.line}', lat: s.pos.latitude, lng: s.pos.longitude))) return;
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
// 서울·수도권: 서울열린데이터광장 실시간 도착 (다리 /sw/<역>, 20초 묶음) → 곧 올 열차를 시간표 칸에 채움 (대표님 11-30)
// (국토부 TAGO 지하철 시간표는 서비스가 폐기돼 쓰지 않음)
const _swLine = {
  '1001': '1호선', '1002': '2호선', '1003': '3호선', '1004': '4호선', '1005': '5호선', '1006': '6호선', '1007': '7호선', '1008': '8호선', '1009': '9호선',
  '1061': '중앙선', '1063': '경의중앙선', '1065': '공항철도', '1067': '경춘선', '1075': '수인분당선', '1077': '신분당선', '1092': '우이신설선', '1093': '서해선', '1081': '경강선', '1032': 'GTX-A',
};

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

bool _sameLine(String a, String b) {
  final da = a.replaceAll(RegExp(r'\D'), ''), db = b.replaceAll(RegExp(r'\D'), '');
  if (da.isNotEmpty || db.isNotEmpty) return da == db;
  final wa = a.replaceAll(RegExp(r'[선\s]'), ''), wb = b.replaceAll(RegExp(r'[선\s]'), '');
  return wa.isNotEmpty && wb.isNotEmpty && (wa.contains(wb) || wb.contains(wa));
}

bool _capital(LatLng p) => p.latitude > 36.9 && p.latitude < 38.0 && p.longitude > 126.3 && p.longitude < 127.6;

// 서울 역 이름 (괄호 붙은 이름: 증산 → 증산(명지대앞)) — 하루 한 번 다리가 모아 줌
List<String>? _swNames;
Future<String> _seoulName(String name) async {
  if (_swNames == null) {
    try {
      final r = await http.get(Uri.parse('$kDataProxy/swn'), headers: dgHeaders).timeout(const Duration(seconds: 10));
      final j = r.statusCode == 200 ? jsonDecode(utf8.decode(r.bodyBytes)) : null;
      _swNames = j is List ? [for (final x in j) '$x'] : const [];
    } catch (_) {
      _swNames = const [];
    }
  }
  final l = _swNames!;
  if (l.contains(name)) return name;
  for (final n in l) {
    if (n.startsWith('$name(')) return n;
  }
  // 6호선 응암처럼 서울시 자료에 「응암순환(상선)」으로만 있는 역
  for (final n in l) {
    if (n.startsWith(name)) return n;
  }
  return name;
}

/// 서울 실시간 도착 → {'U': [(hhmm, 종착)], 'D': [...]} (상행·내선 = U)
Future<Map<String, List<(String, String)>>> _seoulLive(String name0, String line) async {
  if (kDataProxy.isEmpty) return const {};
  try {
    final name = await _seoulName(name0);
    final r = await http.get(Uri.parse('$kDataProxy/sw/${Uri.encodeComponent(name)}'), headers: dgHeaders).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return const {};
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final list = j is Map ? j['realtimeArrivalList'] : null;
    if (list is! List) return const {};
    final now = DateTime.now();
    final out = <String, List<(String, String)>>{};
    for (final x in list) {
      if (x is! Map) continue;
      final ln = _swLine['${x['subwayId']}'] ?? '';
      if (line.isNotEmpty && ln.isNotEmpty && !_sameLine(ln, line)) continue;
      final ud = ('${x['updnLine']}'.contains('상') || '${x['updnLine']}'.contains('내')) ? 'U' : 'D';
      // 12-14 화면 확인판(옥수 경의중앙·압구정로데오 수인분당 「곧 도착 · 곧 도착」): 코레일 노선은 남은 초(barvlDt)를 0 으로 줌
      //   → 예전엔 0 을 「1분 뒤」로 넣어 1분 뒤부터 모든 열차가 「곧 도착」으로 굳었음.
      //   0 이면 도착 상태(arvlCd)·「[n]번째 전역」으로 어림하고, 그것도 없으면 빼서 하루 시간표가 채우게 함
      var secs = int.tryParse('${x['barvlDt']}') ?? 0;
      if (secs <= 0) {
        final cd = '${x['arvlCd'] ?? ''}';
        final n = int.tryParse(RegExp(r'\[(\d+)\]').firstMatch('${x['arvlMsg2'] ?? ''}')?.group(1) ?? '');
        secs = cd == '0' || cd == '1' ? 20 : (cd == '3' || cd == '4' || cd == '5' ? 100 : (n != null ? n * 120 : 0));
        if (secs <= 0) continue;
      }
      final t = now.add(Duration(seconds: secs));
      var dest = '${x['bstatnNm'] ?? ''}'.replaceAll('행', '').trim();
      if (!okEnd(dest)) dest = ''; // 12-19 수정 지시서 1-5: 「-2」 같은 값이 와도 「-2행」으로 내보내지 않음 (비우면 방향 대표 행선지)
      // 실시간은 초까지 (hhmmss) — 남은 분을 정확히 내림하려고 (12-06)
      final th = t.day != now.day ? t.hour + 24 : t.hour; // 밤 11시 58분 + 3분 = 「2401」 (0001 이면 이미 지난 열차로 빠짐, 12-16)
      out.putIfAbsent(ud, () => []).add(('${th.toString().padLeft(2, '0')}${t.minute.toString().padLeft(2, '0')}${t.second.toString().padLeft(2, '0')}', dest));
    }
    for (final v in out.values) {
      v.sort((a, b) => a.$1.compareTo(b.$1));
    }
    return out;
  } catch (_) {
    return const {};
  }
}

/// 이 자리 둘레 역 (가까운 순, 호선별 따로) — 수도권은 가까운 4곳에 실시간 도착을 채움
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
  final jobs = <Future<void>>[];
  for (final d in docs) {
    final name = _shortName('${d['place_name'] ?? ''}');
    final line = _lineOf(d);
    final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
    if (name.isEmpty || lat == null || lng == null || !seen.add('$name|$line')) continue;
    final i = out.length;
    out.add(Station(name: name, line: line, id: '', pos: LatLng(lat, lng), tt: const {}));
    if (i >= 5) continue; // 12-14: 상세 화면이 5곳을 보여 주니 5곳 다 채움 (5번째 역만 「시간표를 준비하고 있어요」였음)
    jobs.add(() async {
      out[i] = await _fill(name, line, LatLng(lat, lng));
    }());
  }
  await Future.wait(jobs);
  return out;
}

// 역 하나에 시간표(·수도권 실시간)와 앞 역·뒤 역을 채움
Future<Station> _fill(String name, String line, LatLng pos) async {
  final day = Station.dayCode(DateTime.now());
  var st = Station(name: name, line: line, id: '', pos: pos, tt: const {});
  if (!_capital(pos)) {
    // 12-14 전국 점검: 여주(경강선)·천안·아산(1호선)·춘천(경춘선)·전곡처럼 수도권 네모 밖 광역철도역은
    //   시간표가 수도권 자료(sw)에 있는데도 안 찾아 「다음 열차 없음」 — 다른 도시가 아니면 수도권 자료에서 찾음
    final city = _metroCity(pos).isEmpty ? 'sw' : _metroCity(pos);
    var tt = await _metroTT(city, name, line);
    var from = city;
    // 12-15 전국 점검: 부산 동해선(일광)·부산김해경전철(박물관)·대구 대경선은 도시 자료에 없고
    //   광역 시간표(sw, subway_sw.py 가 권역 밖 광역·경전철도 받음)에 있음 → 도시 자료에 없으면 sw 에서 다시 찾음
    if (tt.isEmpty && city != 'sw') {
      tt = await _metroTT('sw', name, line);
      from = 'sw';
    }
    if (tt.isNotEmpty) st = Station(name: name, line: line, id: from == 'sw' ? 'swt' : from, pos: pos, tt: tt);
  } else {
    // 12-11 대표님: 실시간 숫자는 그대로, 하루 전체 시간표도 같이 (subway_sw.py 가 모아 둔 것)
    final got = await Future.wait([_seoulLive(name, line), _metroTT('sw', name, line)]);
    final live = got[0], table = got[1];
    if (live.isNotEmpty) {
      st = Station(name: name, line: line, id: 'sw', pos: pos, tt: {for (final e in live.entries) '$day${e.key}': e.value}, full: table);
    } else if (table.isNotEmpty) {
      st = Station(name: name, line: line, id: 'swt', pos: pos, tt: table); // 실시간이 안 올 때는 시간표로 계산
    }
  }
  return _withNb(st);
}

/// 옆 역으로 넘겨 볼 때 — 둘레 목록(2km)에 없는 역도 그 자리에서 찾아 채움 (12-14)
Future<Station?> stationNamed(String name, String line, LatLng near) async {
  try {
    final docs = await kkAll('keyword', {'query': '$name역 $line', 'category_group_code': 'SW8', 'x': '${near.longitude}', 'y': '${near.latitude}', 'sort': 'distance'}, pages: 1);
    for (final d in docs) {
      if (_shortName('${d['place_name'] ?? ''}').replaceAll(RegExp(r'\(.*?\)'), '') != name.replaceAll(RegExp(r'\(.*?\)'), '')) continue;
      if (!_sameLine(_lineOf(d), line)) continue;
      final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
      if (lat == null || lng == null) continue;
      final s = await _fill(name, line, LatLng(lat, lng));
      return s.hasTable ? s : null;
    }
  } catch (_) {}
  return null;
}

// ---------------- 앞 역 · 뒤 역 (12-14 대표님 「이전역도 없고」) ----------------
// 그 자리에서 찾은 역(서울·부산 등 전국)은 옆 역 자료가 없어 홈 카드가 「‹ 앞 역 · 이 역 · 뒤 역 ›」 띠 대신
// 방면 두 줄로 바뀌어 보였다 → 철도산업정보센터 공식 역 순서(kric_routes.json)로 앞·뒤 역을 채움.
// 앞 역 = U(상행·내선) 열차가 가는 쪽. 방향은 그 방면 열차의 종착역이 순서에서 어느 쪽인지로 정함
Map? _kric;
const _kricCode = {'': '01', 'sw': '01', 'bs': '02', 'dg': '03', 'gj': '04', 'dj': '05'};

String _nmK(String s) {
  var n = s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(' ', '').trim();
  if (n.length > 2 && n.endsWith('역')) n = n.substring(0, n.length - 1);
  return n;
}

Future<Station> _withNb(Station s) async {
  if (s.prev.isNotEmpty || s.next2.isNotEmpty || !s.hasTable) return s;
  try {
    _kric ??= (await getJsonKept('${dataBase}subway/kric_routes.json', kKeepWeek)) as Map? ?? const {};
    final regs = (_kric!['regions'] as Map?)?[_kricCode[_capital(s.pos) ? '' : _metroCity(s.pos)] ?? '01'];
    if (regs is! List) return s;
    final me = _nmK(s.name);
    final dests = <String, Set<String>>{'U': {}, 'D': {}};
    for (final m in [s.tt, s.full]) {
      m.forEach((k, v) {
        final ud = k.endsWith('U') ? 'U' : 'D';
        for (final t in v) {
          if (t.$2.isNotEmpty) dests[ud]!.add(_nmK(t.$2));
        }
      });
    }
    var prev = '', next2 = '';
    for (final ln in regs) {
      if (ln is! Map || !_sameLine('${ln['name']}', s.line)) continue;
      if ('${ln['name']}'.contains('인천') != s.line.contains('인천')) continue; // 부평 1호선이 인천1호선 옆 역을 집던 것 (12-29)
      for (final r in (ln['routes'] as List? ?? const [])) {
        if (r is! Map) continue;
        final st = [for (final n in (r['st'] as List? ?? const [])) '$n'];
        final i = st.indexWhere((n) => _nmK(n) == me);
        if (i < 0) continue;
        // 2호선 본선(도는 줄): 역 순서가 내선 방향 — 내선(U) 열차가 가는 쪽이 앞 역 (12-29)
        if (st.length > 3 && _nmK(st.first) == _nmK(st.last)) {
          final m = st.length - 1;
          return Station(name: s.name, line: s.line, id: s.id, pos: s.pos, tt: s.tt, full: s.full, prev: _nmK(st[(i + 1) % m]), next2: _nmK(st[(i - 1 + m) % m]));
        }
        final lo = i > 0 ? _nmK(st[i - 1]) : '', hi = i + 1 < st.length ? _nmK(st[i + 1]) : '';
        // U 열차 종착이 순서 앞쪽이면 앞 역 = lo
        var vote = 0;
        for (final ud in ['U', 'D']) {
          for (final d in dests[ud]!) {
            final j = st.indexWhere((n) => _nmK(n) == d);
            if (j < 0 || j == i) continue;
            vote += (j < i) == (ud == 'U') ? 1 : -1;
          }
        }
        final uLow = vote >= 0;
        if (prev.isEmpty) prev = uLow ? lo : hi;
        if (next2.isEmpty) next2 = uLow ? hi : lo;
        // 회사가 바뀌는 역(사당 아래 남태령·온수·지축 등)은 두 회사 줄에 나뉘어 있어 다른 줄에서 마저 찾음 (12-29)
        if (prev.isNotEmpty && next2.isNotEmpty) break;
      }
      if (prev.isNotEmpty && next2.isNotEmpty) break;
    }
    if (prev.isNotEmpty || next2.isNotEmpty) {
      return Station(name: s.name, line: s.line, id: s.id, pos: s.pos, tt: s.tt, full: s.full, prev: prev, next2: next2);
    }
  } catch (_) {}
  return s;
}

// ---------------- 부산·광주: 공공 시간표 (collector/features/subway_metro.py 가 주 1회 받아 둠, 11-30) ----------------
String _metroCity(LatLng p) {
  final a = p.latitude, o = p.longitude;
  if (a > 35.0 && a < 35.45 && o > 128.85 && o < 129.32) return 'bs'; // 부산·양산
  if (a > 35.05 && a < 35.26 && o > 126.74 && o < 127.0) return 'gj'; // 광주
  if (a > 35.75 && a < 36.05 && o > 128.35 && o < 128.85) return 'dg'; // 대구 (12-01)
  if (a > 36.25 && a < 36.47 && o > 127.25 && o < 127.5) return 'dj'; // 대전 (12-01)
  return '';
}

final Map<String, Map<String, String>> _metroIdx = {};
final Map<String, Map<String, List<(String, String)>>> _metroTTCache = {}; // 홈 카드가 20초마다 다시 불러도 시간표 파일은 한 번만

String _lineKey(String s) => s.trim().replaceAll(RegExp(r'\s|선$|철도|호'), '');

Future<Map<String, List<(String, String)>>> _metroTT(String city, String name0, String line) async {
  try {
    var idx = _metroIdx[city];
    if (idx == null) {
      final j = await getJsonKept('${dataBase}subway/$city/idx.json', kKeepWeek);
      idx = j is Map ? {for (final e in j.entries) '${e.key}': '${e.value}'} : <String, String>{};
      _metroIdx[city] = idx;
    }
    final name = name0.replaceAll(RegExp(r'\(.*?\)'), '').trim();
    String? code;
    if (city == 'sw') {
      // 수도권: 노선 이름을 줄여 맞춤 (1호선→1 · 인천1호선→인천1 · 수인분당선→수인분당 · 공항철도→공항) — subway_sw.py line_key 와 같은 규칙
      final lk = _lineKey(line);
      code = idx['$name|$lk'];
      if (code == null) {
        for (final e in idx.entries) {
          if (!e.key.startsWith('$name|')) continue;
          final k = e.key.substring(name.length + 1);
          // 숫자만인 노선(1호선)은 정확히 맞을 때만 — 「1」이 「인천1」에 붙지 않게
          if (lk.isEmpty || (RegExp(r'\D').hasMatch(lk) && (k.contains(lk) || lk.contains(k)))) {
            code = e.value;
            break;
          }
        }
      }
    } else {
      final ln = line.replaceAll(RegExp(r'\D'), '');
      code = idx['$name|$ln'];
      // 도시 지하철이 아닌 노선(동해선·김해경전철·대경선)은 이름만으로 찾지 않음 — 「동해선 벡스코」가 2호선 벡스코 시간표를 집지 않게 (12-15)
      if (code == null && ln.isEmpty && !RegExp(r'동해|경전철|대경').hasMatch(line)) {
        for (final e in idx.entries) {
          if (e.key.startsWith('$name|')) code = e.value;
        }
      }
    }
    if (code == null) return const {};
    final ck = '$city/$code';
    final had = _metroTTCache[ck];
    if (had != null) return had;
    final j = await getJsonKept('${dataBase}subway/$city/$code.json', kKeepWeek);
    final raw = j is Map ? j['tt'] : null;
    if (raw is! Map) return const {};
    final tt = <String, List<(String, String)>>{};
    raw.forEach((k, v) {
      if (v is List) {
        tt['$k'] = [
          for (final r in v)
            if (r is List && r.isNotEmpty && '${r[0]}'.length == 4) ('${r[0]}', r.length > 1 ? '${r[1]}' : ''),
        ];
      }
    });
    _metroTTCache[ck] = tt;
    return tt;
  } catch (_) {
    return const {};
  }
}


// ---------------- 바탕화면 위젯용 (12-05) ----------------
/// 서울시 실시간 도착에 쓰는 역 이름 (괄호 붙은 이름)
Future<String> seoulStationName(String name) => _seoulName(name);

/// 이 노선과 다른 노선 번호 (실시간 도착에서 걸러 낼 것)
List<String> swOtherLines(String line) => [for (final e in _swLine.entries) if (!_sameLine(e.value, line)) e.key];

// ---------------- 막차 역산용 (12-11) ----------------
/// 이 자리(역 좌표)·역 이름·노선의 하루 전체 시간표 — 수도권은 sw, 부산·대구·대전·광주는 각 도시 자료
Future<Map<String, List<(String, String)>>> dayTimetable(LatLng p, String name, String line) async {
  final city = _capital(p) ? 'sw' : _metroCity(p);
  final c = city.isEmpty ? 'sw' : city; // 수도권 네모 밖 광역철도역(여주·천안·춘천 등)도 수도권 자료에 있음 (12-14)
  final tt = await _metroTT(c, name, line);
  if (tt.isNotEmpty || c == 'sw') return tt;
  return _metroTT('sw', name, line); // 부산 동해선·김해경전철·대구 대경선 (12-15)
}


/// 홈 위젯이 보여 줄 역 목록을 단지별로 기억 (대표님 12-14 「위젯 사라짐」)
/// 역 찾기(카카오)가 한 번 실패하면 빈 목록이 와도 마지막으로 잘 받은 목록을 보여 주고, 다시 부른다.
/// 세 번 연속 비어야 「2km 안에 역 없음」으로 보고 위젯을 숨긴다. (test/failure_scenarios_test.dart ④)
class NearKeeper {
  final Map<String, List<Station>> _last = {};
  final Map<String, int> _empties = {};

  /// 방금 받은 목록 → 보여 줄 목록
  List<Station> take(String key, List<Station> got) {
    if (got.isNotEmpty) {
      _empties[key] = 0;
      _last[key] = got;
      return got;
    }
    _empties[key] = (_empties[key] ?? 0) + 1;
    return _last[key] ?? const [];
  }

  int empties(String key) => _empties[key] ?? 0;

  /// 다시 불러 봐야 하나 (몇 초 뒤)
  bool retry(String key) => empties(key) > 0 && empties(key) < 3;

  /// 위젯을 숨겨도 되나 — 세 번 물어도 비었고 기억한 목록도 없을 때만
  bool hide(String key, List<Station>? shown) => shown != null && shown.isEmpty && empties(key) >= 3;
}

final nearKeeper = NearKeeper();


/// 행선지로 쓸 수 있는 이름인가 — 글자(한글·영문)가 하나도 없으면 깨진 값 (12-19 「-2행 7분 30초」)
bool okEnd(String e) => RegExp(r'[가-힣A-Za-z]').hasMatch(e);

/// 종착역 이름 정리 (「역」「행」 떼기, 깨진 값은 '')
String cleanEnd(String e) {
  final t = e.replaceAll(RegExp(r'역$'), '').replaceAll(RegExp(r'행$'), '').trim();
  return okEnd(t) ? t : '';
}
