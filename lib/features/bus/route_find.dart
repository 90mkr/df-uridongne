// 앱 안 대중교통 길찾기 (12-13 대표님: 네이버 지도처럼 「몇 분 · 몇 시 도착 · 요금 · 타는 정류장에 지금 오는 버스」까지)
// 경로는 카카오맵 「대중교통 경로 조회」(다리 /kk/v2/routing/publictraffic, 하루 1,000건 무료 · 넘으면 건당 10원)
// + 타는 정류장의 실시간 도착은 우리가 이미 쓰는 국토부 버스 정보(arrivals)로 붙임.
// 카카오 정책상 결과는 저장하지 않고 그때그때 부름. 한 휴대폰 하루 40번까지 — 넘거나 실패하면 지도 앱으로 바로 넘김.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/here.dart';
import '../../core/kk.dart';
import '../../core/nav.dart' show startNav;
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'widgets.dart' show StopNoTag;
import 'go_page.dart';
import 'route_page.dart' show BusRoutePage;
import '../../core/dnmap.dart';
import '../subway/feature.dart' show kSubwayCol, lineColor;
import '../subway/lines_page.dart' show fillStops;
import '../subway/ride.dart';
import '../subway/ride_ctl.dart' show kRideGuide;
import '../subway/ride_page.dart' show RideStartBtn;

part 'route_detail.dart';

const _dayKey = 'bus.routeFind.day';
const _dayMax = 40;

class _Step {
  final String type; // WALKING · BUS · SUBWAY
  final int secs, meters;
  final List<String> stops; // 타는 곳 → … → 내리는 곳
  final List<(String, String)> vehicles; // (종류, 이름·번호)
  final LatLng? from; // 이 구간 시작 좌표 (버스 정류장 찾기용) — 카카오가 정류장 좌표를 주면 그것
  final String line; // 지하철 노선 이름 등
  final List<LatLng> pts; // 이 구간 길 좌표 (경로 지도용)
  _Step(this.type, this.secs, this.meters, this.stops, this.vehicles, this.from, [this.line = '', this.pts = const []]);
}

class _Route {
  final int secs, fare, transfers;
  final List<_Step> steps;
  _Route(this.secs, this.fare, this.transfers, this.steps);
}

