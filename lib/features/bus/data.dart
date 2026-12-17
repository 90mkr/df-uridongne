// 단지 앞 버스 — 자료 (이 폴더는 단지 앞 버스 담당 방만 고침)
//
// 국토교통부 TAGO (공공데이터포털, 열쇠 kDataGoKrKey) — 서울을 뺀 전국 시내버스
//   정류소정보    BusSttnInfoInqireService/getCrdntPrxmtSttnList        좌표 둘레 정류장
//   도착정보      ArvlInfoInqireService/getSttnAcctoArvlPrearngeInfoList  정류장에 오는 버스
//   노선정보      BusRouteInfoInqireService/getRouteInfoIem              기점·종점·첫차·막차·배차
//                 BusRouteInfoInqireService/getRouteAcctoThrghSttnList    노선이 지나는 정류장
//   위치정보      BusLcInfoInqireService/getRouteAcctoBusLcList          노선 위 버스 위치
//
// 단지 둘레 정류장은 collector/features/bus.py 가 매주 미리 모아 web/data/bus/near_<동네>.json 에 둔다
// (크롬 미리보기에서도 정류장은 보이게). 없으면 앱이 바로 부른다.
// 실시간 자료는 같은 주소를 30초 안에 다시 부르지 않는다.
import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/widgets.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/dg.dart';
import '../../core/keys.dart';

const _base = 'https://apis.data.go.kr/1613000';

// ---------------- 모양 ----------------
class Stop {
  final String id, name, no;
  final int city;
  final LatLng pos;
  const Stop({required this.id, required this.name, required this.no, required this.city, required this.pos});

  Map<String, dynamic> toJson() => {'i': id, 'n': name, 'no': no, 'c': city, 'y': pos.latitude, 'x': pos.longitude};
  static Stop? fromJson(dynamic j) {
    if (j is! Map || j['y'] == null || j['x'] == null || j['i'] == null) return null;
    return Stop(
      id: '${j['i']}',
      name: '${j['n'] ?? ''}',
      no: '${j['no'] ?? ''}',
      city: int.tryParse('${j['c']}') ?? 0,
      pos: LatLng((j['y'] as num).toDouble(), (j['x'] as num).toDouble()),
    );
  }
}

class Arrival {
  final String routeId, routeNo, type;
  final int secs; // 도착까지 초
  final int left; // 남은 정류장 수
  final String vehicle; // 저상버스 등
  const Arrival({required this.routeId, required this.routeNo, required this.type, required this.secs, required this.left, required this.vehicle});

  int get mins => (secs / 60).ceil();
  bool get soon => secs <= 120 || left <= 1;
  String get minsText => soon ? '곧 도착' : '$mins분';
  String get leftText => left <= 0 ? '정류장 도착' : '$left정거장 전';
  bool get lowFloor => vehicle.contains('저상');
}

class RouteInfo {
  final String id, no, type, start, end, first, last, gap;
  const RouteInfo({required this.id, required this.no, required this.type, required this.start, required this.end, required this.first, required this.last, required this.gap});
}

class RouteStop {
  final String id, name, no;
  final int ord, updown;
  final LatLng? pos;
  const RouteStop({required this.id, required this.name, required this.no, required this.ord, required this.updown, this.pos});
}

class BusOnRoute {
  final String nodeId, nodeName, vehicleNo;
  final int ord;
  final LatLng? pos;
  const BusOnRoute({required this.nodeId, this.nodeName = '', required this.vehicleNo, required this.ord, this.pos});
}

// ---------------- 부르기 ----------------
// 결과: 성공이면 item 목록(없으면 빈 목록), 실패면 null
// gov: 우리 문제가 아니라 나라 버스 정보 서버(국토교통부 TAGO)가 거부·무응답 — 이용자에게 이유를 알려 줌 (대표님 12-12)
enum BusErr { none, noKey, blocked, fail, gov }

BusErr lastErr = BusErr.none;

final Map<String, (DateTime, List<Map>)> _cache = {};

Future<List<Map>?> _call(String path, Map<String, String> q, {Duration keep = const Duration(seconds: 30), int retry = 1}) async {
  if (!hasDataKey) {
    lastErr = BusErr.noKey;
    return null;
  }
  final qs = q.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');
  // 본부 11-23: 공공데이터 중간 다리 경유 (열쇠는 다리 서버에만). 잘 안 바뀌는 목록은 다리에서 12시간 묶음
  final url = '$_base/$path?_type=json&$qs';
  final hit = _cache[url];
  if (hit != null && DateTime.now().difference(hit.$1) < keep) return hit.$2;
  try {
    final r = await dgGet(url, cache: keep.inSeconds > 3600 ? 43200 : 30);
    if (r.statusCode != 200) {
      lastErr = r.statusCode >= 500 ? BusErr.gov : BusErr.fail;
      return null;
    }
    final body = utf8.decode(r.bodyBytes).trim();
    if (!body.startsWith('{')) {
      lastErr = BusErr.fail; // 열쇠 오류 등은 XML 로 온다
      return null;
    }
    final j = jsonDecode(body);
    final resp = j is Map ? j['response'] : null;
    final head = resp is Map ? resp['header'] : null;
    final code = head is Map ? '${head['resultCode'] ?? ''}' : '';
    if (code == '99' && retry > 0) {
      // 동시 접속 한도 — 잠깐 쉬고 한 번 더
      await Future.delayed(const Duration(milliseconds: 1500));
      return await _call(path, q, keep: keep, retry: retry - 1);
    }
    if (code.isNotEmpty && code != '00' && code != '0') {
      // 99 「가용한 세션이 존재하지 않습니다」 등 — 서버 쪽 사정 (12-12 보령·서산: 몇 시간째 거부)
      lastErr = code == '99' || code == '22' || code == '1' ? BusErr.gov : BusErr.fail;
      return null;
    }
    final bodyMap = resp is Map ? resp['body'] : null;
    final items = bodyMap is Map ? bodyMap['items'] : null;
    final it = items is Map ? items['item'] : null;
    final list = <Map>[];
    if (it is List) {
      list.addAll(it.whereType<Map>());
    } else if (it is Map) {
      list.add(it);
    }
    _cache[url] = (DateTime.now(), list);
    lastErr = BusErr.none;
    return list;
  } catch (_) {
    // 크롬 미리보기는 공공데이터 서버가 막혀(CORS) 여기로 온다
    lastErr = kIsWeb ? BusErr.blocked : BusErr.fail;
    return null;
  }
}

