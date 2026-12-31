// 지하철 노선도 (대표님 11-26) — 흰 바탕 노선도가 기본, 필요하면 「지도 위에 보기」.
//  · 손가락으로 키우고 밀기, 키울수록 역 이름이 더 보임 (겹치는 이름은 숨김)
//  · 확대 단계 (대표님 11-28: 키워도 역 사이만 벌어지면 키울 이유가 없음)
//      보통 → 역 이름 / 조금 키움 → 이름 커짐 + 갈아타는 노선 색 점 + 흐린 노선의 역도 보임
//      많이 키움 → 이름 아래 「○○선 환승 · 단지에서 1.2km」「○○행 3분」 / 끝까지 키우면 이름 2.7배·역 동그라미 3.5배 (눈 안 좋은 분)
//  · 환승역은 흰 알약, 우리 단지는 파란 점 + 이름표
//  · 아래: 호선 고르기 → 그 노선 띠(역 순서·환승·우리 역) → 역을 누르면 다음 열차·환승·지도 앱 실시간·길찾기
// 자료: web/data/subway/lines_<권역>.json (collector/features/subway_lines.py 가 주 1회 모음)
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';

import '../../core/here.dart';
import '../../core/nav.dart';
import '../../core/data.dart';
import '../../core/dnmap.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'last_train.dart';
import 'ride.dart';
import 'ride_ctl.dart' show kRideGuide;
import 'ride_page.dart';
import 'route.dart';
import '../bus/go_page.dart' show GoPlace;
import '../bus/route_find.dart' as rf show findRoute; // 12-13 대표님: 버스·지하철 길찾기를 앱 안 통합 화면 하나로

class SubLine {
  final String name;
  final Color color;
  final List<List<LatLng>> paths;
  final List<(String, LatLng)> stations;
  const SubLine(this.name, this.color, this.paths, this.stations);
}

// 확대 단계: 1km 가 화면 몇 점인가 (보통 12km 보기는 약 34)
const _midPx = 52.0; // 여기부터 환승 색 점 · 흐린 노선의 역
const _farPx = 75.0; // 여기부터 이름 아래 작은 정보 줄
const _maxPx = 220.0; // 끝까지 키우면 한 화면에 역 서너 개 · 이름 2.3배 (눈 안 좋은 분도 보이게, 대표님 11-28)

// 지금 배율 — 가로 배율만 읽는다.
// (예전엔 getMaxScaleOnAxis 를 썼는데 깊이 축까지 봐서, 손으로 키울 때와 자리를 맞춰 줄 때 값이 달랐음
//  → 같은 크기로 봐도 글자·동그라미 크기가 두 가지로 나옴. 대표님 11-28 「2개가 따로 돌아가는 듯」)
double _sx(Matrix4 m) => m.storage[0].abs();
const _maxS = _maxPx / _World.perKm;
const _fitS = 110.0 / _World.perKm; // 저절로 맞출 때(경로 보기)는 여기까지만

const _regions = <String, List<double>>{
  'capital': [126.30, 36.75, 127.75, 38.05],
  'busan': [128.75, 35.00, 129.35, 35.45],
  'daegu': [128.35, 35.75, 128.85, 36.05],
  'gwangju': [126.70, 35.05, 127.00, 35.25],
  'daejeon': [127.25, 36.25, 127.50, 36.50],
};

// 권역 이름 (대표님 11-28: 서울 사람이 부산 갈 때도 미리 볼 수 있게 권역을 고름)
const kRegionNames = <String, String>{'capital': '수도권', 'busan': '부산', 'daegu': '대구', 'gwangju': '광주', 'daejeon': '대전'};

/// 어느 권역에도 안 들면 가장 가까운 권역
String nearestRegion(LatLng p) {
  var best = _regions.keys.first;
  var bd = double.infinity;
  for (final e in _regions.entries) {
    final b = e.value;
    final d = meters(p, LatLng((b[1] + b[3]) / 2, (b[0] + b[2]) / 2));
    if (d < bd) {
      bd = d;
      best = e.key;
    }
  }
  return best;
}

String? regionOf(LatLng p) {
  for (final e in _regions.entries) {
    final b = e.value;
    if (p.longitude >= b[0] && p.longitude <= b[2] && p.latitude >= b[1] && p.latitude <= b[3]) return e.key;
  }
  return null;
}

final Map<String, List<SubLine>> _cache = {};

Color _hex(String s) {
  final v = int.tryParse(s.replaceAll('#', ''), radix: 16);
  return v == null ? const Color(0xFF8A93A3) : Color(0xFF000000 | v);
}

Future<List<SubLine>> linesOf(String region) async {
  final have = _cache[region];
  if (have != null) return have;
  final j = await getJson('${dataBase}subway/lines_$region.json');
  final out = <SubLine>[];
  for (final x in (j is Map ? (j['lines'] as List? ?? const []) : const [])) {
    if (x is! Map) continue;
    LatLng pt(dynamic p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble());
    out.add(SubLine(
      '${x['l']}',
      _hex('${x['c']}'),
      [for (final p in (x['p'] as List? ?? const [])) if (p is List) [for (final q in p) if (q is List && q.length >= 2) pt(q)]],
      [for (final s in (x['s'] as List? ?? const [])) if (s is List && s.length >= 3) ('${s[0]}', LatLng((s[1] as num).toDouble(), (s[2] as num).toDouble()))],
    ));
  }
  final fixed = await _withKric(region, out);
  if (fixed.isNotEmpty) _cache[region] = fixed;
  return fixed;
}

// ---------------- 철도산업정보센터(KRIC) 역 순서로 노선 선을 다시 긋기 (대표님 12-01) ----------------
// 예전 선은 역 위치만으로 「가장 짧게 잇는 선」을 어림해 갈래·순서가 틀릴 때가 있었다.
// 서버가 하루 한 번 받아 둔 공식 역 순서(kric_routes.json)가 있으면 그 순서대로 역을 이어 선을 만든다.
// → 노선도 선·노선 띠·출발→도착 경로가 모두 이 순서를 따른다. 열쇠는 서버에만 있고 앱은 저장본만 읽는다.
const _kricRegion = {'capital': '01', 'busan': '02', 'daegu': '03', 'gwangju': '04', 'daejeon': '05'};
Map? _kricAll;

String _nm(String s) {
  var n = s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(' ', '').trim();
  if (n.length > 2 && n.endsWith('역')) n = n.substring(0, n.length - 1);
  return n;
}

// ---------------- 빠른 환승 칸·문 (철도산업정보센터 「역사별 환승정보」, 대표님 12-14) ----------------
// 서버가 주 1회 받아 둔 xfer.json: 역마다 「○호선 7번 칸 3번 문 → △호선(□□ 방면)」.
// 경로 안내의 「○○역에서 갈아타기」 아래에 「빠른 환승 · 7번 칸 3번 문」으로 보여 준다.
Map<String, List<Map>>? _xferAll;

Future<void> _loadXfer() async {
  if (_xferAll != null) return;
  final out = <String, List<Map>>{};
  try {
    final d = await getJson('${dataBase}subway/xfer.json');
    final st = (d is Map ? d['st'] : null) as Map?;
    st?.forEach((k, v) {
      for (final e in (v as List? ?? const [])) {
        for (final r in ((e is Map ? e['rows'] : null) as List? ?? const [])) {
          if (r is Map) (out[_nm('$k')] ??= []).add(r);
        }
      }
    });
  } catch (_) {}
  _xferAll = out;
}

String _lnKey(String s) {
  var n = s.replaceAll(' ', '').replaceAll(RegExp(r'[\(\[].*'), '').trim();
  if (n.length > 2 && n.endsWith('선')) n = n.substring(0, n.length - 1);
  return n;
}

/// [station] 에 [fromLine] 으로 와서 [toLine] 으로 갈아탈 때 가까운 칸·문 (없으면 null)
/// [ahead] 다음 구간 처음 몇 역 — 「(○○ 방면)」과 맞춰 방향을 고름
String? quickXfer(String station, String fromLine, String toLine, List<String> ahead) {
  final rows = _xferAll?[_nm(station)];
  if (rows == null || rows.isEmpty) return null;
  final f = _lnKey(fromLine), t = _lnKey(toLine);
  String head(Map r) => '${r['stLocCont'] ?? ''}'.split(RegExp(r'\s*\d+번\s*칸')).first;
  bool same(String a, String b) => a == b;
  bool loose(String a, String b) => a.endsWith(b) || b.endsWith(a);
  for (final eq in [same, loose]) {
    final hit = rows.where((r) => eq(_lnKey(head(r)), f) && eq(_lnKey('${r['clsLocCont'] ?? ''}'), t)).toList();
    if (hit.isEmpty) continue;
    final dir = hit.where((r) {
      final c = '${r['clsLocCont'] ?? ''}'.replaceAll(' ', '');
      return ahead.any((a) => a.isNotEmpty && c.contains(_nm(a)));
    }).toList();
    final use = dir.isNotEmpty ? dir : hit;
    final doors = <String>[];
    for (final r in use) {
      final m = RegExp(r'(\d+)번\s*칸\s*(\d+)번\s*문').firstMatch('${r['stLocCont']}');
      if (m != null && !doors.contains('${m[1]}번 칸 ${m[2]}번 문')) doors.add('${m[1]}번 칸 ${m[2]}번 문');
    }
    if (doors.isNotEmpty) return doors.take(2).join(' · ');
  }
  return null;
}

Future<List<SubLine>> _withKric(String region, List<SubLine> lines) async {
  _loadXfer(); // 빠른 환승 칸·문 (기다리지 않음 — 받아지면 다음 경로부터 보임)
  final code = _kricRegion[region];
  if (code == null || lines.isEmpty) return lines;
  try {
    _kricAll ??= (await getJson('${dataBase}subway/kric_routes.json')) as Map?;
  } catch (_) {
    _kricAll = const {};
  }
  final regs = (_kricAll?['regions'] as Map?)?[code];
  if (regs is! List) return lines;
  // KRIC 노선(갈래마다) 역 이름 순서
  final routes = <List<String>>[];
  final routeLine = <int, String>{};
  for (final ln in regs) {
    if (ln is! Map) continue;
    for (final r in (ln['routes'] as List? ?? const [])) {
      if (r is! Map) continue;
      final st = [for (final n in (r['st'] as List? ?? const [])) _nm('$n')];
      if (st.length >= 2) {
        routeLine[routes.length] = '${ln['ln']}';
        routes.add(st);
      }
    }
  }
  final out = <SubLine>[];
  for (final l in lines) {
    final pos = <String, LatLng>{for (final s in l.stations) _nm(s.$1): s.$2};
    // 이 호선 역과 가장 많이 겹치는 KRIC 선(같은 선의 갈래는 모두)
    var bestLn = '', bestHit = 0;
    for (var i = 0; i < routes.length; i++) {
      final hit = routes[i].where(pos.containsKey).length;
      if (hit > bestHit) {
        bestHit = hit;
        bestLn = routeLine[i]!;
      }
    }
    // 같은 선 코드가 운영사마다 나뉘어 있으면(4호선·서해선·7호선 등) 모두 합쳐 몇 역이 맞는지 본다
    final cover = <String>{
      for (var i = 0; i < routes.length; i++)
        if (routeLine[i] == bestLn) ...routes[i].where(pos.containsKey),
    };
    if (bestHit < 3 || cover.length < pos.length * 0.6) {
      out.add(l); // 맞는 KRIC 선이 없으면 예전 선 그대로
      continue;
    }
    final paths = <List<LatLng>>[];
    for (var i = 0; i < routes.length; i++) {
      // 고른 선 + 이 호선 역이 대부분인 다른 선 (예: 1호선은 KRIC 에서 경부·경인·경원선 등으로 나뉨)
      final hit = routes[i].where(pos.containsKey).length;
      if (routeLine[i] != bestLn && !(hit >= 3 && hit >= routes[i].length * 0.7)) continue;
      final pts = [for (final n in routes[i]) if (pos[n] != null) pos[n]!];
      if (pts.length < 2) continue;
      // 2호선처럼 도는 노선: 끝역과 첫역이 가까우면 이어 고리로
      if (pts.length > 20 && const Distance().as(LengthUnit.Meter, pts.first, pts.last) < 2500) pts.add(pts.first);
      // 12-01 (본부, 대표님 화면): 중간 역이 우리 목록에 없으면 먼 역끼리 곧게 이어져 화면 가득 사선이 그어짐
      //   → 이웃 역 사이가 12km 넘게 벌어지면 선을 끊어서 그린다
      var seg = <LatLng>[pts.first];
      for (var k = 1; k < pts.length; k++) {
        if (const Distance().as(LengthUnit.Meter, pts[k - 1], pts[k]) > 12000) {
          if (seg.length >= 2) paths.add(seg);
          seg = <LatLng>[];
        }
        seg.add(pts[k]);
      }
      if (seg.length >= 2) paths.add(seg);
    }
    out.add(paths.isEmpty ? l : SubLine(l.name, l.color, paths, l.stations));
  }
  return out;
}