List<_Route> _parse(Map j) {
  final out = <_Route>[];
  for (final r in (j['routes'] as List? ?? const [])) {
    if (r is! Map) continue;
    final p = r['properties'] as Map? ?? const {};
    final steps = <_Step>[];
    for (final s in (r['steps'] as List? ?? const [])) {
      if (s is! Map) continue;
      final sp = s['properties'] as Map? ?? const {};
      final pts = ((s['path'] as Map?)?['points'] as List?) ?? const [];
      LatLng? from;
      final st0 = (sp['stops'] as List?)?.firstOrNull;
      if (st0 is Map && st0['x'] is num && st0['y'] is num) {
        from = LatLng((st0['y'] as num).toDouble(), (st0['x'] as num).toDouble());
      } else if (pts.isNotEmpty && pts.first is List && (pts.first as List).length >= 2) {
        final f = pts.first as List;
        from = LatLng((f[1] as num).toDouble(), (f[0] as num).toDouble());
      }
      steps.add(_Step(
        '${sp['type'] ?? ''}',
        (sp['time'] as num?)?.round() ?? 0,
        (sp['distance'] as num?)?.round() ?? 0,
        [for (final x in (sp['stops'] as List? ?? const [])) if (x is Map) '${x['name'] ?? ''}'],
        [for (final v in (sp['vehicles'] as List? ?? const [])) if (v is Map) ('${v['type'] ?? ''}', '${v['name'] ?? ''}')],
        from,
        '${(sp['line'] is Map ? (sp['line'] as Map)['name'] : null) ?? ''}',
        [for (final q in pts) if (q is List && q.length >= 2 && q[0] is num && q[1] is num) LatLng((q[1] as num).toDouble(), (q[0] as num).toDouble())],
      ));
    }
    // 12-13 대표님 화면: 「걷기 0분」·막대가 버스 한 칸만 — 걷는 구간 이름이 WALKING 이 아닐 수 있어 버스·지하철 말고는 모두 걷기로,
    // 그래도 총 시간보다 구간 합이 모자라면 남는 시간을 걷기(앞)로 보탬
    for (var i = 0; i < steps.length; i++) {
      final t = steps[i].type;
      if (t != 'BUS' && t != 'SUBWAY' && t != 'WALKING') {
        final o = steps[i];
        steps[i] = _Step('WALKING', o.secs, o.meters, o.stops, o.vehicles, o.from, o.line, o.pts);
      }
    }
    // 12-13 대표님 화면: 인천1호선이 버스 그림·「일반」으로 나옴 — 카카오가 전철 구간을 버스처럼 줄 때가 있어 이름으로 바로잡음
    for (var i = 0; i < steps.length; i++) {
      final o = steps[i];
      // 12-13 화면: 수인분당선도 버스 그림 — 노선 이름이 vehicles 가 아니라 line 에만 올 때가 있어 둘 다 봄
      final names = [for (final v in o.vehicles) v.$2, if (o.line.isNotEmpty) o.line];
      if (o.type == 'BUS' && names.isNotEmpty && names.any(_subName) && !names.any((n) => RegExp(r'^[\d-]+$').hasMatch(n.trim()))) {
        steps[i] = _Step('SUBWAY', o.secs, o.meters, o.stops, o.vehicles, o.from, o.line, o.pts);
      }
    }
    final total = (p['totalTime'] as num?)?.round() ?? 0;
    final sum = steps.fold(0, (a, b) => a + b.secs);
    if (total - sum >= 60) steps.insert(0, _Step('WALKING', total - sum, 0, const [], const [], null));
    final fare = p['fare'];
    out.add(_Route(
      (p['totalTime'] as num?)?.round() ?? steps.fold(0, (a, b) => a + b.secs),
      fare is Map ? ((fare['value'] as num?)?.round() ?? 0) : ((fare as num?)?.round() ?? 0),
      (p['transfers'] as num?)?.round() ?? 0,
      steps,
    ));
  }
  return out;
}

bool _subName(String n) => RegExp(r'(\d+호선|선|철도|경전철|GTX.*)$').hasMatch(n.trim()) && !RegExp(r'^[\d-]+$').hasMatch(n.trim());

// 지하철 구간의 역 이름엔 「역」을 붙임 (송도달빛축제공원 → 송도달빛축제공원역)
String _stn(_Step s, String n) => s.type == 'SUBWAY' && !n.endsWith('역') ? '$n역' : n;

String _no(String s) => s.replaceAll(RegExp(r'\s'), '').replaceAll('번', '');
String _norm(String s) => s.replaceAll(RegExp(r'[\s.·]'), '');

/// 이름이 같은(또는 60m 안) 정류장 중 구간 시작 좌표에 가장 가까운 것 — 길 양쪽 같은 이름 정류장을 좌표로 가림
Stop? matchStop(List<Stop> near, String name, LatLng? at) {
  Stop? best;
  var bd = 1e9;
  for (final s in near) {
    final d = at == null ? 0.0 : const Distance().as(LengthUnit.Meter, at, s.pos);
    final same = _norm(s.name) == _norm(name);
    if (!same && d > 60) continue;
    final score = d - (same ? 1000 : 0);
    if (score < bd) {
      bd = score;
      best = s;
    }
  }
  return best;
}

String _hm(DateTime t) {
  final h = t.hour, m = t.minute.toString().padLeft(2, '0');
  return '${h < 12 ? '오전' : '오후'} ${h % 12 == 0 ? 12 : h % 12}:$m';
}

/// 오늘 이 휴대폰에서 몇 번 불렀나 — 넘으면 지도 앱으로
Future<bool> _takeOne() async {
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final p = (await prefGet(_dayKey) ?? '').split('|');
  final n = p.length == 2 && p[0] == today ? int.tryParse(p[1]) ?? 0 : 0;
  if (n >= _dayMax) return false;
  await prefSet(_dayKey, '$today|${n + 1}');
  return true;
}