String _s(dynamic v) => v == null ? '' : '$v'.trim();
int _i(dynamic v) => int.tryParse(_s(v)) ?? 0;
double? _d(dynamic v) => double.tryParse(_s(v));

String _hm(dynamic v) {
  if (_s(v).isEmpty) return '';
  final s = _s(v).padLeft(4, '0');
  if (s.length < 4) return '';
  return '${s.substring(0, 2)}:${s.substring(2, 4)}';
}

String routeTypeShort(String t) {
  final s = t.replaceAll('버스', '').trim();
  return s.isEmpty ? '시내' : s;
}

// ---------------- 단지 둘레 정류장 ----------------
/// 단지 둘레 정류장 범위 (대표님 12-07: 800m → 2km)
const kStopRange = 2000.0;

final Map<String, Map?> _nearFiles = {};
final Map<String, List<Stop>> _nearLive = {};

Future<List<Stop>> stopsNear(Complex c) async {
  // 1) 미리 모은 자료
  if (!_nearFiles.containsKey(c.areaId)) {
    final j = await getJsonKept('${dataBase}bus/near_${c.areaId}.json', kKeepMonth);
    _nearFiles[c.areaId] = j is Map ? j['near'] as Map? : null;
  }
  final pre = _nearFiles[c.areaId]?[c.id];
  if (pre is List && pre.isNotEmpty) {
    return _sorted([for (final x in pre) Stop.fromJson(x)].whereType<Stop>().toList(), c.pos);
  }
  // 2) 전국 정류장 한 벌 (store bus/grid, 한 달에 한 번 새로 — 대표님 12-12 「정류장이 이동하는 것도 아닌데」)
  //    나라 서버에 묻지 않으니 한도를 안 쓰고, 나라 서버가 거부해도(보령·서산) 정류장은 나온다. 서울은 TAGO 에 없어 비어 있음.
  // 12-14 대표님 화면(압구정 미성2차 → 「반포역 · 1.8km」): 서울은 전국 정류장 한 벌(TAGO)에 서울 정류장이 없고
  //   경기 광역버스가 서는 몇 곳만 있어, 그걸 먼저 쓰면 강 건너 먼 정류장이 「단지 앞」이 됨 → 서울은 서울시 자료를 먼저
  final have = _nearLive[c.id];
  if (have != null && have.isNotEmpty) return have;
  if (inSeoul(c.pos)) {
    final l = await _seoulNear(c.pos);
    if (l.isNotEmpty) {
      _nearLive[c.id] = l;
      return l;
    }
  }
  final grid = await _gridNear(c.pos);
  if (grid.isNotEmpty) return grid;
  // 12-15 전국 점검(양구·영월·산청·강진 군청 둘레 「정부 서버 응답 지연」 지속): 전국 정류장 한 벌을 빠짐없이 받았는데
  //   2km 안에 정류장이 없으면, 나라 서버가 그때 거부해도 어차피 정류장이 없는 곳 → 「서버 지연」 대신 「정류장 없음 + 길찾기」 안내
  final gridAll = _gridAllOk && !inSeoul(c.pos);
  // 3) 바로 부르기
  // 서울은 TAGO 에 없어 서울시 버스정보시스템으로 (대표님 11-29)
  if (inSeoul(c.pos)) {
    final l = await _seoulNear(c.pos);
    if (l.isNotEmpty) {
      _nearLive[c.id] = l;
      return l;
    }
  }
  // 12-07 대표님: 둘레 범위 2km. 가운데 한 번 불러 정류장이 3곳 미만이면(외곽·시골)
  // 둘레 1.2km 여섯 곳을 더 불러 채움 — 정류장 많은 동네는 한 번으로 끝 (사용량 아낌)
  final out = <Stop>[];
  final seen = <String>{};
  Future<bool> grab(double lat, double lng) async {
    final items = await _call('BusSttnInfoInqireService/getCrdntPrxmtSttnList',
        {'gpsLati': lat.toStringAsFixed(6), 'gpsLong': lng.toStringAsFixed(6), 'numOfRows': '40', 'pageNo': '1'},
        keep: const Duration(hours: 12));
    if (items == null) return false;
    for (final x in items) {
      final y = _d(x['gpslati']), g = _d(x['gpslong']);
      final id = _s(x['nodeid']);
      if (y == null || g == null || id.isEmpty || !seen.add(id)) continue;
      out.add(Stop(id: id, name: _s(x['nodenm']), no: _s(x['nodeno']), city: _i(x['citycode']), pos: LatLng(y, g)));
    }
    return true;
  }

  if (!await grab(c.lat, c.lng)) {
    if (gridAll && lastErr == BusErr.gov) lastErr = BusErr.none;
    return const [];
  }
  if (out.where((s) => meters(c.pos, s.pos) <= kStopRange).length < 3) {
    for (var k = 0; k < 6; k++) {
      final a = k * 3.14159265 / 3;
      await grab(c.lat + 0.0108 * math.cos(a), c.lng + 0.0135 * math.sin(a));
    }
  }
  final list = _sorted(out, c.pos).where((s) => meters(c.pos, s.pos) <= kStopRange).take(20).toList();
  if (list.isNotEmpty) _nearLive[c.id] = list; // 빈 결과는 기억하지 않음 (한 번 실패로 계속 빈칸 방지, 12-14)
  if (list.isEmpty && gridAll && lastErr == BusErr.gov) lastErr = BusErr.none;
  return list;
}