String _k(LatLng p) => '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}';

/// 노선 띠: 이 노선에서 [from] 역을 지나는 가장 긴 줄 (갈라지는 노선은 우리 역이 있는 가지)
List<(String, LatLng)> lineStrip(SubLine l, String from) {
  final name = {for (final s in l.stations) _k(s.$2): s.$1};
  final pos = {for (final s in l.stations) _k(s.$2): s.$2};
  final adj = <String, Set<String>>{};
  for (final p in l.paths) {
    for (var i = 0; i + 1 < p.length; i++) {
      final a = _k(p[i]), b = _k(p[i + 1]);
      (adj[a] ??= {}).add(b);
      (adj[b] ??= {}).add(a);
      pos[a] ??= p[i];
      pos[b] ??= p[i + 1];
    }
  }
  final start = l.stations.where((s) => s.$1 == from).map((s) => _k(s.$2)).firstOrNull ?? (l.stations.isEmpty ? null : _k(l.stations.first.$2));
  if (start == null) return const [];
  List<String> longest(String n, Set<String> seen) {
    var best = <String>[];
    for (final m in adj[n] ?? const <String>{}) {
      if (seen.contains(m)) continue;
      seen.add(m);
      final r = longest(m, seen);
      seen.remove(m);
      if (r.length + 1 > best.length) best = [m, ...r];
    }
    return best;
  }

  // 우리 역에서 서로 다른 두 방향으로 가장 긴 줄 두 개를 이어 붙임
  final branches = <List<String>>[];
  for (final m in adj[start] ?? const <String>{}) {
    branches.add([m, ...longest(m, {start, m})]);
  }
  branches.sort((a, b) => b.length.compareTo(a.length));
  final left = branches.isNotEmpty ? branches[0] : <String>[];
  final right = branches.length > 1 ? branches.skip(1).firstWhere((b) => !b.any(left.contains), orElse: () => <String>[]) : <String>[];
  final keys = [...left.reversed, start, ...right];
  return [for (final k in keys) if (name[k] != null && pos[k] != null) (name[k]!, pos[k]!)];
}

// ---------------- 화면 ----------------

class LinesPage extends StatefulWidget {
  final Complex c;
  const LinesPage({super.key, required this.c});
  @override
  State<LinesPage> createState() => _LinesPageState();
}

class _LinesPageState extends State<LinesPage> {
  List<SubLine>? all;
  List<SubLine> near = const [];
  Map<String, List<SubLine>> byName = const {}; // 역 이름 → 지나는 호선 (환승)
  String? pick; // 고른 호선
  bool showAll = false; // 「전체」
  bool onMap = false; // 「지도 위에 보기」
  bool panelOpen = true; // 아래 패널 펼침 (접으면 지도가 넓게 보임 — 대표님 12-03)
  (String, SubLine)? tapped; // 누른 역
  // 「간단 경로」 (지하철 방 요청 11-26): 출발역·도착역 → 갈아타기 적은 길
  bool routeMode = false;
  double? _mapH; // 지도 높이 (경계를 끌어서 바꿈, null 이면 절반)
  String? rFrom, rTo;
  SubRoute? route;

  void _setRoute({String? from, String? to}) {
    setState(() {
      rFrom = from;
      rTo = to;
      route = (from != null && to != null) ? findRoute(all ?? const [], from, to) : null;
    });
    final r = route;
    if (r == null || onMap) return;
    // 경로가 다 보이게
    final w = world, b = box;
    if (w == null || b == null) return;
    final ps = [for (final l in r.legs) for (final st in l.stops) w.px(st.$2)];
    final xs = ps.map((p) => p.dx), ys = ps.map((p) => p.dy);
    final rc = Rect.fromLTRB(xs.reduce(math.min), ys.reduce(math.min), xs.reduce(math.max), ys.reduce(math.max));
    final sc = math.min((b.width - 80) / math.max(rc.width, 1), (b.height - 80) / math.max(rc.height, 1)).clamp(0.04, _fitS);
    _setView(rc.center, sc, fy: 0.5);
  }
  List<Station> local = const []; // 동네 역 시간표 (다음 열차)
  final ctl = DnMapCtl();
  final tc = TransformationController();
  Size? box;
  _World? world;
  // 「지도 위에 보기」: 노선만 ↔ 지도를 오갈 때 보던 자리를 그대로 (대표님 11-28: 호선을 고른 채 다시 지도를 보면 우리 단지로 가 버려 지도만 나옴)
  LatLng? camC; // 지금 보는 가운데
  double? camZ; // 지금 지도 배율
  LatLng? startC; // 지도를 켤 때 자리 (켠 뒤에는 안 바꿈)
  double startZ = 13;
  Size mapBox = const Size(400, 600);

  // 노선도 1km 가 몇 점인지 ↔ 지도 배율
  static double _zoomOf(double pxKm, double lat) => math.log(pxKm * 40075 * math.cos(lat * math.pi / 180) / 256) / math.ln2;
  static double _pxKmOf(double z, double lat) => 256 * math.pow(2, z) / (40075 * math.cos(lat * math.pi / 180));

  void _toggleMap() {
    final w = world, b = box;
    setState(() {
      if (!onMap) panelOpen = false; // 지도로 가면 아래 패널은 접어서 지도를 가리지 않게
      if (!onMap) {
        // 노선도에서 보던 자리 → 지도
        if (w != null && b != null) {
          final s = _sx(tc.value);
          final c = w.ll(MatrixUtils.transformPoint(Matrix4.inverted(tc.value), Offset(b.width / 2, b.height / 2)));
          startC = c;
          startZ = _zoomOf(s * _World.perKm, c.latitude).clamp(8.0, 16.0);
        } else {
          startC = widget.c.pos;
          startZ = 13;
        }
        camC = startC;
        camZ = startZ;
        onMap = true;
      } else {
        onMap = false;
        box = null; // 돌아오면 지도에서 보던 자리로 (_plainView 가 맞춤)
      }
    });
  }

  // 지도: 이 점들이 다 보이는 자리·배율로 (배율을 우리가 알아야 역 이름을 겹치지 않게 고를 수 있음)
  void _mapGo(LatLng c, double z) {
    ctl.move(c, z);
    setState(() {
      camC = c;
      camZ = z;
    });
  }

  void _mapFit(List<LatLng> pts) {
    final f = _fitOf(pts);
    if (f != null) _mapGo(f.$1, f.$2);
  }

  (LatLng, double)? _fitOf(List<LatLng> pts) {
    if (pts.isEmpty) return null;
    var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
    for (final p in pts) {
      s = math.min(s, p.latitude);
      n = math.max(n, p.latitude);
      w = math.min(w, p.longitude);
      e = math.max(e, p.longitude);
    }
    final zx = math.log((mapBox.width - 80) * 360 / (256 * math.max(e - w, 0.002))) / math.ln2;
    final zy = math.log((mapBox.height - 120) / math.max(_my(s, 0) - _my(n, 0), 0.00001)) / math.ln2;
    return (LatLng((s + n) / 2, (w + e) / 2), math.min(zx, zy).clamp(7.0, 15.0));
  }

  @override
  void initState() {
    super.initState();
    stationsOf(widget.c.areaId).then((l) {
      if (mounted) setState(() => local = l);
    });
    homeRegion = regionOf(widget.c.pos);
    _loadRegion(homeRegion ?? nearestRegion(widget.c.pos), first: true);
  }

  // 권역 바꾸기: 우리 권역이면 우리 역 둘레, 다른 권역이면 그 권역 전체가 한 화면에
  String region = 'capital';
  String? homeRegion; // 우리 단지(또는 지금 위치)가 든 권역
  // 가까운 역 (이름, 거리 m) — 출발역 기본값·역 검색 맨 위 (대표님 11-28: 송도인데 가락부터 나오면 안 됨)
  List<(String, double)> nearSt = const [];
  String? get _defFrom => _away || nearSt.isEmpty ? null : nearSt.first.$1;
  bool get _away => region != homeRegion;