/// 길찾기 칸에서 장소를 누르면 여기로 — 앱 안에서 경로를 보여 줌 (안 되면 지도 앱)
Future<void> findRoute(BuildContext context, Complex c, GoPlace to, {bool fromHere = false, bool reverse = false, GoPlace? from}) async {
  if (!await _takeOne()) {
    if (context.mounted) await openTransit(context, c, to, fromHere: fromHere, reverse: reverse);
    return;
  }
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => _RoutePage(c: c, to: to, fromHere: fromHere, reverse: reverse, from: from)));
}

class _RoutePage extends StatefulWidget {
  final Complex c;
  final GoPlace to;
  final bool fromHere, reverse;
  final GoPlace? from; // 정해진 출발지 (지하철 역 → 역 등)
  const _RoutePage({required this.c, required this.to, required this.fromHere, required this.reverse, this.from});
  @override
  State<_RoutePage> createState() => _RoutePageState();
}

class _RoutePageState extends State<_RoutePage> {
  List<_Route>? routes;
  String? fail;
  int tab = 0; // 0 전체 1 버스 2 지하철
  late String sName, dName;
  DateTime at = DateTime.now();
  final live = <String, String>{}; // '정류장이름|버스번호' → '12분 후' 같은 실시간 글
  DateTime? liveAt; // 실시간 도착을 마지막으로 불러온 때
  List<Stop> _near = [];
  Timer? _t;
  // 12-15 대표님: 한 정거장도 안 되는 거리에 억지로 버스를 끼워 넣던 것 — 걸어갈 만하면 「걸어서」를 먼저
  int walkSecs = 0, walkM = 0; // 직선 거리 × 1.3(실제 길) ÷ 분속 67m
  LatLng? _dest;
  static const _walkOnlyM = 350; // 직선 이만큼 안이면 대중교통을 아예 찾지 않음 (걸어서 약 7분)
  static const _walkTopSecs = 15 * 60; // 걸어서 15분 안이면 맨 위에 「걸어서」

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (busShown()) _live();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final c = widget.c, to = widget.to;
    LatLng s;
    final fp = widget.from;
    if (fp != null) {
      s = LatLng(fp.lat, fp.lng);
    } else if (widget.reverse) {
      s = LatLng(to.lat, to.lng);
    } else if (widget.fromHere) {
      final p = myPos.value ?? await myLocation();
      if (p == null) {
        setState(() => fail = '지금 위치를 알 수 없어요. 위치 사용을 허용해 주세요.');
        return;
      }
      s = p;
    } else {
      s = c.pos;
    }
    final d = widget.reverse ? c.pos : LatLng(to.lat, to.lng);
    sName = fp?.name ?? (widget.reverse ? to.name : (widget.fromHere ? '지금 내 위치' : c.name));
    dName = widget.reverse ? c.name : to.name;
    _dest = d;
    final straight = const Distance().as(LengthUnit.Meter, s, d);
    walkM = (straight * 1.3).round();
    walkSecs = (walkM / 67 * 60).round();
    if (straight <= _walkOnlyM) {
      // 아주 가까움 — 카카오 조회 없이 걸어가기만 (조회 한도도 아낌)
      at = DateTime.now();
      setState(() => routes = []);
      return;
    }
    final j = await kkGet('v2/routing/publictraffic', {
      'start_x': '${s.longitude}',
      'start_y': '${s.latitude}',
      's_name': sName,
      'end_x': '${d.longitude}',
      'end_y': '${d.latitude}',
      'e_name': dName,
    });
    if (!mounted) return;
    at = DateTime.now();
    if (j == null) {
      // 다리·카카오가 안 되면 예전처럼 지도 앱으로 바로 (빈 화면 대신)
      final nav = Navigator.of(context);
      nav.pop();
      await openTransit(nav.context, c, to, fromHere: widget.fromHere, reverse: widget.reverse);
      return;
    }
    final st = '${j['status'] ?? ''}';
    // 12-13 대표님: 「한도 차면 지도 앱, 오류 나면 지도 앱」 — 경로가 정말 없는 경우(같은 곳·경로 없음)만 글로 알리고 나머지는 지도 앱으로
    if (st != 'OK' && st != 'EQUAL_POINTS' && st != 'NO_RESULTS') {
      final nav = Navigator.of(context);
      nav.pop();
      await openTransit(nav.context, c, to, fromHere: widget.fromHere, reverse: widget.reverse);
      return;
    }
    if (st == 'NO_RESULTS' && walkSecs > 0 && walkSecs <= 40 * 60) {
      setState(() => routes = []); // 대중교통이 없어도 걸어갈 만하면 「걸어서」 카드
      return;
    }
    if (st != 'OK') {
      setState(() => fail = switch (st) {
            'EQUAL_POINTS' => '출발과 도착이 같은 곳이에요.',
            'NO_RESULTS' => '대중교통 경로가 없어요. 걸어가기 가까운 거리일 수 있어요.',
            _ => '경로를 찾지 못했어요.',
          });
      return;
    }
    setState(() => routes = _parse(j));
    // 출발 둘레 정류장 (실시간 붙이기용)
    final base = (widget.reverse || fp != null) ? Complex(id: 'route_s', name: sName, addr: '', areaId: c.areaId, lat: s.latitude, lng: s.longitude) : (widget.fromHere ? hereComplex(s, c) : c);
    try {
      _near = await stopsNear(base);
    } catch (_) {}
    _live();
  }

  // 경로마다 첫 버스 구간의 타는 정류장에 지금 오는 그 번호 버스 (최대 2대)
  Future<void> _live() async {
    final rs = routes;
    if (rs == null || _near.isEmpty) return;
    final want = <Stop, Set<String>>{};
    for (final r in rs) {
      final b = r.steps.where((x) => x.type == 'BUS').firstOrNull;
      if (b == null || b.stops.isEmpty) continue;
      final st = _match(b.stops.first, b.from);
      if (st == null) continue;
      want.putIfAbsent(st, () => {}).addAll(b.vehicles.map((v) => _no(v.$2)));
    }
    for (final e in want.entries) {
      final arr = await arrivalsSteady(e.key);
      if (arr == null || !mounted) continue;
      for (final no in e.value) {
        final hit = [for (final a in arr) if (_no(a.routeNo) == no) a]..sort((x, y) => x.secs.compareTo(y.secs));
        live['${e.key.name}|$no'] = hit.isEmpty ? '' : hit.take(2).map((a) => a.soon ? '곧 도착' : '${a.mins}분 후').join(' · ');
      }
    }
    liveAt = DateTime.now();
    if (mounted) setState(() {});
  }


  Stop? _match(String name, LatLng? at) => matchStop(_near, name, at);


  Widget _mapBtn() => OutlinedButton.icon(
        onPressed: () => openTransit(context, widget.c, widget.to, fromHere: widget.fromHere, reverse: widget.reverse),
        icon: const Icon(Icons.map_outlined, size: 17, color: kInk),
        label: const Text('지도 앱에서 보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
        style: OutlinedButton.styleFrom(side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
      );

  @override
  Widget build(BuildContext context) {
    final rs = routes;
    Widget body;
    if (fail != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(fail!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: kSub, height: 1.5)),
            const SizedBox(height: 16),
            _mapBtn(),
          ]),
        ),
      );
    } else if (rs == null) {
      body = const Center(child: CircularProgressIndicator(color: kBlue, strokeWidth: 2));
    } else {
      final kinds = [rs.length, rs.where((r) => _kind(r) == 1).length, rs.where((r) => _kind(r) == 2).length];
      final shown = [for (final r in rs) if (tab == 0 || _kind(r) == tab) r];
      final fastest = rs.isEmpty ? 1 << 30 : rs.map((r) => r.secs).reduce(math.min);
      final showWalk = walkSecs > 0 && (rs.isEmpty || walkSecs <= _walkTopSecs || walkSecs <= fastest);
      final walkFaster = rs.isNotEmpty && walkSecs <= fastest;
      body = ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 30), children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 출발 → 도착
        Text('$sName → $dName', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kSub, height: 1.35)),
        const SizedBox(height: 10),
        if (rs.isNotEmpty) Row(children: [
          for (final (i, t) in ['전체', '버스', '지하철'].indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            _pill('$t ${kinds[i]}', tab == i, () => setState(() => tab = i)),
          ],
          const Spacer(),
          Text('${_hm(at)} 출발', style: const TextStyle(fontSize: 11.5, color: kSub)),
        ]),
        if (rs.isNotEmpty) const SizedBox(height: 6),
        if (rs.isNotEmpty) Row(children: [
          const Icon(Icons.refresh_rounded, size: 14, color: kMute),
          const SizedBox(width: 4),
          Text(liveAt == null ? '버스 도착 시간 불러오는 중' : '버스 도착 ${_hm(liveAt!)}:${liveAt!.second.toString().padLeft(2, '0')} 기준 · 30초마다 새로', style: const TextStyle(fontSize: 11, color: kSub)),
        ]),
        const SizedBox(height: 4),
        ])),
        if (showWalk) ...[_gap(), _walkCard(rs.isEmpty, walkFaster)],
        if (rs.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(kPad, 6, kPad, 0),
            child: Text('걸어갈 만한 가까운 거리라 대중교통은 찾지 않았어요.', style: TextStyle(fontSize: 12, color: kSub, height: 1.4)),
          ),
        if (shown.isEmpty && rs.isNotEmpty) const Padding(padding: EdgeInsets.all(30), child: Text('이 종류의 경로는 없어요', textAlign: TextAlign.center, style: TextStyle(color: kMute))),
        for (final r in shown.take(6)) ...[_gap(), _card(r)],
        _gap(),
        const SizedBox(height: 16),
        Center(child: _mapBtn()),
        const SizedBox(height: 10),
        if (rs.isNotEmpty) const Text('경로: 카카오맵 · 실시간 도착: 국토교통부 버스 정보', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: kSub)),
      ]);
    }
    return DetailPage(title: widget.reverse ? '집으로 가는 길' : '대중교통 길찾기', body: body);
  }

  static int _kind(_Route r) {
    final b = r.steps.any((s) => s.type == 'BUS'), m = r.steps.any((s) => s.type == 'SUBWAY');
    return b && m ? 3 : (m ? 2 : 1);
  }

  Widget _pill(String t, bool on, VoidCallback f) => Material(
        color: on ? kInk : const Color(0xFFF3F5F4),
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? Colors.white : kInk)),
          ),
        ),
      );

  static const _bus = Color(0xFF2DB86A), _sub = kSubwayCol, _walk = Color(0xFFE3E7E5);

  Color _col(_Step s) {
    if (s.type == 'SUBWAY') return _sub;
    if (s.type != 'BUS') return _walk;
    final t = s.vehicles.isEmpty ? '' : s.vehicles.first.$1;
    // 12-14 대표님: 버스는 한 색으로 묶지 말고 종류별 색 그대로(광역·직행 빨강, 간선 파랑, 나머지 초록)
    if (t.contains('광역') || t.contains('직행')) return const Color(0xFFE5483D);
    if (t.contains('간선')) return const Color(0xFF3D6FD8);
    return _bus;
  }

  // 12-13 대표님(네이버 지도 화면을 보고 「이 방식으로」): 숫자만 굵게 「1시간 26분」, 아래 한 줄 「오후 11:11 - 오전 12:37 · 2,050원」,
  // 회색 바탕 막대 안에 걷기는 회색 글 · 탈것은 색 칸 + 앞에 노선 표시, 아래는 왼쪽 세로줄로 이은 타는 곳 목록 → 마지막 내리는 곳, 맨 아래 「경로 안내」
  Widget _card(_Route r) {
    final mins = (r.secs / 60).round();
    final end = at.add(Duration(seconds: r.secs));
    final rides = r.steps.where((s) => s.type != 'WALKING').toList();
    final fare = r.fare > 0 ? ' · ${r.fare.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원' : '';
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => _RouteDetail(r: r, at: at, sName: sName, dName: dName, near: _near, c: widget.c, to: widget.to, fromHere: widget.fromHere, reverse: widget.reverse)));
    const big = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5, height: 1.1);
    const unit = TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: kInk, height: 1.1);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(children: [
            if (mins >= 60) ...[TextSpan(text: '${mins ~/ 60}', style: big), const TextSpan(text: '시간 ', style: unit)],
            if (mins < 60 || mins % 60 > 0) ...[TextSpan(text: '${mins % 60}', style: big), const TextSpan(text: '분', style: unit)],
          ])),
          const SizedBox(height: 4),
          Text('${_hm(at)} - ${_hm(end)}$fare', style: const TextStyle(fontSize: 12, color: kSub)),
          const SizedBox(height: 12),
          _Bar(steps: r.steps, col: _col, chip: _chip),
          const SizedBox(height: 14),
          // 타는 곳 — 왼쪽 세로줄로 이어서, 끝은 내리는 곳
          for (final (i, s) in rides.indexed) _rideRow(s),
          if (rides.isNotEmpty && rides.last.stops.isNotEmpty)
            Row(children: [
              SizedBox(width: 24, child: Center(child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFB5BCB8), shape: BoxShape.circle)))),
              const SizedBox(width: 10),
              Text(_stn(rides.last, rides.last.stops.last), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: kInk)),
            ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: open,
              icon: const Icon(Icons.navigation_rounded, size: 17, color: kInk),
              label: Text(r.steps.any((x) => x.type == 'BUS') ? '경로 안내 · 버스 위치' : '경로 안내', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFDDE2DF)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // 「걸어서」 카드 — 대중교통 카드와 같은 숫자 크기, 아래 「걸어서 길안내」(지도 앱 도보)
  Widget _walkCard(bool only, bool faster) {
    final mins = math.max(1, (walkSecs / 60).round());
    final end = at.add(Duration(seconds: walkSecs));
    final dist = walkM < 1000 ? '약 ${(walkM / 10).round() * 10}m' : '약 ${(walkM / 1000).toStringAsFixed(1)}km';
    const big = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5, height: 1.1);
    const unit = TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: kInk, height: 1.1);
    final d = _dest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Icon(Icons.directions_walk_rounded, size: 22, color: kInk),
          const SizedBox(width: 4),
          const Text('걸어서 ', style: unit),
          Text('$mins', style: big),
          const Text('분', style: unit),
          if (faster || only) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFEAF6EF), borderRadius: BorderRadius.circular(99)),
              child: Text(only ? '가까워요' : '걷는 게 더 빨라요', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kBlue)),
            ),
          ],
        ]),
        const SizedBox(height: 4),
        Text('${_hm(at)} - ${_hm(end)} · $dist', style: const TextStyle(fontSize: 12, color: kSub)),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: d == null ? null : () => startNav(context, name: dName, lat: d.latitude, lng: d.longitude, walk: true),
            icon: const Icon(Icons.navigation_rounded, size: 17, color: kInk),
            label: const Text('걸어서 길안내', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFFDDE2DF)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
          ),
        ),
      ]),
    );
  }

  // 노선 표시: 지하철은 동그라미 안 노선 번호(「1」), 버스는 버스 그림 — 막대·목록 같은 모양
  Widget _chip(_Step s, {double size = 18, bool onColor = false}) {
    final c = _col(s);
    final bg = onColor ? Colors.white : Colors.white;
    if (s.type == 'SUBWAY') {
      final n = s.vehicles.isEmpty ? s.line : s.vehicles.first.$2;
      final m = RegExp(r'(\d+)호선').firstMatch(n);
      final t = m != null ? m.group(1)! : (n.isEmpty ? '' : n.characters.first);
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: c, width: 1.4)),
        child: Text(t, style: TextStyle(fontSize: size * 0.58, fontWeight: FontWeight.w800, color: c, height: 1)),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.3), border: Border.all(color: c, width: 1.4)),
      child: Icon(Icons.directions_bus_rounded, size: size * 0.68, color: c),
    );
  }

  Widget _rideRow(_Step s) {
    final sub = s.type == 'SUBWAY';
    final c = _col(s);
    final st = sub ? null : _match(s.stops.isEmpty ? '' : s.stops.first, s.from);
    final lineName = s.vehicles.isEmpty ? s.line : s.vehicles.first.$2;
    final dir = s.stops.length > 1 ? '${s.stops[1]} 방면' : '';
    // 지금 오는 버스 (번호마다 첫 차)
    final live = [
      if (!sub)
        for (final v in s.vehicles.take(3))
          if (_liveText(s, v.$2).isNotEmpty) '${v.$2} ${_liveText(s, v.$2)}'
    ];
    final nos = [for (final v in s.vehicles) v.$2];
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 24,
          child: Column(children: [
            const SizedBox(height: 1),
            _chip(s, size: 20),
            Expanded(child: Container(width: 1.5, color: const Color(0xFFDDE2DF))),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: s.stops.isEmpty ? '' : _stn(s, s.stops.first), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: kInk)),
                TextSpan(text: '  ${sub ? lineName : (st?.no ?? '')}', style: const TextStyle(fontSize: 11, color: kSub)),
              ])),
              const SizedBox(height: 5),
              if (!sub && nos.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    if (s.vehicles.first.$1.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
                        child: Text(_short(s.vehicles.first.$1), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(child: Text(nos.take(2).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: kInk))),
                    if (nos.length > 2) Text('  외 ${nos.length - 2}대', style: const TextStyle(fontSize: 11.5, color: kSub)),
                  ]),
                ),
              // 어느 쪽에서 타는지(방면) + 지금 오는 시간 (빨강)
              Text.rich(TextSpan(children: [
                if (dir.isNotEmpty) TextSpan(text: dir, style: const TextStyle(fontSize: 12, color: kSub)),
                for (final (k, l) in live.indexed) TextSpan(text: '${k == 0 && dir.isNotEmpty ? '  ' : (k > 0 ? ' · ' : '')}$l', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFFE5332A))),
              ])),
            ]),
          ),
        ),
      ]),
    );
  }

  // 경로 사이 — 다른 화면과 같은 종이 그림자 띠(SectionBand, 12-13 대표님: 여기만 가늘고 깊이감이 없었음)
  Widget _gap() => const Padding(padding: EdgeInsets.symmetric(horizontal: kPad), child: SectionBand(gap: 0));

  // 「정류장 38713 · 다음 송도달빛축제공원역 방면」
  String _where(_Step s) {
    if (s.type != 'BUS' || s.stops.isEmpty) return '';
    final st = _match(s.stops.first, s.from);
    final no = st == null || st.no.isEmpty ? '' : '정류장 번호 ${st.no}';
    final next = s.stops.length > 1 ? '다음 ${s.stops[1]} 방면' : '';
    return [no, next].where((x) => x.isNotEmpty).join(' · ');
  }

  String _liveText(_Step s, String no) {
    if (s.stops.isEmpty) return '';
    final st = _match(s.stops.first, s.from);
    if (st == null) return '';
    final t = live['${st.name}|${_no(no)}'];
    if (t == null) return '';
    return t.isEmpty ? '도착 정보 없음' : t;
  }

  static String _short(String t) {
    for (final k in ['광역', '직행', '간선', '지선', '순환', '마을', '급행', '좌석', '공항', '심야']) {
      if (t.contains(k)) return k;
    }
    return t.length > 4 ? t.substring(0, 4) : t;
  }
}