final Map<String, List<Stop>?> _gridCells = {};
bool _gridAllOk = false; // 마지막 _gridNear 가 걸치는 칸을 하나도 빠짐없이 받았나
String _cellKey(double v) => ((v / 0.1).floor() * 0.1).toStringAsFixed(1);
Future<List<Stop>> _gridNear(LatLng p) async {
  // 2km 둘레가 걸치는 0.1도 칸(최대 4칸)만 받는다
  final keys = <String>{};
  for (final dy in const [-0.02, 0.02]) {
    for (final dx in const [-0.025, 0.025]) {
      keys.add('${_cellKey(p.latitude + dy)}_${_cellKey(p.longitude + dx)}');
    }
  }
  final out = <Stop>[];
  _gridAllOk = true;
  for (final k in keys) {
    if (!_gridCells.containsKey(k)) {
      final j = await getJsonKept('${storeBase}bus/grid/$k.json', kKeepMonth);
      final l = j is Map ? j['stops'] : null;
      // 12-13 대표님 화면(앱 · 현위치): 한 번 못 받으면 빈칸을 기억해 앱을 껐다 켜기 전까지 「정류장 자료를 모으고 있어요」에 멈춤
      // → 받기에 실패한 것(j == null)은 기억하지 않고 다음에 다시 받음. 파일은 있는데 정류장이 없는 칸만 빈칸으로 기억
      if (j == null) {
        _gridAllOk = false;
        continue;
      }
      _gridCells[k] = l is List ? [for (final x in l) Stop.fromJson(x)].whereType<Stop>().toList() : null;
    }
    out.addAll(_gridCells[k] ?? const []);
  }
  return _sorted(out.where((s) => meters(p, s.pos) <= kStopRange).toList(), p).take(20).toList();
}

List<Stop> _sorted(List<Stop> l, LatLng p) => l..sort((a, b) => meters(p, a.pos).compareTo(meters(p, b.pos)));

// ---------------- 도착 ----------------
// 12-14 대표님: 새로 고칠 때마다 나라 서버가 됐다 안 됐다 해서 「정보 없음」이 깜빡임 → 못 읽으면 직전에 받은 결과에서
// 지난 시간만큼 빼서 보여 줌. 2분 30초 넘게 계속 못 읽을 때만 오류 안내.
const _keepSecs = 150;
final Map<String, (DateTime, List<Arrival>)> _lastArr = {};

/// 마지막으로 서버에서 실제로 받은 시각 (화면의 「○초 전 갱신」용)
DateTime? arrivalsAt(Stop s) => _lastArr['${s.city}/${s.id}']?.$1;

// 12-15 대표님(홈 단지 앞 버스): 30초마다 새로 받을 때 한 번 늦으면 「불러오고 있어요」로 튀었다가 다시 나오고를 반복
// → 직전에 잘 받은 도착 정보가 있으면 받은 뒤 지난 시간만큼 빼서 그대로 이어 보여 준다.
//   몇 번 연달아(직전 성공에서 3분 넘게) 못 받을 때만 null → 화면이 안내 문구를 띄움.
final Map<String, (List<Arrival>, DateTime)> _goodArr = {};
const kArrHold = Duration(minutes: 3);

Future<List<Arrival>?> arrivalsSteady(Stop s) async {
  final a = await arrivals(s);
  if (a != null) {
    _goodArr[s.id] = (a, DateTime.now());
    if (lastArrOk) _saveArr(s.id, a);
    return a;
  }
  return heldArrivals(s.id);
}

/// 방금 받은 도착이 서버에서 새로 온 것인지 (false = 실패해서 직전 것을 어림한 것)
bool lastArrOk = false;

/// 12-15 대표님: 서버가 늦거나 한 번 거절하면 30초 동안 멍하니 기다리던 것 → 실패하면 이 간격으로 바로 다시 물음 (그 뒤엔 평소 30초)
const kArrRetry = [2, 4, 8, 15];

// ---- 앱을 다시 열었을 때 바로 보여 줄 지난 도착 (휴대폰에 저장, 12-15) ----
const _arrSaveKey = 'bus_arr_last_v1';
const kArrSavedMax = Duration(minutes: 10);
Map<String, dynamic>? _saved;

Future<Map<String, dynamic>> _savedMap() async {
  if (_saved != null) return _saved!;
  try {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_arrSaveKey);
    final j = raw == null ? null : jsonDecode(raw);
    _saved = j is Map ? Map<String, dynamic>.from(j) : {};
  } catch (_) {
    _saved = {};
  }
  return _saved!;
}