  void _loadRegion(String r, {bool first = false}) {
    setState(() {
      region = r;
      all = null;
      near = const [];
      pick = null;
      showAll = r != homeRegion;
      tapped = null;
      routeMode = false;
      rFrom = null;
      rTo = null;
      route = null;
      camC = null;
      camZ = null;
    });
    linesOf(r).then((l) async {
      final w0 = await _worldOf(r, _regions[r]!, l);
      if (!mounted || region != r) return;
      double dist(SubLine x) => x.stations.map((s) => meters(widget.c.pos, s.$2)).fold(double.infinity, (a, b) => a < b ? a : b);
      final n = r != homeRegion ? <SubLine>[] : (l.where((x) => dist(x) <= 5000).toList()..sort((a, b) => dist(a).compareTo(dist(b))));
      final bn = <String, List<SubLine>>{};
      for (final x in l) {
        for (final s in x.stations) {
          final v = bn[s.$1] ??= [];
          if (!v.contains(x)) v.add(x);
        }
      }
      final nd = <String, double>{};
      if (r == homeRegion) {
        for (final x in l) {
          for (final s in x.stations) {
            final d = meters(widget.c.pos, s.$2);
            if (d < (nd[s.$1] ?? double.infinity)) nd[s.$1] = d;
          }
        }
      }
      final ns = [for (final e in nd.entries) (e.key, e.value)]..sort((x, y) => x.$2.compareTo(y.$2));
      setState(() {
        all = l;
        near = n;
        byName = bn;
        world = w0;
        nearSt = ns.take(6).toList();
        rFrom = _defFrom; // 출발역은 가장 가까운 역부터
        if (n.isEmpty) showAll = true;
        if (onMap) {
          // 지도는 새로 켜지므로 처음 자리를 미리 정해 둠
          final f = (n.isEmpty ? _fitOf([for (final x in l) for (final s in x.stations) s.$2]) : null) ?? (widget.c.pos, 13.0);
          startC = f.$1;
          startZ = f.$2;
          camC = f.$1;
          camZ = f.$2;
        }
      });
      if (first || onMap) return; // 처음엔 _plainView 가 자리를 잡음
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !onMap) _initialView();
      });
    });
  }

  // 노선도 첫 자리: 우리 권역이면 우리 단지 둘레, 다른 권역이면 권역 전체
  void _initialView() => _away || near.isEmpty ? _fitAll() : _resetView();

  void _fitAll() {
    final w = world, b = box, a = all;
    if (w == null || b == null || a == null || a.isEmpty) return;
    final ps = [for (final l in a) for (final st in l.stations) w.px(st.$2)];
    if (ps.isEmpty) return;
    final xs = ps.map((p) => p.dx), ys = ps.map((p) => p.dy);
    final rc = Rect.fromLTRB(xs.reduce(math.min), ys.reduce(math.min), xs.reduce(math.max), ys.reduce(math.max));
    final sc = math.min((b.width - 60) / math.max(rc.width, 1), (b.height - 60) / math.max(rc.height, 1)).clamp(0.04, _fitS);
    _setView(rc.center, sc, fy: 0.5);
  }

  Future<void> _pickRegion() async {
    final r = await showGripSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const MixTitle('어느 지역', '노선도', size: 16),
            const SizedBox(height: 10),
            for (final e in kRegionNames.entries)
              InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () => Navigator.pop(ctx, e.key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
                  child: Row(children: [
                    Expanded(child: Text(e.value, style: TextStyle(fontSize: 15, fontWeight: e.key == region ? FontWeight.w800 : FontWeight.w500, color: e.key == region ? kBlue : kInk, letterSpacing: -0.3))),
                    if (e.key == homeRegion) Text(widget.c.isHere ? '지금 있는 곳' : '우리 단지', style: T.tiny),
                    if (e.key == region) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check_rounded, size: 18, color: kBlue)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
    if (r != null && r != region) _loadRegion(r);
  }

  @override
  void dispose() {
    tc.dispose();
    super.dispose();
  }

  String nearestOn(SubLine l) {
    var best = l.stations.first;
    for (final s in l.stations) {
      if (meters(widget.c.pos, s.$2) < meters(widget.c.pos, best.$2)) best = s;
    }
    return best.$1;
  }

  void _setView(Offset center, double s, {double fy = 0.42}) {
    final b = box;
    if (b == null) return;
    tc.value = Matrix4.translationValues(b.width / 2 - center.dx * s, b.height * fy - center.dy * s, 0)..multiply(Matrix4.diagonal3Values(s, s, s));
  }

  // + − 단추: 화면 가운데를 기준으로 키우고 줄임
  void _zoomBy(double f) {
    final b = box;
    if (b == null) return;
    final m = tc.value;
    final s = _sx(m);
    final c = Offset((b.width / 2 - m.storage[12]) / s, (b.height / 2 - m.storage[13]) / s);
    _setView(c, (s * f).clamp(0.04, _maxS), fy: 0.5);
  }

  // 우리 단지로 자리만 옮김 — 보던 배율은 그대로
  void _homeKeep() {
    final w = world;
    if (w == null || box == null) return _initialView();
    _setView(w.px(widget.c.pos), _sx(tc.value));
  }

  // 흰 바탕 노선도: 처음 보는 자리·크기 (km = 화면 가로에 들어올 거리)
  void _resetView({LatLng? to, double km = 12}) {
    final w = world, b = box;
    if (w == null || b == null) return;
    _setView(w.px(to ?? widget.c.pos), (b.width / (km * _World.perKm)).clamp(0.04, _maxS));
  }

  void _choose(String? name, {bool all = false}) {
    setState(() {
      pick = name;
      showAll = all;
      tapped = null;
    });
    final l = name == null ? null : (this.all ?? const <SubLine>[]).where((x) => x.name == name).firstOrNull;
    if (onMap) {
      if (l != null) {
        _mapFit([for (final s in l.stations) s.$2]);
      } else if (_away || near.isEmpty) {
        _mapFit([for (final x in this.all ?? const <SubLine>[]) for (final s in x.stations) s.$2]);
      } else {
        _mapGo(widget.c.pos, all ? 11 : 13);
      }
    } else {
      // 노선 전체를 한 화면에 넣으면 깨알처럼 작아짐 → 우리 역 둘레를 읽을 만한 크기로, 나머지는 손가락으로 (대표님 11-28)
      if (l != null) {
        _resetView(to: l.stations.firstWhere((s) => s.$1 == nearestOn(l)).$2, km: 14);
      } else if (_away || near.isEmpty) {
        _fitAll();
      } else {
        _resetView(km: all ? 22 : 12);
      }
    }
  }

  void _tapStation(String name, SubLine l, {bool move = false}) {
    if (routeMode) {
      if (rFrom == null || (rFrom != null && rTo != null)) {
        _setRoute(from: name);
      } else if (name != rFrom) {
        _setRoute(from: rFrom, to: name);
      }
      return;
    }
    setState(() => tapped = (name, l));
    if (!move) return;
    final p = l.stations.firstWhere((s) => s.$1 == name).$2;
    if (onMap) {
      _mapGo(p, 15);
    } else {
      final w = world;
      if (w != null) _setView(w.px(p), math.max(_sx(tc.value), 0.9), fy: 0.5);
    }
  }

  // 진하게 보일 노선: 고른 노선 · 기본은 우리 동네 노선 · 「전체」면 모두
  bool _strong(SubLine l) => pick != null ? l.name == pick : (showAll || near.contains(l));

  @override
  Widget build(BuildContext context) {
    final a = all;
    return DetailPage(
      title: '지하철 노선도',
      icon: 'subway',
      overlay: true, // 12-12 대표님: 머리띠 투명 — 노선도가 맨 위까지 크게, 알약·「지도 위에 보기」는 노선도 위에
      actions: [
        if (a != null && a.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: _Pill(
                label: onMap ? '노선만 보기' : '지도 위에 보기',
                onTap: _toggleMap,
              ),
            ),
          ),
      ],
      body: a == null
          ? const Center(child: CircularProgressIndicator(color: kBlue))
          : LayoutBuilder(builder: (ctx, cons) {
              // 대표님 12-03: 경로 검색하면 지도가 좁아지니 위아래 경계를 끌어서 지도 높이를 바꿀 수 있게
              final total = cons.maxHeight;
              final mapArea = a.isEmpty
                  ? const Center(child: Padding(padding: EdgeInsets.all(30), child: Text('지하철 공공데이터 서버가 지금 응답하지 않아요. 니즈콕 오류가 아니에요. 잠시 뒤 다시 열어 주세요.', style: T.tiny)))
                  : (onMap ? _mapView(a) : _plainView(a));
              if (!(panelOpen || tapped != null) || total < 320) {
                return Column(children: [Expanded(child: mapArea), _bottom(a)]);
              }
              final h = (_mapH ?? total * 0.5).clamp(140.0, math.max(140.0, total - 200.0)).toDouble();
              return Column(children: [
                SizedBox(height: h, child: mapArea),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => setState(() => _mapH = h + d.delta.dy),
                  // 12-12 대표님: 지도 크기를 바꿔도 보던 배율 그대로 (예전엔 다시 크게 키워짐)
                  child: _grip(true),
                ),
                // 12-10 대표님: 아래 정보를 올리면 지도 밑으로 숨지 말고 지도 위로 올라오게 — 올리는 만큼 지도가 줄어듦
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n is ScrollUpdateNotification && n.dragDetails != null && (n.scrollDelta ?? 0) > 0 && h > 140) {
                        setState(() => _mapH = (h - (n.scrollDelta ?? 0)).clamp(140.0, h));
                      } else if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
                        setState(() => _mapH = (h - n.overscroll).clamp(140.0, math.max(140.0, total - 200.0)));
                      }
                      return false;
                    },
                    child: SingleChildScrollView(physics: const ClampingScrollPhysics(), child: _bottomFull(a)),
                  ),
                ),
              ]);
            }),
    );
  }

  // ---- 흰 바탕 노선도 ----
  Widget _plainView(List<SubLine> a) {
    final w = world!;
    return LayoutBuilder(builder: (context, c) {
      final first = box == null;
      box = c.biggest;
      if (first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final cc = camC, cz = camZ;
          if (cc != null && cz != null) {
            // 지도에서 보던 자리 그대로
            _setView(w.px(cc), (_pxKmOf(cz, cc.latitude) / _World.perKm).clamp(0.04, _maxS), fy: 0.5);
            camC = null;
            camZ = null;
          } else {
            _initialView();
          }
        });
      }
      return ClipRect(
        child: Stack(children: [
          if (w.schem) const Positioned.fill(child: ColoredBox(color: _darkBg)), // 12-12 도식 노선도는 어두운 바탕
          // 손가락 움직임만 받는 판 — 그림은 그 위에 화면 기준으로 따로 그림
          // (대표님 11-26: 확대·축소하면 글자가 깨알처럼 작아짐 → 글자는 늘 화면에서 같은 크기)
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: tc,
              constrained: false,
              minScale: 0.04,
              maxScale: _maxS,
              boundaryMargin: const EdgeInsets.all(double.infinity), // 작게 볼 때도 확대·이동이 막히지 않게 (대표님 11-28)
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _hit(d.localPosition, a, w),
                child: SizedBox(width: w.size.width, height: w.size.height),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _Painter(
                    world: w,
                    lines: a,
                    strongSet: routeMode && route != null ? const <String>{} : {for (final l in a) if (_strong(l)) l.name},
                    pick: pick,
                    route: routeMode ? route : null,
                    routeEnds: routeMode ? [if (rFrom != null) rFrom!, if (rTo != null) rTo!] : const [],
                    byName: byName,
                    home: w.px(widget.c.pos),
                    homeName: widget.c.name,
                    homeLL: widget.c.pos,
                    homeWord: _away ? '' : (widget.c.isHere ? '여기서' : '단지에서'), // 다른 권역은 거리 숨김
                    local: local,
                    tapped: tapped?.$1,
                    tc: tc,
                    view: () => box ?? Size.zero,
                  ),
                ),
              ),
            ),
          ),
          // 12-12 대표님: 왼쪽 아래 + − 단추로도 확대·축소
          Positioned(left: 12, bottom: 12, child: _ZoomBtns(onIn: () => _zoomBy(1.6), onOut: () => _zoomBy(1 / 1.6))),
          // 우리 단지로 돌아가기
          Positioned(
            right: 12,
            bottom: 12,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(side: BorderSide(color: Color(0xFFDDE2EA))),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _away && homeRegion != null ? _loadRegion(homeRegion!) : _homeKeep(), // 12-12 대표님: 집을 눌러도 배율은 그대로, 자리만 우리 단지로
                child: const Padding(padding: EdgeInsets.all(9), child: Icon(Icons.home_outlined, size: 20, color: kBlue)),
              ),
            ),
          ),
        ]),
      );
    });
  }

  void _hit(Offset p, List<SubLine> a, _World w) {
    // 역 이름 글자를 눌렀으면 그 역
    for (final (n, rect) in _Painter.hitLabels) {
      if (!rect.contains(p)) continue;
      final l = (byName[n] ?? const <SubLine>[]).where(_strong).firstOrNull ?? (byName[n] ?? const <SubLine>[]).firstOrNull;
      if (l != null) return _tapStation(n, l);
    }
    final r = 28 / _sx(tc.value);
    (String, SubLine)? best;
    var bd = r;
    var bestStrong = false;
    for (final l in a) {
      final st = _strong(l);
      if (!st && pick != null) continue;
      for (final s in l.stations) {
        final d = (w.px(s.$2) - p).distance;
        if (d > r) continue;
        // 진한 노선의 역을 먼저
        if (best == null || (st && !bestStrong) || (st == bestStrong && d < bd)) {
          bd = d;
          best = (s.$1, l);
          bestStrong = st;
        }
      }
    }
    if (best == null) {
      setState(() => tapped = null);
    } else {
      _tapStation(best.$1, best.$2);
    }
  }

  // ---- 지도 위에 보기 ----
  Widget _mapView(List<SubLine> a) => LayoutBuilder(builder: (context, cons) {
        mapBox = cons.biggest;
        final z = camZ ?? startZ;
        final w = pick != null ? 7.0 : (showAll ? 4.0 : 6.0);
        final base = [for (final l in a) if (_strong(l)) l];
        final lines = <DnLine>[
          for (final l in base.reversed)
            for (final p in l.paths)
              if (p.length >= 2) ...[
                DnLine(p, color: Colors.white, width: w + 4),
                DnLine(p, color: l.color, width: w),
              ],
        ];
        // 「간단 경로」: 지나는 구간을 굵게 위에 덧그림
        final rr = routeMode ? route : null;
        if (rr != null) {
          for (final leg in rr.legs) {
            final pts = [for (final st in leg.stops) st.$2];
            lines.add(DnLine(pts, color: Colors.white, width: 13));
            lines.add(DnLine(pts, color: leg.line.color, width: 9));
          }
        }
        // 역: 점 + 이름 (대표님 11-28: 지도 위에도 역 이름) — 환승역부터, 겹치는 이름은 숨기고 키우면 더 나옴
        final sts = <(String, SubLine, LatLng, bool)>[];
        final seen = <String>{};
        for (final l in base) {
          for (final s in l.stations) {
            if (!_away && pick == null && meters(widget.c.pos, s.$2) > 8000) continue;
            if (!seen.add(s.$1)) continue;
            sts.add((s.$1, l, s.$2, (byName[s.$1]?.length ?? 0) > 1));
          }
        }
        sts.sort((x, y) => (x.$4 ? 0 : 1).compareTo(y.$4 ? 0 : 1));
        final placed = <Rect>[];
        final marks = <DnMark>[];
        for (final (name, l, pos, multi) in sts) {
          final sel = tapped?.$1 == name;
          var lab = false;
          var tw = 10.0;
          if (!sel && (multi || z >= 10.5)) {
            tw = _nameW(name);
            final r = Rect.fromLTWH(_mx(pos.longitude, z) - tw / 2, _my(pos.latitude, z) - 30, tw, 30);
            if (!placed.any((p) => p.overlaps(r))) {
              placed.add(r.inflate(3));
              lab = true;
            }
          }
          marks.add(DnMark(
            id: 'st|$name',
            pos: pos,
            key: '$name|${l.name}|$sel|$lab',
            size: sel ? const Size(190, 58) : (lab ? Size(tw, 30) : const Size(10, 10)),
            z: sel ? 9 : (lab ? 2 : 1),
            onTap: () => _tapStation(name, l),
            child: sel ? _StationTag(name: name, color: l.color) : (lab ? _NamedDot(name: name, color: l.color, strong: multi) : _Dot(color: l.color)),
          ));
        }
        return Stack(children: [
          Positioned.fill(child: DnMap(
          center: startC ?? widget.c.pos,
          zoom: startZ,
          lines: lines,
          marks: marks,
          ctl: ctl,
          onMapTap: () => setState(() => tapped = null),
          onIdle: (c, zoom, b, g) {
            camC = c;
            // 배율이 눈에 띄게 바뀌면 보일 이름을 다시 고름
            if ((zoom - (camZ ?? startZ)).abs() > 0.2) {
              setState(() => camZ = zoom);
            } else {
              camZ ??= zoom;
            }
          },
        )),
          // 12-12 대표님: 지도 위에서도 왼쪽 아래 + −
          Positioned(
            left: 12,
            bottom: 12,
            child: _ZoomBtns(
              onIn: () => ctl.move(camC ?? startC ?? widget.c.pos, ((camZ ?? startZ) + 1).clamp(5.0, 19.0)),
              onOut: () => ctl.move(camC ?? startC ?? widget.c.pos, ((camZ ?? startZ) - 1).clamp(5.0, 19.0)),
            ),
          ),
        ]);
      });

  // ---- 아래: 호선 고르기 · 역 정보 (노선 띠는 뺌, 대표님 11-27·28) ----
  // 아래 패널: 위 손잡이를 누르면 접히고 펼쳐짐. 역을 누르면 그 역 정보를 보여 주려고 자동으로 펼침.
  Widget _bottom(List<SubLine> a) {
    final open = panelOpen || tapped != null;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _grip(open),
      if (open) _bottomFull(a) else _collapsedBar(),
    ]);
  }

  Widget _grip(bool open) => InkWell(
        onTap: () => setState(() {
          panelOpen = !open;
          if (!panelOpen) tapped = null;
        }),
        child: Container(
          height: 26,
          alignment: Alignment.center,
          color: Colors.white,
          child: Icon(open ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded, size: 24, color: kMute),
        ),
      );

  // 접힌 패널: 한 줄만 남김 (경로가 있으면 출발 → 도착)
  Widget _collapsedBar() => InkWell(
        onTap: () => setState(() => panelOpen = true),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(kPad, 4, kPad, 12 + MediaQuery.paddingOf(context).bottom),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE6EAF0)))),
          child: Text(
            routeMode && rFrom != null && rTo != null ? '$rFrom → $rTo' : '경로·호선 펼치기',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.small,
          ),
        ),
      );

  Widget _bottomFull(List<SubLine> a) {
    final t = tapped;
    return Container(
      padding: EdgeInsets.fromLTRB(0, 10, 0, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE6EAF0)))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 경로 찾기: 출발·도착 칸을 늘 보이는 한 줄로 (대표님 11-28: 단추 사이에 섞여 있어 잘 안 보였음)
        _RoutePanel(
          c: widget.c,
          from: rFrom,
          to: rTo,
          route: routeMode ? route : null,
          names: {for (final l in a) for (final st in l.stations) st.$1}.toList()..sort(),
          nearby: _away ? const [] : nearSt,
          showClear: routeMode || rTo != null || rFrom != _defFrom,
          onPick: (isFrom, n) {
            setState(() {
              routeMode = true;
              tapped = null;
            });
            isFrom ? _setRoute(from: n, to: rTo == n ? null : rTo) : _setRoute(from: rFrom == n ? null : rFrom, to: n);
          },
          onSwap: () => _setRoute(from: rTo, to: rFrom),
          onClear: () {
            _setRoute(from: _defFrom);
            setState(() => routeMode = false);
          },
        ),
        // 경로 결과가 떠 있는 동안은 호선 단추 줄을 숨김 (대표님 11-28: 결과와 단추가 다 붙어 정신없음) — ✕ 로 지우면 다시 나옴
        if (!(routeMode && route != null)) ...[
        const SizedBox(height: 10),
        // 12-12 대표님: 옆으로 한없이 넘기지 않게 — 줄바꿈해서 아래로 쭉
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPad),
          // 12-15 대표님: 「부산 ▾」만으론 다른 지역 노선도를 고르는 곳인지 한참 뒤에 앎 → 지역 단추는 따로 한 줄, 「다른 지역 노선도 보기」 문구
          child: Wrap(runSpacing: 6, children: [
            SizedBox(width: double.infinity, child: Align(alignment: Alignment.centerLeft, child: SizedBox(height: 34, child: _RegionChip(label: kRegionNames[region] ?? region, onTap: _pickRegion)))),
            for (final w in [
              if (near.isNotEmpty) _Chip(label: '우리 동네', color: kInk, on: !routeMode && pick == null && !showAll, onTap: () => _choose(null)),
              _Chip(label: '전체', color: kInk, on: pick == null && showAll, onTap: () => _choose(null, all: true)),
              for (final l in [...near, ...a.where((x) => !near.contains(x))])
                _Chip(label: l.name, color: l.color, on: pick == l.name, onTap: () => _choose(pick == l.name ? null : l.name)),
            ])
              SizedBox(height: 32, child: w),
          ]),
        ),
        ],
        if (!routeMode && t != null) ...[
          const SizedBox(height: 8),
          _StationCard(
            name: t.$1,
            line: t.$2,
            transfer: [for (final x in byName[t.$1] ?? const <SubLine>[]) if (x != t.$2) x],
            local: local,
            c: widget.c,
            away: _away,
            onClose: () => setState(() => tapped = null),
            // 역을 누른 자리에서 바로 출발·도착으로 (대표님 11-28: 노선도에서 출발지·도착지를 고르면 경로)
            onFrom: () {
              final n = t.$1;
              setState(() {
                routeMode = true;
                tapped = null;
                panelOpen = true;
              });
              _setRoute(from: n, to: rTo == n ? null : rTo);
            },
            onTo: () {
              final n = t.$1;
              setState(() {
                routeMode = true;
                tapped = null;
                panelOpen = true;
              });
              _setRoute(from: rFrom == n ? null : rFrom, to: n);
            },
          ),
        ],
      ]),
    );
  }
}