// ---- 시간 막대 (12-13 대표님: 네이버 방식) ----
// 회색 바탕 띠(높이 24) 위에: 걷기는 칠하지 않고 회색 「14분」, 탈것은 색 칸 + 왼쪽 흰 노선 표시 + 흰 「56분」
// 탈것 칸은 표시+글이 들어갈 만큼(최소 46)은 늘 확보하고, 남는 폭을 걷기들이 시간 비율로 나눠 가짐
class _Bar extends StatelessWidget {
  final List<_Step> steps;
  final Color Function(_Step) col;
  final Widget Function(_Step, {double size, bool onColor}) chip;
  const _Bar({required this.steps, required this.col, required this.chip});

  static const _h = 22.0;

  @override
  Widget build(BuildContext context) {
    final ss = [for (final s in steps) if (s.secs > 0) s];
    if (ss.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final total = ss.fold(0, (a, b) => a + b.secs).toDouble();
      var ws = [for (final s in ss) w * s.secs / total];
      // 탈것 최소 폭 확보 → 모자란 만큼 걷기에서 덜어 냄(걷기도 최소 22)
      for (var round = 0; round < 3; round++) {
        var need = 0.0;
        for (var i = 0; i < ss.length; i++) {
          final min = ss[i].type == 'WALKING' ? 22.0 : 46.0;
          if (ws[i] < min) {
            need += min - ws[i];
            ws[i] = min;
          }
        }
        if (need <= 0) break;
        final give = [for (var i = 0; i < ss.length; i++) math.max(0.0, ws[i] - (ss[i].type == 'WALKING' ? 22.0 : 46.0))];
        final pool = give.fold(0.0, (a, b) => a + b);
        if (pool <= 0) break;
        ws = [for (var i = 0; i < ss.length; i++) ws[i] - need * give[i] / pool];
      }
      final k = w / ws.fold(0.0, (a, b) => a + b);
      ws = [for (final x in ws) x * k];
      return Container(
        height: _h,
        decoration: BoxDecoration(color: const Color(0xFFF0F2F1), borderRadius: BorderRadius.circular(_h / 2)),
        child: Row(children: [
          for (var i = 0; i < ss.length; i++)
            SizedBox(
              width: ws[i],
              height: _h,
              child: ss[i].type == 'WALKING'
                  ? Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('${(ss[i].secs / 60).round()}분', style: const TextStyle(fontSize: 10, color: kSub))))
                  : Container(
                      decoration: BoxDecoration(color: col(ss[i]), borderRadius: BorderRadius.circular(_h / 2)),
                      padding: const EdgeInsets.only(left: 3, right: 8),
                      child: Row(children: [
                        chip(ss[i], size: 16, onColor: true),
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${(ss[i].secs / 60).round()}분', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.white)),
                            ),
                          ),
                        ),
                      ]),
                    ),
            ),
        ]),
      );
    });
  }
}