Future<void> _saveArr(String stopId, List<Arrival> l) async {
  try {
    final m = await _savedMap();
    m[stopId] = {
      't': DateTime.now().millisecondsSinceEpoch,
      'a': [for (final a in l) {'r': a.routeId, 'n': a.routeNo, 'y': a.type, 's': a.secs, 'l': a.left, 'v': a.vehicle}],
    };
    // 정류장 20곳까지만 (오래된 것부터 지움)
    if (m.length > 20) {
      final ks = m.keys.toList()..sort((a, b) => ((m[a] as Map)['t'] as int).compareTo((m[b] as Map)['t'] as int));
      for (final k in ks.take(m.length - 20)) {
        m.remove(k);
      }
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_arrSaveKey, jsonEncode(m));
  } catch (_) {}
}

/// 지난번에 받아 둔 도착에서 지난 시간을 뺀 어림값 (10분 넘었으면 null) — 화면엔 「어림」 표시와 함께
Future<(List<Arrival>, DateTime)?> savedArrivals(Stop s) async {
  final held = _goodArr[s.id];
  if (held != null) return (heldArrivals(s.id) ?? const <Arrival>[], held.$2);
  final m = await _savedMap();
  final e = m[s.id];
  if (e is! Map) return null;
  final t = DateTime.fromMillisecondsSinceEpoch((e['t'] as num?)?.toInt() ?? 0);
  final gone = DateTime.now().difference(t);
  if (gone > kArrSavedMax || gone.isNegative) return null;
  final sec = gone.inSeconds;
  final out = <Arrival>[];
  for (final x in (e['a'] as List? ?? const [])) {
    if (x is! Map) continue;
    final secs = ((x['s'] as num?) ?? 0).toInt() - sec;
    if (secs <= -30) continue; // 이미 지나간 버스
    out.add(Arrival(
      routeId: '${x['r']}',
      routeNo: '${x['n']}',
      type: '${x['y']}',
      secs: secs.clamp(0, 1 << 30),
      left: (((x['l'] as num?) ?? 0).toInt() - sec ~/ 90).clamp(0, 1 << 30),
      vehicle: '${x['v'] ?? ''}',
    ));
  }
  if (out.isEmpty) return null;
  return (out, t);
}

/// 12-15: 3.5초 안에 답이 없으면 같은 요청을 하나 더 보내 먼저 온 답을 씀 (몰린 서버가 한 요청만 붙잡고 있을 때)
Future<T?> _hedged<T>(Future<T?> Function() f, {Duration after = const Duration(milliseconds: 3500)}) {
  final c = Completer<T?>();
  var pending = 1;
  void take(T? v) {
    if (c.isCompleted) return;
    if (v != null) {
      c.complete(v);
      return;
    }
    pending--;
    if (pending == 0) c.complete(null);
  }

  f().then(take, onError: (_) => take(null));
  Timer(after, () {
    if (c.isCompleted) return;
    pending++;
    f().then(take, onError: (_) => take(null));
  });
  return c.future;
}

/// 직전에 받은 도착에서 지난 시간을 뺀 것 (없거나 오래됐으면 null)
List<Arrival>? heldArrivals(String stopId, {DateTime? now}) {
  final g = _goodArr[stopId];
  if (g == null) return null;
  final gone = (now ?? DateTime.now()).difference(g.$2);
  if (gone > kArrHold) return null;
  final sec = gone.inSeconds;
  return [
    for (final a in g.$1)
      if (a.secs - sec > -30) // 이미 지나간 버스는 뺌
        Arrival(
          routeId: a.routeId,
          routeNo: a.routeNo,
          type: a.type,
          secs: (a.secs - sec).clamp(0, 1 << 30),
          left: (a.left - sec ~/ 90).clamp(0, 1 << 30), // 한 정거장 약 1분 반으로 어림
          vehicle: a.vehicle,
        ),
  ];
}

/// 시험용: 직전 성공 기록 넣기
void debugHoldArrivals(String stopId, List<Arrival> l, DateTime at) => _goodArr[stopId] = (l, at);

Future<List<Arrival>?> arrivals(Stop s) async {
  final k = '${s.city}/${s.id}';
  final got = await _hedged(() => _arrivalsRaw(s));
  final prev = _lastArr[k];
  final age = prev == null ? 1 << 30 : DateTime.now().difference(prev.$1).inSeconds;
  // 빈 결과도 직전에 버스가 있었고 1분 안이면 서버가 잠깐 비운 것으로 봄
  final bad = got == null || (got.isEmpty && prev != null && prev.$2.isNotEmpty && age <= 60);
  lastArrOk = !bad;
  if (!bad) {
    _lastArr[k] = (DateTime.now(), got);
    return got;
  }
  if (prev == null || age > _keepSecs) return got;
  return [
    for (final a in prev.$2)
      if (a.secs - age > -30)
        Arrival(routeId: a.routeId, routeNo: a.routeNo, type: a.type, secs: (a.secs - age).clamp(0, 1 << 30), left: a.left, vehicle: a.vehicle),
  ];
}

Future<List<Arrival>?> _arrivalsRaw(Stop s) async {
  if (s.city == kSeoulCity) return _seoulArrivals(s);
  if (s.city == 21 && s.id.startsWith('BSB')) {
    final b = await _busanArrivals(s);
    if (b != null && b.isNotEmpty) return b;
  }
  final items = await _call('ArvlInfoInqireService/getSttnAcctoArvlPrearngeInfoList', {'cityCode': '${s.city}', 'nodeId': s.id, 'numOfRows': '60', 'pageNo': '1'});
  if (items == null) return null;
  final out = [
    for (final x in items)
      Arrival(
        routeId: _s(x['routeid']),
        routeNo: _s(x['routeno']),
        type: _s(x['routetp']),
        secs: _i(x['arrtime']),
        left: _i(x['arrprevstationcnt']),
        vehicle: _s(x['vehicletp']),
      ),
  ]..sort((a, b) => a.secs.compareTo(b.secs));
  return out;
}