// ---------------- 흰 바탕 그리기 ----------------

class _World {
  final List<double> bbox; // 서 남 동 북
  static const perKm = 60.0; // 1배일 때 1km = 60점
  // 12-12 대표님 「광고 없는 깔끔한 노선도」: 도식 노선도(가로·세로·45도) 자리 — 있으면 지도 좌표 대신 이 자리에 그림
  final Map<String, Offset>? sk; // 역 좌표 열쇠(_k) → 도식 자리
  final Map<String, List<Offset>> bends; // '열쇠|열쇠' → 꺾이는 점
  final List<(LatLng, Offset)> ref; // 도식 자리를 아는 역들 (역이 아닌 점은 가까운 역들로 어림)
  final Size? _size;
  final Map<String, Offset> _guess = {};
  _World(this.bbox, {this.sk, this.bends = const {}, this.ref = const [], Size? size}) : _size = size;
  bool get schem => sk != null;
  double get _cos => math.cos((bbox[1] + bbox[3]) / 2 * math.pi / 180);
  Size get size => _size ?? Size((bbox[2] - bbox[0]) * 111 * _cos * perKm, (bbox[3] - bbox[1]) * 111 * perKm);
  Offset _geo(LatLng p) => Offset((p.longitude - bbox[0]) * 111 * _cos * perKm, (bbox[3] - p.latitude) * 111 * perKm);
  Offset px(LatLng p) {
    final m = sk;
    if (m == null) return _geo(p);
    final k = _k(p);
    final hit = m[k];
    if (hit != null) return hit;
    return _guess[k] ??= _near(p);
  }

  // 역이 아닌 점(우리 단지 등): 가장 가까운 역 셋의 도식 자리를 거리로 섞음
  Offset _near(LatLng p) {
    if (ref.isEmpty) return Offset.zero;
    final ds = [for (final r in ref) (meters(p, r.$1), r.$2)]..sort((a, b) => a.$1.compareTo(b.$1));
    var wx = 0.0, wy = 0.0, ws = 0.0;
    for (final (d, o) in ds.take(3)) {
      final w = 1 / math.max(d * d, 1);
      wx += o.dx * w;
      wy += o.dy * w;
      ws += w;
    }
    return Offset(wx / ws, wy / ws);
  }

  List<Offset> corners(LatLng a, LatLng b) => sk == null ? const [] : (bends['${_k(a)}|${_k(b)}'] ?? const []);

  LatLng ll(Offset o) {
    if (sk == null || ref.isEmpty) return LatLng(bbox[3] - o.dy / (111 * perKm), bbox[0] + o.dx / (111 * _cos * perKm));
    var best = ref.first;
    for (final r in ref) {
      if ((r.$2 - o).distanceSquared < (best.$2 - o).distanceSquared) best = r;
    }
    return best.$1;
  }
}

// 도식 노선도 자료 (수도권·부산·대구·광주·대전) — web/data/subway/schem_<권역>.json (tools/subway_schem 으로 계산)
Future<_World> _worldOf(String region, List<double> bbox, List<SubLine> lines) async {
  // 12-12 대표님 「다 해야지」: 수도권·부산·대구·광주·대전 모두 도식 노선도 (자료가 없으면 지도식)
  try {
    final j = await getJson('${dataBase}subway/schem_$region.json');
    if (j is! Map) return _World(bbox);
    final unit = ((j['unit_km'] as num?) ?? 1.3).toDouble() * _World.perKm;
    const pad = 3.0;
    final st = <String, Offset>{};
    var mx = 0.0, my = 0.0;
    (j['st'] as Map).forEach((k, v) {
      final o = Offset(((v[0] as num).toDouble() + pad) * unit, ((v[1] as num).toDouble() + pad) * unit);
      st['$k'] = o;
      mx = math.max(mx, o.dx);
      my = math.max(my, o.dy);
    });
    final sk = <String, Offset>{};
    final keys = <String, Set<String>>{};
    final ref = <(LatLng, Offset)>[];
    for (final l in lines) {
      for (final s in l.stations) {
        // 이름은 같은데 다른 역(부산 1호선 좌천 ↔ 동해선 좌천)은 「이름@호선」으로 따로 들어 있음 (12-12)
        final tw = '${_nm(s.$1)}@${l.name}';
        final nm = st.containsKey(tw) ? tw : _nm(s.$1);
        final o = st[nm];
        if (o == null) continue;
        final k = _k(s.$2);
        if (sk.containsKey(k)) continue;
        sk[k] = o;
        (keys[nm] ??= {}).add(k);
        ref.add((s.$2, o));
      }
    }
    if (sk.length < 15) return _World(bbox); // 광주·대전은 한 노선 20여 역
    final bends = <String, List<Offset>>{};
    (j['bend'] as Map? ?? const {}).forEach((k, v) {
      final ab = '$k'.split('|');
      if (ab.length != 2) return;
      final pts = [for (final q in v as List) Offset(((q[0] as num).toDouble() + pad) * unit, ((q[1] as num).toDouble() + pad) * unit)];
      for (final ka in keys[ab[0]] ?? const <String>{}) {
        for (final kb in keys[ab[1]] ?? const <String>{}) {
          bends['$ka|$kb'] = pts;
        }
      }
    });
    return _World(bbox, sk: sk, bends: bends, ref: ref, size: Size(mx + pad * unit, my + pad * unit));
  } catch (_) {
    return _World(bbox);
  }
}

