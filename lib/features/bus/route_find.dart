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
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'go_page.dart';
import 'route_page.dart' show BusRoutePage;
import '../../core/dnmap.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _live());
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
      final arr = await arrivals(e.key);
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
      body = ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 30), children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 출발 → 도착
        Text('$sName → $dName', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kSub, height: 1.35)),
        const SizedBox(height: 10),
        Row(children: [
          for (final (i, t) in ['전체', '버스', '지하철'].indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            _pill('$t ${kinds[i]}', tab == i, () => setState(() => tab = i)),
          ],
          const Spacer(),
          Text('${_hm(at)} 출발', style: const TextStyle(fontSize: 11.5, color: kSub)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          const Icon(Icons.refresh_rounded, size: 14, color: kMute),
          const SizedBox(width: 4),
          Text(liveAt == null ? '버스 도착 시간 불러오는 중' : '버스 도착 ${_hm(liveAt!)}:${liveAt!.second.toString().padLeft(2, '0')} 기준 · 30초마다 새로', style: const TextStyle(fontSize: 11, color: kSub)),
        ]),
        const SizedBox(height: 4),
        ])),
        if (shown.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Text('이 종류의 경로는 없어요', textAlign: TextAlign.center, style: TextStyle(color: kMute))),
        for (final r in shown.take(6)) ...[_gap(), _card(r)],
        _gap(),
        const SizedBox(height: 16),
        Center(child: _mapBtn()),
        const SizedBox(height: 10),
        const Text('경로: 카카오맵 · 실시간 도착: 국토교통부 버스 정보', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: kSub)),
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

  static const _bus = Color(0xFF2DB86A), _sub = Color(0xFF3D6FD8), _walk = Color(0xFFE3E7E5);

  Color _col(_Step s) {
    if (s.type == 'SUBWAY') return _sub;
    if (s.type != 'BUS') return _walk;
    final t = s.vehicles.isEmpty ? '' : s.vehicles.first.$1;
    if (t.contains('광역') || t.contains('직행')) return const Color(0xFFE5483D);
    if (t.contains('간선')) return const Color(0xFF3D6FD8);
    return _bus;
  }

  // 12-13 대표님: 상자·안쪽 여백 없이(내용 많은 곳은 상자가 자리만 먹음) 경로 사이를 옅은 그림자 띠로 나눔,
  // 소요 시간은 조금 작게(80%)·「총」 빼고 「소요」, 시간·요금·환승·걷기는 한 줄로 가지런히,
  // 시간 막대는 얇은 선(6) + 글은 선 위로(짧은 구간 글이 안 보이던 것), 타는 곳 사이엔 세로줄
  Widget _card(_Route r) {
    final mins = (r.secs / 60).round();
    final end = at.add(Duration(seconds: r.secs));
    final rides = r.steps.where((s) => s.type != 'WALKING').toList();
    final walk = r.steps.where((s) => s.type == 'WALKING').fold(0, (a, b) => a + b.secs);
    final fare = r.fare > 0 ? '${r.fare.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원' : '';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _RouteDetail(r: r, at: at, sName: sName, dName: dName, near: _near, c: widget.c, to: widget.to, fromHere: widget.fromHere, reverse: widget.reverse))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 16, kPad, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(mins >= 60 ? '${mins ~/ 60}시간 ${mins % 60}분' : '$mins분', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
            const SizedBox(width: 3),
            const Text('소요', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kSub)),
            const Spacer(),
            if (fare.isNotEmpty) Text(fare, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
          ]),
          const SizedBox(height: 3),
          Text(
            '${_hm(at)} → ${_hm(end)}  ·  환승 ${r.transfers}회  ·  걷기 ${(walk / 60).round()}분',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: kSub),
          ),
          const SizedBox(height: 10),
          _TimeBar(steps: r.steps, col: _col, label: _barLabel),
          const SizedBox(height: 12),
          // 타는 곳마다 — 왼쪽 그림 사이를 세로줄로 이어 아래로 이어지는 느낌
          for (final (i, s) in rides.indexed)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 22,
                  child: Column(children: [
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(color: _col(s), borderRadius: BorderRadius.circular(5)),
                      child: s.type == 'SUBWAY' ? TrainMark(size: 15, color: Colors.white) : Icon(Icons.directions_bus_rounded, size: 15, color: Colors.white),
                    ),
                    if (i < rides.length - 1)
                      Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: const Color(0xFFD5DBD8))),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < rides.length - 1 ? 12 : 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.stops.isEmpty ? '' : '${_stn(s, s.stops.first)} 승차', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                      // 12-13 대표님: 후문이 길 양쪽에 둘 — 어느 쪽인지 정류장 번호와 다음 정류장(방면)
                      if (_where(s).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(_where(s), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFA0670A))),
                        ),
                      const SizedBox(height: 3),
                      for (final v in s.vehicles.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(children: [
                            if (v.$1.isNotEmpty && s.type == 'BUS') ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(border: Border.all(color: _col(s)), borderRadius: BorderRadius.circular(3)),
                                child: Text(_short(v.$1), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _col(s))),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(v.$2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: s.type == 'SUBWAY' ? _col(s) : kInk)),
                            const SizedBox(width: 8),
                            if (s.type == 'BUS')
                              Flexible(
                                child: Text(
                                  _liveText(s, v.$2),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFE5483D)),
                                ),
                              ),
                          ]),
                        ),
                      if (s.stops.length > 1)
                        Text('${s.stops.length - 1}${s.type == 'SUBWAY' ? '개 역' : '정거장'} · ${_stn(s, s.stops.last)} 하차', style: const TextStyle(fontSize: 11.5, color: kSub)),
                    ]),
                  ),
                ),
              ]),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(r.steps.any((x) => x.type == 'BUS') ? '자세히 · 버스 위치' : '자세히', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kBlue)),
              const Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
            ]),
          ),
        ]),
      ),
    );
  }

  // 막대 위 글: 걷기는 「걷기 15분」, 탈것은 「인천1호선 57분」「82 8분」
  String _barLabel(_Step s, bool short) {
    final m = '${(s.secs / 60).round()}분';
    if (s.type == 'WALKING') return short ? m : '걷기 $m';
    final n = s.vehicles.isEmpty ? s.line : (s.type == 'SUBWAY' ? s.vehicles.first.$2 : _no(s.vehicles.first.$2));
    return short || n.isEmpty ? m : '$n $m';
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



// ---- 시간 막대 (12-13 대표님) ----
// 얇은 선(6)을 시간 비율로 이어 그리고, 글은 선 위에 — 구간 시작에 맞추되 앞 글과 겹치면 뒤로 밀고,
// 그래도 자리가 없으면 짧게(「3분」), 그것도 안 되면 둘째 줄로. 탈것 글은 늘 보이게, 걷기는 자리 없으면 생략
class _TimeBar extends StatelessWidget {
  final List<_Step> steps;
  final Color Function(_Step) col;
  final String Function(_Step, bool short) label;
  const _TimeBar({required this.steps, required this.col, required this.label});

  static const _gap = 2.0, _h = 6.0;

  @override
  Widget build(BuildContext context) {
    final ss = [for (final s in steps) if (s.secs > 0) s];
    if (ss.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final total = ss.fold(0, (a, b) => a + b.secs).toDouble();
      // 아주 짧은 구간도 6 은 보이게
      final raw = [for (final s in ss) math.max(_h, (w - _gap * (ss.length - 1)) * s.secs / total)];
      final k = (w - _gap * (ss.length - 1)) / raw.fold(0.0, (a, b) => a + b);
      final widths = [for (final x in raw) x * k];
      final xs = <double>[];
      var x = 0.0;
      for (final ww in widths) {
        xs.add(x);
        x += ww + _gap;
      }
      // 글 자리 정하기
      TextStyle st(_Step s) => TextStyle(fontSize: 11, fontWeight: s.type == 'WALKING' ? FontWeight.w600 : FontWeight.w800, color: s.type == 'WALKING' ? kSub : col(s), letterSpacing: -0.2);
      double tw(String t, TextStyle style) {
        final p = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
        return p.width;
      }

      final rowEnd = [-1e9, -1e9];
      final labels = <(double, int, String, TextStyle)>[]; // x, 줄, 글, 모양
      for (var i = 0; i < ss.length; i++) {
        final s = ss[i];
        final style = st(s);
        final ride = s.type != 'WALKING';
        var placed = false;
        for (final short in [false, true]) {
          final t = label(s, short);
          final lw = tw(t, style);
          for (var row = 0; row < (ride ? 2 : 1); row++) {
            var lx = math.max(xs[i], rowEnd[row] + 6);
            if (lx + lw > w) lx = w - lw;
            if (lx < rowEnd[row] + 6 || lx > xs[i] + widths[i] + 24) continue; // 자기 구간에서 너무 멀면 안 됨
            labels.add((lx, row, t, style));
            rowEnd[row] = lx + lw;
            placed = true;
            break;
          }
          if (placed) break;
        }
      }
      final rows = labels.any((l) => l.$2 == 1) ? 2 : 1;
      const lh = 15.0;
      return SizedBox(
        height: lh * rows + 4 + _h,
        child: Stack(clipBehavior: Clip.none, children: [
          for (final l in labels)
            Positioned(left: l.$1, top: l.$2 * lh, child: Text(l.$3, maxLines: 1, style: l.$4)),
          for (var i = 0; i < ss.length; i++)
            Positioned(
              left: xs[i],
              top: lh * rows + 4,
              width: widths[i],
              height: _h,
              child: Container(decoration: BoxDecoration(color: ss[i].type == 'WALKING' ? const Color(0xFFD9DEDB) : col(ss[i]), borderRadius: BorderRadius.circular(_h / 2))),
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