// 노선마다 가장 먼저 오는 버스 + 그다음 버스
class RouteArrivals {
  final Arrival first;
  final Arrival? next;
  const RouteArrivals(this.first, this.next);
}

List<RouteArrivals> byRoute(List<Arrival> list) {
  final m = <String, List<Arrival>>{};
  for (final a in list) {
    m.putIfAbsent(a.routeId.isEmpty ? a.routeNo : a.routeId, () => []).add(a);
  }
  final out = [for (final l in m.values) RouteArrivals(l.first, l.length > 1 ? l[1] : null)];
  out.sort((a, b) => a.first.secs.compareTo(b.first.secs));
  return out;
}

// ---------------- 노선 ----------------
final Map<String, RouteInfo?> _infos = {};
final Map<String, List<RouteStop>> _routeStops = {};

Future<RouteInfo?> routeInfo(int city, String routeId) async {
  final k = '$city/$routeId';
  if (_infos.containsKey(k)) return _infos[k];
  if (city == kSeoulCity) return _infos[k] = await _seoulRouteInfo(routeId); // 12-11 서울 노선 화면
  final items = await _call('BusRouteInfoInqireService/getRouteInfoIem', {'cityCode': '$city', 'routeId': routeId}, keep: const Duration(hours: 12));
  if (items == null) return null;
  final x = items.isEmpty ? null : items.first;
  final gap = _s(x?['intervaltime']);
  final info = x == null
      ? null
      : RouteInfo(
          id: routeId,
          no: _s(x['routeno']),
          type: _s(x['routetp']),
          start: _s(x['startnodenm']),
          end: _s(x['endnodenm']),
          first: _hm(x['startvehicletime']),
          last: _hm(x['endvehicletime']),
          gap: gap.isEmpty || gap == '0' ? '' : '$gap분',
        );
  _infos[k] = info;
  return info;
}

Future<List<RouteStop>> routeStops(int city, String routeId) async {
  final k = '$city/$routeId';
  final have = _routeStops[k];
  if (have != null) return have;
  if (city == kSeoulCity) {
    final l = await _seoulRouteStops(routeId);
    if (l.isNotEmpty) _routeStops[k] = l;
    return l;
  }
  final items = await _call('BusRouteInfoInqireService/getRouteAcctoThrghSttnList', {'cityCode': '$city', 'routeId': routeId, 'numOfRows': '300', 'pageNo': '1'},
      keep: const Duration(hours: 12));
  if (items == null) return const [];
  final out = <RouteStop>[];
  for (final x in items) {
    final y = _d(x['gpslati']), lng = _d(x['gpslong']);
    out.add(RouteStop(
      id: _s(x['nodeid']),
      name: _s(x['nodenm']),
      no: _s(x['nodeno']),
      ord: _i(x['nodeord']),
      updown: _i(x['updowncd']),
      pos: y == null || lng == null ? null : LatLng(y, lng),
    ));
  }
  out.sort((a, b) => a.ord.compareTo(b.ord));
  _routeStops[k] = out;
  return out;
}

Future<List<BusOnRoute>?> busesOn(int city, String routeId) async {
  if (city == kSeoulCity) return _seoulBuses(routeId); // 12-11 대표님: 서울도 버스가 노선 위에서 움직이게
  final items = await _call('BusLcInfoInqireService/getRouteAcctoBusLcList', {'cityCode': '$city', 'routeId': routeId, 'numOfRows': '100', 'pageNo': '1'});
  if (items == null) return null;
  return [
    for (final x in items)
      BusOnRoute(
        nodeId: _s(x['nodeid']),
        nodeName: _s(x['nodenm']),
        vehicleNo: _s(x['vehicleno']),
        ord: _i(x['nodeord']),
        pos: _d(x['gpslati']) != null && _d(x['gpslong']) != null ? LatLng(_d(x['gpslati'])!, _d(x['gpslong'])!) : null,
      ),
  ];
}

// 이 정류장 다음 정류장 이름 (「○○ 방면」 표시용) — 정류장을 지나는 노선 하나로 알아낸다
// 도착 버스가 없어도(밤·첫차 전) 「정류장 경유 노선」 목록으로 찾는다. 노선·정류장 목록은 12시간 묶어 둠
final Map<String, String> _toward = {};

Future<List<String>> _routeIdsAt(Stop s) async {
  final items = await _call('BusSttnInfoInqireService/getSttnThrghRouteList', {'cityCode': '${s.city}', 'nodeid': s.id, 'numOfRows': '50', 'pageNo': '1'},
      keep: const Duration(hours: 12));
  return [for (final x in items ?? const <Map>[]) _s(x['routeid'])].where((e) => e.isNotEmpty).toList();
}

Future<String> towardOf(Stop s, [List<Arrival> arr = const []]) async {
  if (s.city == kSeoulCity) return _seoulToward[s.id] ?? '';
  final have = _toward[s.id];
  if (have != null) return have;
  final ids = <String>{for (final a in arr.take(2)) if (a.routeId.isNotEmpty) a.routeId};
  if (ids.isEmpty) ids.addAll((await _routeIdsAt(s)).take(3));
  for (final r in ids) {
    final list = await routeStops(s.city, r);
    final i = list.indexWhere((x) => x.id == s.id);
    if (i >= 0 && i + 1 < list.length && list[i + 1].name.isNotEmpty) {
      final n = list[i + 1].name;
      _toward[s.id] = n;
      // 12-17 대표님 「송도sk뷰 방면은 그 동네 사람만 알아」: 앞으로 15정거장 안의 큰 이정표(역·터미널·시청 등)
      for (final x in list.skip(i + 1).take(15)) {
        final m = _landRe.firstMatch(x.name.trim());
        if (m != null) {
          _landmark[s.id] = x.name.replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').trim();
          break;
        }
      }
      return n;
    }
  }
  return '';
}