// 지도(웹 메르카토르) 화면 자리 — 지도 위 역 이름이 겹치는지 볼 때
double _mx(double lng, double z) => (lng + 180) / 360 * 256 * math.pow(2, z);
double _my(double lat, double z) {
  final sn = math.sin(lat * math.pi / 180);
  return (0.5 - math.log((1 + sn) / (1 - sn)) / (4 * math.pi)) * 256 * math.pow(2, z);
}

// 역 이름표 너비 어림 (한글 11.5, 그 밖 7)
double _nameW(String n) {
  var w = 12.0;
  for (final r in n.runes) {
    w += r > 0x2E80 ? 11.5 : 7;
  }
  return w;
}

const _darkBg = Color(0xFF1E222A); // 12-12 도식 노선도 바탕 (어둡게)

class _Painter extends CustomPainter {
  bool get dark => world.schem;
  final _World world;
  final List<SubLine> lines;
  final Set<String> strongSet;
  final String? pick, tapped;
  final Map<String, List<SubLine>> byName;
  final Offset home;
  final String homeName;
  final LatLng homeLL;
  final String homeWord;
  final List<Station> local;
  final TransformationController tc;
  final Size Function() view;
  final SubRoute? route;
  final List<String> routeEnds;
  _Painter({
    this.route,
    this.routeEnds = const [],
    required this.world,
    required this.lines,
    required this.strongSet,
    required this.pick,
    required this.byName,
    required this.home,
    required this.homeName,
    required this.homeLL,
    required this.homeWord,
    required this.local,
    required this.tapped,
    required this.tc,
    required this.view,
  }) : super(repaint: tc);

  static final Map<String, TextPainter> _tp = {};
  static List<(String, Rect)> hitLabels = []; // 그린 역 이름 자리 (이름을 눌러도 그 역)
  TextPainter _text(String s, {double size = 11, FontWeight w = FontWeight.w600, Color color = kInk}) {
    final key = '$s|$size|${w.index}|${color.toARGB32()}';
    return _tp[key] ??= (TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Pretendard', fontSize: size, fontWeight: w, color: color, height: 1.1, letterSpacing: -0.3)),
      textDirection: TextDirection.ltr,
    )..layout());
  }

  bool _strong(SubLine l) => strongSet.contains(l.name);

  // 많이 키웠을 때 이름 아래 작은 줄: 「○○선 환승 · 단지에서 1.2km」 + (시간표가 있는 동네 역) 「○○행 3분 · ○○행 5분」
  // 많이 키웠을 때 이름 아래 작은 줄 — 방면마다 한 줄씩 (대표님 11-28: 길면 줄을 바꿔 이름까지 3줄)
  //   「검단호수공원행 8분」 / 「송도달빛축제공원행 7분」 · 시간표가 없는 역은 「○○선 환승」 한 줄
  String _subText(String n, SubLine l, List<SubLine> others) {
    final st = local.where((x) => x.name == n && x.hasTable && (x.line == l.name || x.line.contains(l.name) || l.name.contains(x.line))).firstOrNull;
    final now = DateTime.now();
    final rows = [
      if (st != null)
        for (final ud in st.dirs)
          for (final d in st.next(ud, now, n: 1)) '${st.destOf(d, ud, now)} ${d.minsText}',
    ];
    if (rows.length < 2 && others.isNotEmpty) rows.insert(0, '${others.map((x) => x.name).join('·')} 환승');
    return rows.join('\n');
  }

  // 이름 옆 거리 「여기서 2.2km」 — 파랑으로 구분
  String _distText(LatLng ll) {
    final km = meters(homeLL, ll) / 1000;
    return km < 1 ? '$homeWord ${(km * 1000).round()}m' : '$homeWord ${km.toStringAsFixed(1)}km';
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(tc.value.storage); // 화면 기준 판에 지도 좌표로 그림
    _paint(canvas);
    canvas.restore();
  }

  void _paint(Canvas canvas) {
    final s = _sx(tc.value);
    // 지금 보이는 곳 (가장자리 여유)
    final inv = Matrix4.inverted(tc.value);
    final v = view();
    final tl = MatrixUtils.transformPoint(inv, Offset.zero), br = MatrixUtils.transformPoint(inv, Offset(v.width, v.height));
    final vis = Rect.fromPoints(tl, br).inflate(80 / s);

    final faint = [for (final l in lines) if (!_strong(l)) l];
    final bold = [for (final l in lines) if (_strong(l)) l];
    // 키울수록 글자·점·선도 같이 커짐 (지도 카드처럼) — 1km 가 30점일 때 기준, 최대 2.2배
    final px = s * _World.perKm; // 1km 가 화면 몇 점
    final g = math.pow(px / 34, 0.45).clamp(0.85, 2.3).toDouble(); // 대표님 11-26: 너무 크지도 작지도 않게 → 11-28: 키우면 이름도 눈에 띄게 커지게 (보통 보기 1배 · 끝까지 키우면 2.3배)
    final d = math.pow(g, 1.25).toDouble(); // 역 동그라미는 글자보다 조금 더 빨리 커짐 (끝까지 키우면 약 3.5배)
    final lw = (pick != null ? 5.0 : 4.0) * math.min(g, 2.0) / s;

    void drawLine(SubLine l, Color col, double w) {
      final p = Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final path in l.paths) {
        if (path.length < 2) continue;
        final pth = Path();
        for (var i = 0; i < path.length; i++) {
          final o = world.px(path[i]);
          if (i == 0) {
            pth.moveTo(o.dx, o.dy);
          } else {
            for (final c in world.corners(path[i - 1], path[i])) {
              pth.lineTo(c.dx, c.dy);
            }
            pth.lineTo(o.dx, o.dy);
          }
        }
        canvas.drawPath(pth, p);
      }
    }

    for (final l in faint) {
      drawLine(l, l.color.withValues(alpha: 0.42), 3.2 / s); // 대표님 11-26: 다른 노선이 너무 흐려 안 보임
    }
    for (final l in bold.reversed) {
      drawLine(l, dark ? _darkBg : Colors.white, lw + 3 / s);
      drawLine(l, l.color, lw);
    }

    // 「간단 경로」: 지나는 구간만 진하게 + 진행 방향 화살표 (나머지 노선은 위에서 흐리게)
    final r = route;
    final routeLabels = <(String, Offset, int)>[];
    if (r != null) {
      final rw = 7.0 * math.min(g, 1.4) / s;
      for (final leg in r.legs) {
        final pth = Path();
        for (var i = 0; i < leg.stops.length; i++) {
          final o = world.px(leg.stops[i].$2);
          i == 0 ? pth.moveTo(o.dx, o.dy) : pth.lineTo(o.dx, o.dy);
        }
        Paint pen(Color c, double w) => Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(pth, pen(dark ? _darkBg : Colors.white, rw + 4 / s));
        canvas.drawPath(pth, pen(leg.line.color, rw));
        // 화살표: 구간마다 몇 개 (진행 방향)
        final step = math.max(1, leg.count ~/ 3);
        for (var i = 0; i < leg.stops.length - 1; i += step) {
          final a = world.px(leg.stops[i].$2), b = world.px(leg.stops[i + 1].$2);
          final d = b - a;
          if (d.distance * s < 26) continue;
          final m = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
          final u = d / d.distance, nrm = Offset(-u.dy, u.dx);
          final h = 5.5 * g / s;
          final tri = Path()
            ..moveTo(m.dx + u.dx * h, m.dy + u.dy * h)
            ..lineTo(m.dx - u.dx * h + nrm.dx * h * 0.8, m.dy - u.dy * h + nrm.dy * h * 0.8)
            ..lineTo(m.dx - u.dx * h - nrm.dx * h * 0.8, m.dy - u.dy * h - nrm.dy * h * 0.8)
            ..close();
          canvas.drawPath(tri, Paint()..color = Colors.white);
        }
        for (final st in leg.stops) {
          final o = world.px(st.$2);
          canvas.drawCircle(o, 3.2 * g / s, Paint()..color = Colors.white);
          routeLabels.add((st.$1, o, 2));
        }
      }
      // 갈아타는 역: 흰 알약 + 진한 테두리 · 출발·도착: 파란 큰 점
      final ringP = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / s
        ..color = const Color(0xFF1F2430);
      for (var i = 1; i < r.legs.length; i++) {
        final o = world.px(r.legs[i].stops.first.$2);
        final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 18 * g / s, height: 12 * g / s), Radius.circular(6 * g / s));
        canvas.drawRRect(rr, Paint()..color = Colors.white);
        canvas.drawRRect(rr, ringP);
        routeLabels.add(('${r.legs[i].from} 환승', o, 1));
      }
      for (final (n, o) in [(r.from, world.px(r.fromPos)), (r.to, world.px(r.toPos))]) {
        canvas.drawCircle(o, 9 * g / s, Paint()..color = kBlue.withValues(alpha: 0.2));
        canvas.drawCircle(o, 6 * g / s, Paint()..color = kBlue);
        canvas.drawCircle(
            o,
            6 * g / s,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5 / s
              ..color = Colors.white);
        routeLabels.add((n == r.from ? '출발 $n' : '도착 $n', o, 0));
      }
    } else {
      // 출발역만 고른 상태
      for (final n in routeEnds) {
        for (final l in lines) {
          final st = l.stations.where((x) => x.$1 == n).firstOrNull;
          if (st == null) continue;
          final o = world.px(st.$2);
          canvas.drawCircle(o, 9 * g / s, Paint()..color = kBlue.withValues(alpha: 0.2));
          canvas.drawCircle(o, 6 * g / s, Paint()..color = kBlue);
          routeLabels.add(('출발 $n', o, 0));
          break;
        }
      }
    }

    // 역: 환승역은 흰 알약, 보통 역은 흰 점 + 노선 색 테두리
    final placed = <Rect>[];
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * math.min(g, 1.8) / s;
    final fill = Paint()..color = Colors.white;
    final labels = <(String, Offset, int)>[]; // 이름, 위치, 우선순위 (0 누른 역 · 1 환승 · 2 보통)
    final drawn = <String>{};
    final info = <String, (SubLine, LatLng)>{}; // 이름 → 노선·좌표 (환승 색 점·작은 정보 줄에 씀)
    for (final l in bold) {
      for (final st in l.stations) {
        final o = world.px(st.$2);
        if (!vis.contains(o)) continue;
        final multi = (byName[st.$1] ?? const <SubLine>[]).where(_strong).length > 1;
        if (multi) {
          if (!drawn.add('T|${st.$1}')) continue;
          final r = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 15 * d / s, height: 10 * d / s), Radius.circular(5 * d / s));
          canvas.drawRRect(r, fill);
          canvas.drawRRect(r, ring..color = const Color(0xFF3A3F4A));
        } else if (st.$1 == tapped) {
          // 고른 역: 진한 파란 큰 점 + 흰 테 (대표님 11-26)
          canvas.drawCircle(o, 8 * d / s, Paint()..color = kBlue.withValues(alpha: 0.18));
          canvas.drawCircle(o, 5.6 * d / s, Paint()..color = kBlue);
          canvas.drawCircle(o, 5.6 * d / s, ring..color = Colors.white);
        } else {
          canvas.drawCircle(o, 4.2 * d / s, fill);
          canvas.drawCircle(o, 4.2 * d / s, ring..color = l.color);
        }
        if (drawn.add('L|${st.$1}')) {
          labels.add((st.$1, o, st.$1 == tapped ? 0 : (multi ? 1 : 2)));
          info[st.$1] = (l, st.$2);
        }
      }
    }
    // 조금 키우면 흐린 노선의 역도 작은 점 + 회색 이름으로 (경로를 볼 때는 빼고)
    if (px >= _midPx && r == null && routeEnds.isEmpty) {
      for (final l in faint) {
        for (final st in l.stations) {
          final o = world.px(st.$2);
          if (!vis.contains(o)) continue;
          if (!drawn.add('L|${st.$1}')) continue;
          if (st.$1 == tapped) {
            canvas.drawCircle(o, 8 * d / s, Paint()..color = kBlue.withValues(alpha: 0.18));
            canvas.drawCircle(o, 5.6 * d / s, Paint()..color = kBlue);
            canvas.drawCircle(o, 5.6 * d / s, ring..color = Colors.white);
          } else {
            canvas.drawCircle(o, 3.2 * d / s, fill);
            canvas.drawCircle(o, 3.2 * d / s, ring..color = l.color.withValues(alpha: 0.75));
          }
          labels.add((st.$1, o, st.$1 == tapped ? 0 : 3));
          info[st.$1] = (l, st.$2);
        }
      }
    }

    // 우리 단지
    final hp = Paint()..color = kBlue;
    canvas.drawCircle(home, 8 / s, Paint()..color = kBlue.withValues(alpha: 0.18));
    canvas.drawCircle(home, 4.6 / s, hp);
    canvas.drawCircle(
        home,
        4.6 / s,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / s
          ..color = Colors.white);
    final ht = _text(homeName.length > 12 ? '${homeName.substring(0, 12)}…' : homeName, size: 11, w: FontWeight.w700, color: Colors.white);
    final hr = Rect.fromLTWH(home.dx - (ht.width / 2 + 8) / s, home.dy + 10 / s, (ht.width + 16) / s, (ht.height + 8) / s);
    canvas.drawRRect(RRect.fromRectAndRadius(hr, Radius.circular(hr.height / 2)), hp);
    canvas.save();
    canvas.translate(hr.left + 8 / s, hr.top + 4 / s);
    canvas.scale(1 / s);
    ht.paint(canvas, Offset.zero);
    canvas.restore();
    placed.add(hr);

    // 역 이름: 중요한 것부터, 겹치면 건너뜀. 멀리서 볼 땐 환승역만
    final hits = <(String, Rect)>[];
    if (routeLabels.isNotEmpty) {
      final named = {for (final x in routeLabels) if (x.$3 < 2) x.$1.replaceAll(RegExp(r'^(출발|도착) | 환승$'), '')};
      labels
        ..removeWhere((x) => named.contains(x.$1))
        ..addAll([for (final x in routeLabels) if (x.$3 < 2 || !named.contains(x.$1)) (x.$1, x.$2, x.$3 == 2 ? 1 : x.$3)]);
    }
    labels.sort((a, b) => a.$3.compareTo(b.$3));
    for (final (n, o, pri) in labels) {
      if (pri == 2 && px < 14) continue;
      if (pri == 1 && px < 6) continue;
      final sel = pri == 0;
      double fs(double b) => ((b * g) * 2).round() / 2; // 0.5 단위 (글자 그림 다시 쓰기)
      final tp = _text(n,
          size: fs(sel ? 15 : (pri == 1 ? 13.5 : (pri == 3 ? 11.5 : 12.5))),
          w: sel ? FontWeight.w800 : (pri == 1 ? FontWeight.w700 : FontWeight.w600),
          color: sel ? Colors.white : (dark ? (pri == 3 ? const Color(0xFF9AA3B2) : const Color(0xFFEEF1F5)) : (pri == 3 ? kSub : kInk))); // 대표님 11-26: 글자 더 크게
      // 키우면 더 보이는 것: 갈아타는 노선 색 점(이름 옆) · 작은 정보 줄(이름 아래)
      final inf = info[n];
      final others = (inf == null || px < _midPx) ? const <SubLine>[] : [for (final x in byName[n] ?? const <SubLine>[]) if (x != inf.$1) x];
      final far = inf != null && px >= _farPx;
      final subT = far ? _subText(n, inf.$1, others) : '';
      final sub = subT.isEmpty ? null : _text(subT, size: fs(9.5), w: FontWeight.w500, color: sel ? Colors.white : (dark ? const Color(0xFF9AA3B2) : kSub));
      final dist = far && homeWord.isNotEmpty ? _text(_distText(inf.$2), size: fs(9.5), w: FontWeight.w700, color: sel ? Colors.white : kBlue) : null;
      final dotR = 3.0 * g, dotGap = 2.5 * g, dotLead = 4.0 * g, distLead = 6.0 * g;
      final dotsW = others.isEmpty ? 0.0 : dotLead + others.length * (dotR * 2 + dotGap) - dotGap;
      final line1 = tp.width + dotsW + (dist == null ? 0.0 : distLead + dist.width);
      final w = math.max(line1, sub?.width ?? 0.0) / s, h = (tp.height + (sub == null ? 0 : sub.height + 2)) / s;
      // 오른쪽 → 왼쪽 → 위 → 아래 중 빈 곳
      final gap = (sel ? 8 * d + 5 : (pri == 1 ? 7.5 * d + 4 : (pri == 3 ? 3.2 * d + 4 : 4.2 * d + 5))) / s; // 동그라미가 커진 만큼 이름도 떨어뜨림
      final cands = [
        Rect.fromLTWH(o.dx + gap, o.dy - h / 2, w, h),
        Rect.fromLTWH(o.dx - gap - w, o.dy - h / 2, w, h),
        Rect.fromLTWH(o.dx - w / 2, o.dy - gap - h, w, h),
        Rect.fromLTWH(o.dx - w / 2, o.dy + gap, w, h),
      ];
      Rect? at;
      for (final r in cands) {
        if (!placed.any((p) => p.overlaps(r))) {
          at = r;
          break;
        }
      }
      if (at == null && !sel) continue;
      at ??= cands.first;
      placed.add(at.inflate(2 / s));
      hits.add((n, at.inflate(4 / s)));
      // 선 위에서도 읽히게 반투명 흰 바탕 · 고른 역은 파란 알약에 흰 글자 (잘 보이게)
      if (sel) {
        final pill = RRect.fromRectAndRadius(at.inflate(5 / s), Radius.circular(9 / s));
        canvas.drawRRect(pill.shift(Offset(0, 1 / s)), Paint()
          ..color = kBlue.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 / s));
        canvas.drawRRect(pill, Paint()..color = kBlue);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(at.inflate(1.5 / s), Radius.circular(3 / s)), Paint()..color = dark ? const Color(0xCC1E222A) : const Color(0xD9FFFFFF));
      }
      canvas.save();
      canvas.translate(at.left, at.top);
      canvas.scale(1 / s);
      tp.paint(canvas, Offset.zero);
      if (sub != null) sub.paint(canvas, Offset(0, tp.height + 2));
      if (dist != null) dist.paint(canvas, Offset(tp.width + dotsW + distLead, tp.height - dist.height - 1.2 * g));
      for (var i = 0; i < others.length; i++) {
        final c = Offset(tp.width + dotLead + dotR + i * (dotR * 2 + dotGap), tp.height / 2);
        canvas.drawCircle(c, dotR, Paint()..color = others[i].color);
        if (sel) {
          canvas.drawCircle(
              c,
              dotR,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1
                ..color = Colors.white);
        }
      }
      canvas.restore();
    }
    hitLabels = hits;
  }

  @override
  bool shouldRepaint(covariant _Painter o) =>
      o.route != route || o.routeEnds.join() != routeEnds.join() || o.pick != pick || o.tapped != tapped || o.lines != lines || !setEquals(o.strongSet, strongSet) || o.homeName != homeName || o.local != local || o.homeWord != homeWord || o.homeLL != homeLL;
}