// 지하철 그림 (12-13 대표님: 버스와 구분이 안 됨 — 지붕 위 집전기(뿔)와 앞으로 길게 나온 레일)
class TrainMark extends StatelessWidget {
  final double size;
  final Color color;
  const TrainMark({super.key, required this.size, required this.color});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _TrainPainter(color));
}

class _TrainPainter extends CustomPainter {
  final Color c;
  _TrainPainter(this.c);
  @override
  void paint(Canvas cv, Size sz) {
    final u = sz.width / 24; // 24칸 기준
    final line = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = c;
    // 집전기: 지붕 위 마름모 뿔
    cv.drawPath(
        ui.Path()
          ..moveTo(9 * u, 4.2 * u)
          ..lineTo(12 * u, 1.2 * u)
          ..lineTo(15 * u, 4.2 * u),
        line);
    // 몸통
    cv.drawRRect(RRect.fromLTRBR(5 * u, 4.5 * u, 19 * u, 17.5 * u, Radius.circular(3.2 * u)), fill);
    // 앞 유리 (구멍처럼 비움 — 바탕색 대신 투명으로 빼기)
    final clear = Paint()..blendMode = BlendMode.clear;
    cv.saveLayer(Offset.zero & sz, Paint());
    cv.drawRRect(RRect.fromLTRBR(5 * u, 4.5 * u, 19 * u, 17.5 * u, Radius.circular(3.2 * u)), fill);
    cv.drawRRect(RRect.fromLTRBR(7.3 * u, 6.8 * u, 16.7 * u, 11 * u, Radius.circular(1.2 * u)), clear);
    cv.drawCircle(Offset(8.6 * u, 14.4 * u), 1.2 * u, clear);
    cv.drawCircle(Offset(15.4 * u, 14.4 * u), 1.2 * u, clear);
    cv.restore();
    // 레일: 앞으로 벌어지며 길게 + 침목
    cv.drawLine(Offset(8.5 * u, 18.5 * u), Offset(5 * u, 23 * u), line);
    cv.drawLine(Offset(15.5 * u, 18.5 * u), Offset(19 * u, 23 * u), line);
    final thin = Paint()
      ..color = c
      ..strokeWidth = 1.3 * u
      ..strokeCap = StrokeCap.round;
    cv.drawLine(Offset(7.3 * u, 20.6 * u), Offset(16.7 * u, 20.6 * u), thin);
  }

  @override
  bool shouldRepaint(_TrainPainter o) => o.c != c;
}