String? towardCached(Stop s) => _toward[s.id];

// 큰 이정표 — 이 정류장에서 타면 어디 쪽으로 가는지 한눈에 (「인천대입구역 쪽」)
final Map<String, String> _landmark = {};
final _landRe = RegExp(r'(역|터미널|시청|구청|군청|대학교|병원)(\s*\([^)]*\))?$');
String landmarkCached(Stop s) => _landmark[s.id] ?? '';

/// 어느 쪽에서 타는지 한 마디: 「인천대입구역 쪽으로 가요」, 이정표가 없으면 「다음 정류장 ○○」
String dirText(Stop s, String toward, {bool short = false}) {
  final lm = landmarkCached(s);
  if (lm.isNotEmpty && lm != s.name) return short ? '$lm 쪽' : '$lm 쪽으로 가요';
  if (toward.isNotEmpty) return short ? '다음 $toward' : '다음 정류장 $toward';
  return '';
}

/// 같은 이름 정류장이 길 양쪽에 있을 때 이 정류장이 어느 쪽인지 — 기준(단지·집·내 위치)에 가까운 쪽 / 길 건너
/// (12-17 대표님 「후문이라도 앞에도 후문, 길 건너도 후문이라 헷갈렸다」) 같은 이름이 250m 안에 없으면 빈칸
String sideOf(Stop s, List<Stop> all, LatLng from, String near) {
  final same = all.where((x) => x.id != s.id && x.name == s.name && meters(x.pos, s.pos) < 250).toList();
  if (same.isEmpty) return '';
  final d = meters(from, s.pos);
  return same.every((x) => meters(from, x.pos) >= d) ? near : '길 건너';
}

// 처음 열 때 보여 줄 가까운 정류장 2곳 — 가장 가까운 곳 + 길 건너 같은 이름 정류장(없으면 그다음 가까운 곳)
List<Stop> nearPair(List<Stop> all, LatLng p) {
  final l = [...all]..sort((a, b) => meters(p, a.pos).compareTo(meters(p, b.pos)));
  if (l.isEmpty) return const [];
  final a = l.first;
  final b = l.skip(1).where((s) => s.name == a.name && meters(a.pos, s.pos) < 400).firstOrNull ?? (l.length > 1 ? l[1] : null);
  return [a, if (b != null) b];
}

// ---------------- 자주 타는 정류장 ----------------
Future<List<Stop>> pinnedStops() async {
  try {
    final s = await prefGet('bus.pinned');
    if (s == null || s.isEmpty) return [];
    final j = jsonDecode(s);
    return [for (final x in (j is List ? j : const [])) Stop.fromJson(x)].whereType<Stop>().toList();
  } catch (_) {
    return [];
  }
}

/// 자주 타는 정류장·즐겨찾기 버스가 바뀔 때마다 1씩 오름 — 홈 카드가 듣고 바로 다시 고름
/// (12-13 대표님: 정문을 고정했는데 홈 카드는 계속 후문 — 홈 카드가 앱을 열 때 한 번만 골라 두고 있었음)
final busPrefsVer = ValueNotifier<int>(0);

Future<void> setPinned(List<Stop> l) async {
  await prefSet('bus.pinned', jsonEncode([for (final s in l) s.toJson()]));
  busPrefsVer.value++;
}

Future<bool> togglePin(Stop s) async {
  final l = await pinnedStops();
  final i = l.indexWhere((x) => x.id == s.id);
  if (i >= 0) {
    l.removeAt(i);
  } else {
    l.insert(0, s);
  }
  await setPinned(l.take(8).toList());
  return i < 0;
}

// 이 단지에서 보여 줄 정류장 순서: 고정한 정류장(1.5km 안) → 가까운 순
Future<List<Stop>> stopsFor(Complex c) async {
  final near = await stopsNear(c);
  final pins = (await pinnedStops()).where((p) => meters(c.pos, p.pos) <= 1500).toList();
  return [...pins, ...near.where((s) => !pins.any((p) => p.id == s.id))];
}

/// 정부 서버 문제일 때 덧붙이는 설명 (니즈콕 고장이 아님을 이해시키기 — 대표님 12-12)
const kGovNote = '니즈콕 오류가 아니에요. 국토교통부 서버에 접속이 몰려 잠시 답을 안 해요. 저절로 다시 불러와요.';

/// 도착 목록이 비었을 때 — 「오는 버스가 없다」고 단정하지 않는다 (대표님 12-12: 잘못된 정보).
/// 정부 버스 정보에 도착 예정이 안 올라온 것일 뿐 버스는 다닐 수 있음. 밤(22~6시)만 첫차·막차 안내.
bool get busNight {
  final h = DateTime.now().hour;
  return h >= 22 || h < 6;
}

String get noArrTitle => busNight ? '지금은 도착 예정 정보가 없어요' : '도착 예정 정보가 아직 안 들어왔어요';
String get noArrSub => busNight
    ? '첫차 전이거나 막차가 끊겼을 수 있어요.'
    : '버스가 없다는 뜻은 아니에요. 정부 버스 정보 서버에 이 정류장 도착 예정이 아직 올라오지 않았어요. 니즈콕이 잠시 뒤 다시 불러와요.';