class _StationCard extends StatelessWidget {
  final String name;
  final SubLine line;
  final List<SubLine> transfer;
  final List<Station> local;
  final Complex c;
  final VoidCallback onClose;
  final bool away; // 다른 권역을 보는 중 (거리 숨김)
  final VoidCallback? onFrom, onTo;
  const _StationCard({required this.name, required this.line, required this.transfer, required this.local, required this.c, required this.onClose, this.away = false, this.onFrom, this.onTo});

  @override
  Widget build(BuildContext context) {
    final pos = line.stations.firstWhere((s) => s.$1 == name).$2;
    final st = local.where((s) => s.name == name && s.hasTable && (s.line == line.name || s.line.contains(line.name) || line.name.contains(s.line))).firstOrNull;
    final now = DateTime.now();
    final km = meters(c.pos, pos) / 1000;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: kPad),
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
      decoration: cardBox(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('$name역', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final x in [line, ...transfer])
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(color: x.color, borderRadius: BorderRadius.circular(5)),
                    child: Text(x.name, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
              ]),
            ),
          ),
          if (!away) Text(km < 1 ? '${c.isHere ? '여기서' : '단지에서'} ${(km * 1000).round()}m' : '${c.isHere ? '여기서' : '단지에서'} ${km.toStringAsFixed(1)}km', style: T.tiny),
          IconButton(onPressed: onClose, visualDensity: VisualDensity.compact, icon: const Icon(Icons.close_rounded, size: 18, color: kMute)),
        ]),
        if (st != null) ...[
          for (final ud in st.dirs)
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 10),
              child: Row(children: [
                SizedBox(width: 120, child: Text(st.dest(ud, now), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kSub))),
                for (final d in st.next(ud, now, n: 2))
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: d.minsText, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      TextSpan(text: ' ${d.clock}', style: const TextStyle(fontSize: 10.5, color: kMute)),
                      if (st.shortEnd(d, ud, now).isNotEmpty) TextSpan(text: ' ${st.shortEnd(d, ud, now)}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: kInk)),
                    ])),
                  ),
              ]),
            ),
          if (st.dirs.any((ud) => st.first(ud, now).isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 10),
              child: Text(
                '첫차~막차  ${[for (final ud in st.dirs) if (st.first(ud, now).isNotEmpty) '${st.dest(ud, now)} ${st.first(ud, now)}~${st.last(ud, now)}'].join(' · ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: T.tiny,
              ),
            ),
          const Padding(padding: EdgeInsets.only(top: 2), child: Text('시간표 기준 · 실시간은 지도 앱에서', style: T.tiny)),
        ],
        const SizedBox(height: 9),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (onFrom != null && onTo != null) ...[
              Row(children: [
                Expanded(child: _Btn(label: '여기서 출발', onTap: onFrom!)),
                const SizedBox(width: 10),
                Expanded(child: _Btn(label: '여기로 도착', strong: true, onTap: onTo!)),
              ]),
              const SizedBox(height: 8),
            ],
            Row(children: [
              Expanded(child: _Btn(label: '실시간 도착 (지도 앱)', onTap: () => _openStation(name, line.name, pos))),
              if (!away) ...[
                const SizedBox(width: 10),
                Expanded(child: _Btn(label: c.isHere ? '여기서 이 역까지' : '단지에서 이 역까지', onTap: () => rf.findRoute(context, c, GoPlace('$name역', '', pos.latitude, pos.longitude), fromHere: c.isHere))),
              ],
            ]),
          ]),
        ),
      ]),
    );
  }
}