String errText(BusErr e) => switch (e) {
      BusErr.noKey => '실시간 열쇠를 준비하고 있어요',
      BusErr.blocked => '정부 버스 정보 서버가 지금 답을 주지 않아요',
      BusErr.gov => '국토교통부 버스 정보 서버가 지금 응답하지 않아요',
      _ => '정부 버스 정보 서버가 지금 답을 주지 않아요',
    };

// ---------------- 즐겨찾는 노선 ----------------
Future<List<Map>> favRoutes() async {
  try {
    final s = await prefGet('bus.favRoutes');
    final j = s == null || s.isEmpty ? null : jsonDecode(s);
    return j is List ? j.whereType<Map>().toList() : [];
  } catch (_) {
    return [];
  }
}

Future<bool> isFavRoute(int city, String routeId) async => (await favRoutes()).any((m) => m['r'] == routeId && m['c'] == city);

// 즐겨찾기 버스 (출근 버스 등): 노선 + 타는 정류장(방향) — 고정하면 단지 홈 버스 카드엔 이 버스만 (대표님 11-25)
Future<bool> toggleFavRoute(int city, String routeId, String no, {Stop? stop, String type = ''}) async {
  final l = await favRoutes();
  final i = l.indexWhere((m) => m['r'] == routeId && m['c'] == city);
  if (i >= 0) {
    l.removeAt(i);
  } else {
    l.insert(0, {'c': city, 'r': routeId, 'no': no, 't': type, if (stop != null) 's': stop.toJson()});
  }
  await prefSet('bus.favRoutes', jsonEncode(l.take(20).toList()));
  busPrefsVer.value++;
  return i < 0;
}


// ---------------- 서울 (서울시 버스정보시스템 ws.bus.go.kr — 다리 /sb/ 경유, 공공데이터포털 같은 열쇠) ----------------
const kSeoulCity = 1100; // TAGO 도시 번호와 겹치지 않는 서울 표시
bool inSeoul(LatLng p) => p.latitude > 37.42 && p.latitude < 37.72 && p.longitude > 126.76 && p.longitude < 127.19;
final Map<String, String> _seoulToward = {};

Future<List<Map>?> _sb(String path, Map<String, String> q, {int cache = 30}) async {
  if (kDataProxy.isEmpty) return null;
  final qs = Uri(queryParameters: {...q, 'resultType': 'json', '_c': '$cache'}).query;
  try {
    final r = await http.get(Uri.parse('$kDataProxy/sb/$path?$qs'), headers: dgHeaders).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final head = j is Map ? j['msgHeader'] : null;
    final code = head is Map ? '${head['headerCd'] ?? ''}' : '';
    if (code != '0' && code != '4') return null; // 4: 결과 없음
    final it = (j['msgBody'] as Map?)?['itemList'];
    if (it is List) return [for (final x in it) if (x is Map) x];
    if (it is Map) return [it];
    return const [];
  } catch (_) {
    return null;
  }
}

Future<List<Stop>> _seoulNear(LatLng p) async {
  final items = await _sb('stationinfo/getStationByPos', {'tmX': p.longitude.toStringAsFixed(6), 'tmY': p.latitude.toStringAsFixed(6), 'radius': '1990'}, cache: 43200);
  final out = <Stop>[];
  for (final x in items ?? const <Map>[]) {
    final y = _d(x['gpsY']), lng = _d(x['gpsX']);
    final ars = _s(x['arsId']);
    if (y == null || lng == null || ars.isEmpty || ars == '0') continue;
    out.add(Stop(id: ars, name: _s(x['stationNm']), no: ars, city: kSeoulCity, pos: LatLng(y, lng)));
  }
  return _sorted(out, p).take(20).toList();
}

Future<List<Arrival>?> _seoulArrivals(Stop s) async {
  final items = await _sb('stationinfo/getStationByUid', {'arsId': s.id});
  if (items == null) return null;
  const types = {'1': '공항', '2': '마을', '3': '간선', '4': '지선', '5': '순환', '6': '광역', '7': '인천', '8': '경기', '0': '공용'};
  final out = <Arrival>[];
  for (final x in items) {
    final nx = _s(x['nxtStn']);
    if (nx.isNotEmpty) _seoulToward[s.id] = '$nx 방면';
    final msg = _s(x['arrmsg1']);
    if (msg.contains('운행종료') || msg.contains('출발대기')) continue;
    final left = int.tryParse(RegExp(r'\[(\d+)번째').firstMatch(msg)?.group(1) ?? '') ?? (msg.contains('곧 도착') ? 0 : 99);
    out.add(Arrival(
      routeId: _s(x['busRouteId']),
      routeNo: _s(x['rtNm']),
      type: types[_s(x['routeType'])] ?? '',
      secs: _i(x['traTime1']),
      left: left,
      vehicle: _s(x['busType1']) == '1' ? '저상' : '',
    ));
  }
  out.sort((a, b) => a.secs.compareTo(b.secs));
  return out;
}


// 12-11 대표님: 서울 노선 화면 — 노선 정보·경유 정류장·실시간 버스 위치 (서울시 버스정보시스템)
const _seoulTypes = {'1': '공항', '2': '마을', '3': '간선', '4': '지선', '5': '순환', '6': '광역', '7': '인천', '8': '경기', '0': '공용'};