// 지도 앱으로 역 열기 (길찾기 칸에서 고른 앱 → 카카오맵 → 네이버 지도 → 카카오맵 웹)
Future<void> _openStation(String name, String line, LatLng p) async {
  final q = Uri.encodeComponent('$name역 $line');
  if (!kIsWeb) {
    final pick = await prefGet('bus.goApp') ?? (isIOS ? 'apple' : '');
    if (pick == 'apple' && await openAppleMaps(appleMapsSearch('$name역 $line', lat: p.latitude, lng: p.longitude))) return;
    final kakao = 'kakaomap://search?q=$q&p=${p.latitude},${p.longitude}';
    final naver = 'nmap://search?query=$q&appname=kr.designfeel.dongne';
    for (final u in pick == 'naver' ? [naver, kakao] : [kakao, naver]) {
      try {
        if (await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
    }
  }
  await launchUrl(Uri.parse('https://map.kakao.com/link/search/$q'), mode: LaunchMode.externalApplication);
}

// KTX·일반 기차: 카카오맵 대중교통 길찾기 화면 (앱이 없으면 웹)
Future<void> _openTrain() async {
  if (!kIsWeb) {
    try {
      if (await launchUrl(Uri.parse('kakaomap://route?by=PUBLICTRANSIT'), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
  }
  await launchUrl(Uri.parse('https://map.kakao.com/?target=traffic'), mode: LaunchMode.externalApplication);
}

// 출발역 → 도착역 지도 앱 대중교통 길찾기 (카카오맵 없으면 웹 · 네이버 지도도 고를 수 있게)
Future<void> _openRouteApp(String app, SubRoute r) async {
  final sn = Uri.encodeComponent('${r.from}역'), dn = Uri.encodeComponent('${r.to}역');
  final s = r.fromPos, d = r.toPos;
  final kakaoWeb = 'https://map.kakao.com/link/by/traffic/$sn,${s.latitude},${s.longitude}/$dn,${d.latitude},${d.longitude}';
  final naverWeb = 'https://map.naver.com/p/directions/${s.longitude},${s.latitude},$sn/${d.longitude},${d.latitude},$dn/-/transit';
  if (!kIsWeb) {
    // 아이폰: 고른 지도가 없거나 애플 지도면 애플 지도 대중교통 길찾기 (12-15 애플 심사)
    final pick = await prefGet('bus.goApp') ?? (isIOS ? 'apple' : app);
    if (pick == 'apple' &&
        await openAppleMaps(appleMapsRoute(dLat: d.latitude, dLng: d.longitude, dName: '${r.to}역', sLat: s.latitude, sLng: s.longitude, mode: 'r'))) {
      return;
    }
    if (isIOS && (pick == 'naver' || pick == 'kakao')) app = pick;
    final u = app == 'naver'
        ? 'nmap://route/public?slat=${s.latitude}&slng=${s.longitude}&sname=$sn&dlat=${d.latitude}&dlng=${d.longitude}&dname=$dn&appname=kr.designfeel.dongne'
        : 'kakaomap://route?sp=${s.latitude},${s.longitude}&ep=${d.latitude},${d.longitude}&by=PUBLICTRANSIT';
    try {
      if (await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
  }
  await launchUrl(Uri.parse(app == 'naver' ? naverWeb : kakaoWeb), mode: LaunchMode.externalApplication);
}

// 「간단 경로」 아래 칸: 출발·도착 고르기 · 요약 · 지도 앱 자세히
class _RoutePanel extends StatelessWidget {
  final String? from, to;
  final SubRoute? route;
  final List<String> names;
  final void Function(bool isFrom, String name) onPick;
  final VoidCallback onSwap, onClear;
  final List<(String, double)> nearby; // 가까운 역 (검색 맨 위)
  final bool showClear;
  final Complex c;
  const _RoutePanel({required this.c, required this.from, required this.to, required this.route, required this.names, required this.onPick, required this.onSwap, required this.onClear, this.nearby = const [], this.showClear = false});

  Future<void> _search(BuildContext context, bool isFrom) async {
    final n = await showGripSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
      builder: (_) => _StationSearch(title: isFrom ? '출발역' : '도착역', names: names, nearby: nearby),
    );
    if (n != null) onPick(isFrom, n);
  }

  @override
  Widget build(BuildContext context) {
    final r = route;
    Widget field(String label, String? v, bool isFrom) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _search(context, isFrom),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              // 대표님 11-28: 바깥 구분선보다 약해 보였음 → 테두리·둥글기를 살림 (중요한 기능)
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: v == null ? const Color(0xFFAEB9C8) : kBlue),
                boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 8)],
              ),
              child: Row(children: [
                Icon(isFrom ? Icons.trip_origin_rounded : Icons.place_outlined, size: 15, color: v == null ? kMute : kBlue),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontSize: 11.5, color: kSub, fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Expanded(child: Text(v ?? (isFrom ? '출발역 찾기' : '도착역 찾기'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: v == null ? 12.5 : 15, fontWeight: v == null ? FontWeight.w500 : FontWeight.w800, color: v == null ? kMute : kInk, letterSpacing: -0.4))),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kPad),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          field('출발', from, true),
          IconButton(tooltip: '출발·도착 바꾸기', onPressed: from == null && to == null ? null : onSwap, icon: const Icon(Icons.swap_horiz_rounded, color: kBlue)),
          field('도착', to, false),
          if (showClear)
            IconButton(tooltip: '경로 지우기', visualDensity: VisualDensity.compact, onPressed: onClear, icon: const Icon(Icons.close_rounded, size: 20, color: kSub)),
        ]),
        if (from != null && to != null && r == null)
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('두 역을 잇는 길을 찾지 못했어요 (다른 권역이거나 자료가 없어요)', style: T.small)),
        // KTX·일반 기차역은 도시철도 자료에 없음 → 카카오맵 대중교통 길찾기로 (대표님 12-01)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _openTrain,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), visualDensity: VisualDensity.compact, foregroundColor: kSub),
            icon: const Icon(Icons.train_rounded, size: 16),
            label: const Text('KTX·기차는 카카오맵에서 찾기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 6),
          // 12-24 대표님: 「어디 가겠다고 찍으면 지금 어느 역·몇 분 남았는지 알림으로」 — 결과를 내리지 않아도 바로 보이게 맨 위에
          if (kRideGuide) ...[
            RideStartBtn(key: ValueKey('ride${routeKey(r)}'), specs: () async => rideSpecs(r)),
            const SizedBox(height: 10),
          ],
          // 결과는 카드 하나로 떼어 보여 줌 — 위(출발·도착 칸)·아래(단추)와 섞이지 않게 (대표님 11-28)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFDDE2EA)),
              boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12)],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              // 어디서 갈아타는지가 먼저 (처음 가는 사람은 몇 번, 어디서 갈아타는지가 제일 궁금함)
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: r.transfers == 0 ? '갈아타지 않고 한 번에' : '${r.transfers}번 갈아타요', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.6)),
                  TextSpan(text: '   약 ${r.minutes}분 · ${r.stops}정거장', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: kSub)),
                ]),
              ),
              // 막차 역산 (대표님 12-11): 늦어도 몇 시에 타야 도착역까지 가는지
              _LastTrainBox(key: ValueKey(routeKey(r)), route: r),
              const SizedBox(height: 12),
              Container(height: 1, color: const Color(0xFFEEF1F5)),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < r.legs.length; i++) ...[
                      if (i > 0)
                        // 갈아타는 곳: 옅은 파란 띠 하나 (구간과 구간 사이를 끊어 줌)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: const Color(0xFFF1FCF6), borderRadius: BorderRadius.circular(4)),
                              child: Builder(builder: (_) {
                                final q = quickXfer(r.legs[i].from, r.legs[i - 1].line.name, r.legs[i].line.name,
                                    [for (final s in r.legs[i].stops.skip(1).take(3)) s.$1]);
                                return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.sync_alt_rounded, size: 14, color: kBlue),
                                    const SizedBox(width: 6),
                                    Text('${r.legs[i].from}역에서 갈아타기', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.3)),
                                  ]),
                                  // 12-14: 철도산업정보센터 빠른 환승 칸·문
                                  if (q != null)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 20, top: 2),
                                      child: Text('빠른 환승 · $q', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kSub, letterSpacing: -0.2, height: 1.3)),
                                    ),
                                ]);
                              }),
                            ),
                          ),
                        ),
                      // 구간: 왼쪽 호선 색 막대 + 작은 호선 이름 + 굵은 「어디 → 어디」
                      IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Container(width: 5, decoration: BoxDecoration(color: r.legs[i].line.color, borderRadius: BorderRadius.circular(1.5))),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text('${r.legs[i].line.name} · ${r.legs[i].count}정거장', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kSub, letterSpacing: -0.2, height: 1.3)),
                              const SizedBox(height: 2),
                              Text('${r.legs[i].from} → ${r.legs[i].to}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.4, height: 1.3)),
                            ]),
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Btn(label: '지도 앱', onTap: () => _openRouteApp('kakao', r))),
            const SizedBox(width: 10),
            // 12-13 대표님: 앱 안 통합 길찾기(버스·지하철 함께 · 시간·요금·환승)로
            Expanded(
                flex: 2,
                child: _Btn(
                    label: '자세한 길찾기',
                    strong: true,
                    onTap: () => rf.findRoute(context, c, GoPlace('${r.to}역', '', r.toPos.latitude, r.toPos.longitude), from: GoPlace('${r.from}역', '', r.fromPos.latitude, r.fromPos.longitude)))),
          ]),
          const SizedBox(height: 8),
          const Text('소요 시간은 거리로 어림한 값이에요. 막차는 시간표 기준이라 당일 사정으로 달라질 수 있어요.', style: T.tiny),
          const SizedBox(height: 4),
        ],
      ]),
    );
  }
}

/// 노선도 경로 → 「가는 중」 안내 구간 (12-24)
List<RideSpec> rideSpecs(SubRoute r) => [
      for (final l in r.legs)
        RideSpec(
          line: l.line.name,
          color: l.line.color.toARGB32(),
          pos: l.stops.first.$2,
          stops: [for (final s in l.stops) s.$1],
          est: [for (var i = 0; i + 1 < l.stops.length; i++) RouteLeg(l.line, l.stops.sublist(i, i + 2)).minutes],
        ),
    ];

/// 길찾기(카카오)가 지하철 구간의 가운데 역을 안 줄 때 우리 노선 자료로 채움. 못 찾으면 빈 목록 (12-24)
Future<List<String>> fillStops(LatLng at, String line, String a, String b) async {
  try {
    final all = await linesOf(regionOf(at) ?? nearestRegion(at));
    String find(SubLine l, String n) => l.stations.map((s) => s.$1).firstWhere((x) => rideName(x) == rideName(n), orElse: () => '');
    final want = rideName(rideLineName(line));
    for (final l in all) {
      if (rideName(l.name) != want) continue;
      final f = find(l, a), t = find(l, b);
      if (f.isEmpty || t.isEmpty) continue;
      final r = findRoute([l], f, t);
      if (r != null && r.legs.length == 1) return [for (final s in r.legs.first.stops) s.$1];
    }
  } catch (_) {}
  return const [];
}

// 경로 결과 안 「오늘 막차」 줄 (대표님 12-11)
// 출발역에서 늦어도 몇 시 열차를 타야 하는지 + 갈아타는 곳 막차. 1분마다 남은 시간을 다시 그림
class _LastTrainBox extends StatefulWidget {
  final SubRoute route;
  const _LastTrainBox({super.key, required this.route});
  @override
  State<_LastTrainBox> createState() => _LastTrainBoxState();
}

class _LastTrainBoxState extends State<_LastTrainBox> {
  LastTrain? _lt, _next;
  bool _done = false;
  int _walk = 5; // 역까지 걷는 시간(분) — 휴대폰에 기억
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  Future<void> _load() async {
    final w = int.tryParse(await prefGet('subway.walk') ?? '');
    if (w != null) _walk = w;
    final now = DateTime.now();
    final lt = await lastTrainFor(widget.route, now);
    final nx = lt == null ? null : await nextTripFor(widget.route, now, _walk);
    if (!mounted) return;
    setState(() {
      _lt = lt;
      _next = nx;
      _done = true;
    });
  }

  Future<void> _refresh() async {
    if (_lt == null) {
      if (mounted) setState(() {});
      return;
    }
    final nx = await nextTripFor(widget.route, DateTime.now(), _walk);
    if (mounted) setState(() => _next = nx);
  }