String _seoulHm(dynamic v) {
  final t = _s(v).replaceAll(RegExp(r'\D'), '');
  if (t.length >= 12) return '${t.substring(8, 10)}:${t.substring(10, 12)}'; // yyyyMMddHHmm..
  if (t.length == 4) return '${t.substring(0, 2)}:${t.substring(2, 4)}';
  return '';
}

Future<RouteInfo?> _seoulRouteInfo(String rid) async {
  final items = await _sb('busRouteInfo/getRouteInfo', {'busRouteId': rid}, cache: 43200);
  if (items == null || items.isEmpty) return null;
  final x = items.first;
  final gap = _s(x['term']);
  return RouteInfo(
    id: rid,
    no: _s(x['busRouteNm']),
    type: _seoulTypes[_s(x['routeType'])] ?? '',
    start: _s(x['stStationNm']),
    end: _s(x['edStationNm']),
    first: _seoulHm(x['firstBusTm']),
    last: _seoulHm(x['lastBusTm']),
    gap: gap.isEmpty || gap == '0' ? '' : '$gap분',
  );
}

// 서울 정류장은 앱에서 「정류소 고유번호(arsId)」로 다룸 — 버스 위치는 정류장 순번(sectOrd)으로 맞춤
final Map<String, List<String>> _seoulStIds = {}; // 노선 → 순번별 정류소 ID(station)

Future<List<RouteStop>> _seoulRouteStops(String rid) async {
  final items = await _sb('busRouteInfo/getStaionByRoute', {'busRouteId': rid}, cache: 43200);
  if (items == null) return const [];
  final out = <RouteStop>[];
  var turned = false;
  final ids = <String>[];
  for (final x in items) {
    final y = _d(x['gpsY']), lng = _d(x['gpsX']);
    final ord = _i(x['seq']);
    out.add(RouteStop(
      id: _s(x['arsId']),
      name: _s(x['stationNm']),
      no: _s(x['arsId']),
      ord: ord,
      updown: turned ? 1 : 0,
      pos: y == null || lng == null ? null : LatLng(y, lng),
    ));
    ids.add(_s(x['station']));
    if (_s(x['transYn']) == 'Y') turned = true; // 회차 정류장 다음부터 돌아오는 길
  }
  out.sort((a, b) => a.ord.compareTo(b.ord));
  _seoulStIds[rid] = ids;
  return out;
}

Future<List<BusOnRoute>?> _seoulBuses(String rid) async {
  final items = await _sb('buspos/getBusPosByRtid', {'busRouteId': rid});
  if (items == null) return null;
  final stops = await routeStops(kSeoulCity, rid);
  final out = <BusOnRoute>[];
  for (final x in items) {
    final ord = _i(x['sectOrd']);
    final y = _d(x['gpsY']), lng = _d(x['gpsX']);
    final st = stops.where((r) => r.ord == ord).firstOrNull;
    final plain = _s(x['plainNo']);
    out.add(BusOnRoute(
      nodeId: st?.id ?? '',
      nodeName: st?.name ?? '',
      vehicleNo: plain.isNotEmpty ? plain : _s(x['vehId']),
      ord: ord,
      pos: y == null || lng == null || y == 0 ? null : LatLng(y, lng),
    ));
  }
  return out;
}

// ---------------- 부산: 부산버스정보시스템 (TAGO 에는 부산 도착이 비어 옴, 대표님 11-30 동래) ----------------
// TAGO 정류장 번호 BSB166030101 → 부산 정류소ID 166030101
String _xv(String item, String tag) => RegExp('<$tag>([^<]*)</$tag>').firstMatch(item)?.group(1)?.trim() ?? '';

Future<List<Arrival>?> _busanArrivals(Stop s) async {
  final id = s.id.replaceAll(RegExp(r'\D'), '');
  if (id.isEmpty) return null;
  final url = 'https://apis.data.go.kr/6260000/BusanBIMS/stopArrByBstopid?bstopid=$id';
  final hit = _cache[url];
  List<Map>? items = hit != null && DateTime.now().difference(hit.$1) < const Duration(seconds: 30) ? hit.$2 : null;
  if (items == null) {
    try {
      final r = await dgGet(url, cache: 30);
      if (r.statusCode != 200) return null;
      final body = utf8.decode(r.bodyBytes);
      items = [
        for (final m in RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(body))
          {for (final t in ['lineno', 'lineid', 'bustype', 'min1', 'station1', 'lowplate1', 'min2', 'station2', 'lowplate2']) t: _xv(m.group(1)!, t)},
      ];
      _cache[url] = (DateTime.now(), items);
    } catch (_) {
      return null;
    }
  }
  final out = <Arrival>[];
  for (final x in items) {
    for (final n in ['1', '2']) {
      final m = int.tryParse('${x['min$n']}');
      if (m == null) continue;
      out.add(Arrival(
        routeId: 'BSB${x['lineid']}', // TAGO 노선 번호와 같은 모양 (노선 화면 열기)
        routeNo: '${x['lineno']}',
        type: '${x['bustype']}'.replaceAll('버스', ''),
        secs: m * 60,
        left: int.tryParse('${x['station$n']}') ?? 99,
        vehicle: '${x['lowplate$n']}' == '1' ? '저상' : '',
      ));
    }
  }
  out.sort((a, b) => a.secs.compareTo(b.secs));
  return out;
}


/// 화면이 지금 보이는지 (다른 탭·다른 앱 뒤면 false) — 30초마다 새로 부르기를 이때만 (12-13: 크롬 탭 여러 개가 계속 불러 다리 부담)
bool busShown() {
  final st = WidgetsBinding.instance.lifecycleState;
  return st == null || st == AppLifecycleState.resumed;
}