  Future<void> _pickWalk() async {
    final v = await showGripSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${widget.route.from}역까지 걷는 시간', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk)),
            const SizedBox(height: 4),
            const Text('지금 나가면 탈 열차를 이 시간만큼 뒤로 잡아요', style: T.tiny),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in const [0, 3, 5, 7, 10, 15, 20])
                ChoiceChip(
                  label: Text(m == 0 ? '역에 있음' : '$m분'),
                  selected: m == _walk,
                  onSelected: (_) => Navigator.pop(context, m),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (v == null || v == _walk) return;
    _walk = v;
    await prefSet('subway.walk', '$v');
    await _refresh();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_done) {
      return const Padding(padding: EdgeInsets.only(top: 10), child: Text('지금 나가면 탈 열차와 막차를 계산하고 있어요…', style: T.tiny));
    }
    final lt = _lt;
    if (lt == null) {
      return const Padding(padding: EdgeInsets.only(top: 10), child: Text('이 경로 일부 역은 시간표를 아직 모으는 중이라 막차를 셀 수 없어요', style: T.tiny));
    }
    const warm = Color(0xFFE0603A);
    final nowM = serviceNow(DateTime.now());
    final left = lt.dep - nowM;
    final gone = left < 0;
    final soon = !gone && left <= 60;
    final f = lt.first;
    final nx = _next;
    // 지금 나가면: 집에서 나서야 할 때까지 남은 분 = 열차 출발 - 걷는 시간 - 지금
    final go = nx == null ? null : nx.dep - _walk - nowM;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(6)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // ① 지금 나가면 (대표님 12-11 「와 좋네」 2순위)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: nx == null
                  ? const Text('오늘은 탈 수 있는 열차가 없어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kSub))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text.rich(TextSpan(children: [
                        const TextSpan(text: '지금 나가면  ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kSub)),
                        TextSpan(text: hm(nx.dep), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5)),
                        TextSpan(text: '  열차 → ${hm(nx.arr)}쯤 도착', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kSub)),
                      ])),
                      const SizedBox(height: 2),
                      Text(
                        go! <= 0 ? '바로 나가세요 · ${nx.first.end}행' : '$go분 뒤 나가면 돼요 · ${nx.first.end}행',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBlue, height: 1.35),
                      ),
                    ]),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: _pickWalk,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFDDE2EA))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.directions_walk_rounded, size: 13, color: kSub),
                  const SizedBox(width: 3),
                  Text(_walk == 0 ? '역에 있음' : '역까지 $_walk분', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kSub)),
                  const Icon(Icons.expand_more_rounded, size: 14, color: kSub),
                ]),
              ),
            ),
          ]),
          const Padding(padding: EdgeInsets.symmetric(vertical: 9), child: SizedBox(height: 1, child: ColoredBox(color: Color(0xFFE6E9EE)))),
          // ② 오늘 막차
          Text.rich(TextSpan(children: [
            const TextSpan(text: '오늘 막차  ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kSub)),
            TextSpan(text: hm(lt.dep), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: gone ? kMute : kInk, letterSpacing: -0.4, decoration: gone ? TextDecoration.lineThrough : null)),
            TextSpan(text: '  ${f.from} 출발 → ${hm(lt.arr)}쯤 도착', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kSub)),
          ])),
          const SizedBox(height: 2),
          Text(
            gone ? '오늘 막차는 이미 지났어요' : (soon ? '막차까지 $left분 남았어요 · ${f.end}행' : '늦어도 ${hm(lt.dep)}에 ${f.from}에서 ${f.end}행을 타세요'),
            style: TextStyle(fontSize: 12, fontWeight: soon ? FontWeight.w800 : FontWeight.w600, color: soon ? warm : kSub, height: 1.35),
          ),
          for (var i = 1; i < lt.legs.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${lt.legs[i].from} 갈아타기 막차 ${hm(lt.legs[i].dep)} · ${lt.legs[i].line.name} ${lt.legs[i].end}행', style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.35)),
            ),
        ]),
      ),
    );
  }
}

// 역 이름 검색
class _StationSearch extends StatefulWidget {
  final String title;
  final List<String> names;
  final List<(String, double)> nearby;
  const _StationSearch({required this.title, required this.names, this.nearby = const []});
  @override
  State<_StationSearch> createState() => _StationSearchState();
}

class _StationSearchState extends State<_StationSearch> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final l = q.isEmpty ? widget.names : widget.names.where((n) => n.contains(q)).toList();
    // 아무것도 안 적었을 땐 가까운 역부터 (그 아래 가나다순 전체)
    final nb = q.isEmpty ? widget.nearby : const <(String, double)>[];
    String far(double m) => m < 1000 ? '${m.round()}m' : '${(m / 1000).toStringAsFixed(1)}km';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(kPad, 16, kPad, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => q = v.trim().replaceAll('역', '')),
                decoration: InputDecoration(
                  hintText: '${widget.title} 이름',
                  prefixIcon: const Icon(Icons.search_rounded, color: kBlue),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFAEB9C8))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFAEB9C8))),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: kBlue)),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: l.length + (nb.isEmpty ? 0 : nb.length + 2),
                itemBuilder: (_, i) {
                  if (nb.isNotEmpty) {
                    if (i == 0) return const Padding(padding: EdgeInsets.fromLTRB(kPad, 8, kPad, 2), child: Text('가까운 역', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kBlue)));
                    if (i <= nb.length) {
                      final e = nb[i - 1];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.near_me_outlined, size: 18, color: kBlue),
                        minLeadingWidth: 20,
                        title: Text('${e.$1}역', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        trailing: Text(far(e.$2), style: T.tiny),
                        onTap: () => Navigator.pop(context, e.$1),
                      );
                    }
                    if (i == nb.length + 1) return const Padding(padding: EdgeInsets.fromLTRB(kPad, 12, kPad, 2), child: Text('모든 역', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kSub)));
                    i -= nb.length + 2;
                  }
                  return ListTile(dense: true, title: Text('${l[i]}역', style: const TextStyle(fontSize: 15)), onTap: () => Navigator.pop(context, l[i]));
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- 작은 부품 ----------------

class _Btn extends StatelessWidget {
  final String label;
  final bool strong;
  final VoidCallback onTap;
  const _Btn({required this.label, required this.onTap, this.strong = false});
  @override
  Widget build(BuildContext context) => Material(
        color: strong ? kBlue : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: BorderSide(color: strong ? kBlue : const Color(0xFFDDE2EA))),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: onTap,
          child: SizedBox(
            height: 42,
            child: Center(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: strong ? Colors.white : kInk))),
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Pill({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFFDDE2EA))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          ),
        ),
      );
}

// 권역 고르기 단추 「🗺 수도권 노선도 | 다른 지역 노선도 보기 ▾」 (12-15)
class _RegionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _RegionChip({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: const Color(0xFFF2F8F5),
          shape: const StadiumBorder(side: BorderSide(color: Color(0xFFDDE2EA))),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.map_outlined, size: 15, color: kBlue),
                const SizedBox(width: 5),
                Text('$label 노선도', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kInk)),
                Container(width: 1, height: 12, margin: const EdgeInsets.symmetric(horizontal: 9), color: const Color(0xFFD5DBD8)),
                const Text('다른 지역 노선도 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kBlue)),
                const Icon(Icons.expand_more_rounded, size: 18, color: kBlue),
              ]),
            ),
          ),
        ),
      );
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  final bool on;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.color, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: on ? color : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: on ? color : const Color(0xFFDDE2EA))),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!on) ...[Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 6)],
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : kInk)),
              ]),
            ),
          ),
        ),
      );
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: color, width: 1))),
      );
}

// 지도 위 역: 이름표 + 점 (아래 가운데가 역 자리)
class _NamedDot extends StatelessWidget {
  final String name;
  final Color color;
  final bool strong;
  const _NamedDot({required this.name, required this.color, this.strong = false});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(2)),
            child: Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: TextStyle(fontFamily: 'Pretendard', fontSize: 11.5, fontWeight: strong ? FontWeight.w800 : FontWeight.w700, color: kInk, height: 1.2, letterSpacing: -0.3)),
          ),
          const SizedBox(height: 2),
          Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: color, width: 1))),
        ]),
      );
}

class _StationTag extends StatelessWidget {
  final String name;
  final Color color;
  const _StationTag({required this.name, required this.color});
  // 대표님 11-26: 고른 역이 잘 표가 안 남 → 노선 색을 진하게·글자 크게·그림자, 아래 점도 꽉 찬 큰 점
  Color get _deep {
    final h = HSLColor.fromColor(color);
    return h.withLightness((h.lightness - 0.18).clamp(0.22, 0.5)).withSaturation((h.saturation + 0.1).clamp(0, 1)).toColor();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _deep,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white, width: 1),
              boxShadow: [BoxShadow(color: _deep.withValues(alpha: 0.45), blurRadius: 12)],
            ),
            child: Text('$name역', maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, height: 1.2, letterSpacing: -0.4)),
          ),
          const SizedBox(height: 3),
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(color: _deep, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1), boxShadow: [BoxShadow(color: _deep.withValues(alpha: 0.5), blurRadius: 8, spreadRadius: 1)]),
          ),
        ]),
      );
}


// ---------------- 홈 위젯 「우리 역 노선도」 (대표님 11-26) ----------------
// 우리 단지에서 가장 가까운 노선의 띠 — 우리 역이 가운데, 역을 누르면 노선도 화면
class LineHomeWidget extends StatefulWidget {
  final Complex c;
  const LineHomeWidget({super.key, required this.c});
  @override
  State<LineHomeWidget> createState() => _LineHomeWidgetState();
}

class _LineHomeWidgetState extends State<LineHomeWidget> {
  SubLine? line;
  String mine = '';
  List<(String, LatLng)> strip = const [];
  Map<String, List<SubLine>> byName = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = regionOf(widget.c.pos);
    if (r == null) return;
    final l = await linesOf(r);
    if (l.isEmpty || !mounted) return;
    double dist(SubLine x) => x.stations.map((s) => meters(widget.c.pos, s.$2)).fold(double.infinity, (a, b) => a < b ? a : b);
    final best = [...l]..sort((a, b) => dist(a).compareTo(dist(b)));
    final ln = best.first;
    if (dist(ln) > 5000 || ln.stations.isEmpty) return;
    var st = ln.stations.first;
    for (final s in ln.stations) {
      if (meters(widget.c.pos, s.$2) < meters(widget.c.pos, st.$2)) st = s;
    }
    final bn = <String, List<SubLine>>{};
    for (final x in l) {
      for (final s in x.stations) {
        final v = bn[s.$1] ??= [];
        if (!v.contains(x)) v.add(x);
      }
    }
    setState(() {
      line = ln;
      mine = st.$1;
      strip = lineStrip(ln, st.$1);
      byName = bn;
    });
  }

  void _open() => pushNearby(context, 'subway', widget.c, (b) => LinesPage(c: b));

  @override
  Widget build(BuildContext context) {
    final l = line;
    if (l == null || strip.length < 2) return const SizedBox.shrink();
    final also = [for (final x in byName[mine] ?? const <SubLine>[]) if (x != l) x.name];
    // 가로 노선 띠는 뺌 — 한 줄 카드로 (대표님 11-27·28)
    // 12-01 대표님: 이 카드만 아이콘·글 크기가 따로 놂 → 다른 한 줄 카드(MainRowCard)와 똑같이
    return MainRowCard(
      icon: 'subway',
      bold: '우리 역',
      thin: '노선도',
      sub: '$mine역 · ${[l.name, ...also].join(' · ')}',
      subLines: 1,
      trailing: const Icon(Icons.chevron_right_rounded, color: kSub),
      onTap: _open,
    );
  }
}

// 확대·축소 단추 (12-12 대표님) — 흰 바탕 세로 두 칸, 집 단추와 같은 테두리
class _ZoomBtns extends StatelessWidget {
  final VoidCallback onIn, onOut;
  const _ZoomBtns({required this.onIn, required this.onOut});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19), side: const BorderSide(color: Color(0xFFDDE2EA))),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(onTap: onIn, child: const SizedBox(width: 38, height: 38, child: Icon(Icons.add_rounded, size: 20, color: kInk))),
          Container(width: 22, height: 1, color: const Color(0xFFE6EAF0)),
          InkWell(onTap: onOut, child: const SizedBox(width: 38, height: 38, child: Icon(Icons.remove_rounded, size: 20, color: kInk))),
        ]),
      );
}

/// 역 정보 창(12-14)에서 쓰는 이 역의 빠른 환승 칸·문 전체
Future<List<Map>> xferRowsFor(String station) async {
  await _loadXfer();
  return _xferAll?[_nm(station)] ?? const [];
}
