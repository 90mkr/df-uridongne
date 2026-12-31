// 길찾기 경로 상세 (12-13 대표님: 경로를 누르면 버스가 딱딱딱 다가오는 그림이 바로 나와야)
// 맨 위 한 줄 요약(어디서 · 몇 번 · 어디서 내림) → 단계(걷기 · 승차 · 하차)를 위에서 아래로
// 버스 구간마다 「다가오는 버스」 띠: 내 정류장 앞 다섯 정거장 위로 지금 달리는 버스가 30초마다 미끄러져 옴
part of 'route_find.dart';

class _RouteDetail extends StatefulWidget {
  final _Route r;
  final DateTime at;
  final String sName, dName;
  final List<Stop> near;
  final Complex c;
  final GoPlace to;
  final bool fromHere, reverse;
  const _RouteDetail({required this.r, required this.at, required this.sName, required this.dName, required this.near, required this.c, required this.to, required this.fromHere, required this.reverse});
  @override
  State<_RouteDetail> createState() => _RouteDetailState();
}

class _RouteDetailState extends State<_RouteDetail> {
  final Map<int, Stop?> _stop = {}; // 단계 번호 → 실제 정류장 (못 찾으면 null)
  final _map = DnMapCtl();
  bool _big = false; // 지도 크게

  List<LatLng> get _all => [for (final s in widget.r.steps) ...s.pts];

  void _fitAll() {
    final a = _all;
    if (a.length >= 2) _map.fit(a, const EdgeInsets.fromLTRB(40, 40, 40, 40));
  }

  // 단계를 누르면 지도가 그 구간으로
  void _focus(_Step s) {
    if (s.pts.length >= 2) {
      _map.fit(s.pts, const EdgeInsets.all(50), maxZoom: 17);
    } else if (s.pts.isNotEmpty) {
      _map.move(s.pts.first, 16);
    }
  }

  Widget _routeMap() {
    final r = widget.r;
    final all = _all;
    if (all.length < 2) return const SizedBox.shrink();
    final lines = <DnLine>[
      for (final s in r.steps)
        if (s.pts.length >= 2) DnLine(s.pts, color: s.type == 'WALKING' ? const Color(0xFF9AA5A0) : _col(s), width: s.type == 'WALKING' ? 3 : 6),
    ];
    final marks = <DnMark>[
      DnMark(id: 'rs', pos: all.first, key: 'rs', size: const Size(18, 18), center: true, z: 5, child: _dot(kInk)),
      DnMark(id: 're', pos: all.last, key: 're', size: const Size(30, 34), z: 6, child: const Icon(Icons.place_rounded, size: 32, color: Color(0xFFE5483D))),
      for (final (i, s) in r.steps.indexed)
        if (s.type != 'WALKING' && s.pts.isNotEmpty)
          DnMark(
            id: 'b$i',
            pos: s.pts.first,
            key: 'b$i',
            size: const Size(110, 30),
            z: 4,
            child: _boardTag(s),
          ),
    ];
    return Container(
      height: _big ? 420 : 210,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(
          child: DnMap(
            center: all[all.length ~/ 2],
            zoom: 13,
            ctl: _map,
            lines: lines,
            marks: marks,
            showComplex: false,
            onReady: _fitAll,
          ),
        ),
        // 크게·작게 / 전체 경로
        Positioned(
          left: 10,
          top: 10,
          child: Row(children: [
            _mapBtn(_big ? '작게' : '크게', _big ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded, () {
              setState(() => _big = !_big);
              Future.delayed(const Duration(milliseconds: 250), _fitAll);
            }),
            const SizedBox(width: 6),
            _mapBtn('전체 경로', Icons.route_rounded, _fitAll),
          ]),
        ),
      ]),
    );
  }

  Widget _dot(Color c) => Container(decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: c, width: 4)));

  Widget _boardTag(_Step s) {
    final col = _col(s);
    final sub = s.type == 'SUBWAY';
    final t = s.vehicles.isEmpty ? s.line : (sub ? s.vehicles.first.$2 : '${_no(s.vehicles.first.$2)}번');
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3)]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          sub ? TrainMark(size: 12, color: Colors.white) : Icon(Icons.directions_bus_rounded, size: 12, color: Colors.white),
          const SizedBox(width: 3),
          Flexible(child: Text('$t 승차', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white))),
        ]),
      ),
    );
  }

  Widget _mapBtn(String t, IconData ic, VoidCallback f) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDDE3E0))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(ic, size: 14, color: kInk),
              const SizedBox(width: 3),
              Text(t, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kInk)),
            ]),
          ),
        ),
      );

  @override
  void initState() {
    super.initState();
    _findStops();
    Future.delayed(const Duration(milliseconds: 700), _fitAll);
    Future.delayed(const Duration(milliseconds: 1600), _fitAll);
  }

  // 버스 구간마다 타는 정류장 찾기 — 처음 구간은 출발 둘레 목록, 갈아타는 곳은 그 자리 둘레를 새로 받음
  Future<void> _findStops() async {
    for (final (i, s) in widget.r.steps.indexed) {
      if (s.type != 'BUS' || s.stops.isEmpty) continue;
      var st = matchStop(widget.near, s.stops.first, s.from);
      if (st == null && s.from != null) {
        try {
          final near = await stopsNear(Complex(id: 'route_x$i', name: s.stops.first, addr: '', areaId: widget.c.areaId, lat: s.from!.latitude, lng: s.from!.longitude));
          st = matchStop(near, s.stops.first, s.from);
        } catch (_) {}
      }
      _stop[i] = st;
      if (mounted) setState(() {});
    }
  }

  String _summary() {
    final rides = widget.r.steps.where((s) => s.type != 'WALKING' && s.stops.isNotEmpty).toList();
    if (rides.isEmpty) return '걸어서 가요';
    final f = rides.first;
    final what = f.vehicles.isEmpty ? '' : (f.type == 'SUBWAY' ? f.vehicles.first.$2 : '${f.vehicles.map((v) => v.$2).take(2).join('·')}번');
    final more = rides.length > 1 ? ' · ${rides.length - 1}번 갈아타기' : '';
    return '${f.stops.first}에서 $what 타고 → ${rides.last.stops.last} 하차$more';
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final mins = (r.secs / 60).round();
    final end = widget.at.add(Duration(seconds: r.secs));
    final steps = [for (final (i, s) in r.steps.indexed) if (s.secs > 0 || s.type != 'WALKING') (i, s)];
    return DetailPage(
      title: '경로 자세히',
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 30), children: [
        // 한 줄 요약 — 지도 앱을 처음 쓰는 사람도 이것만 보면 되게
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_summary(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.4)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Padding(padding: EdgeInsets.only(bottom: 2), child: Text('총 ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kSub))),
              Text(mins >= 60 ? '${mins ~/ 60}시간 ${mins % 60}분' : '$mins분', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1, letterSpacing: -0.6)),
              const Padding(padding: EdgeInsets.only(bottom: 2, left: 2), child: Text('걸려요', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kSub))),
              const SizedBox(width: 10),
              Expanded(child: Text('${_hm(widget.at)} 출발 → ${_hm(end)} 도착', style: const TextStyle(fontSize: 12, color: kSub))),
            ]),
          ]),
        ),
        // 12-24 대표님: 카카오처럼 지금 역·남은 시간을 알림으로
        if (kRideGuide && r.steps.any(_ridable)) ...[
          const SizedBox(height: 10),
          RideStartBtn(specs: _rideSpecs, walkSecs: r.steps.takeWhile((s) => !_ridable(s)).fold<int>(0, (a, s) => a + s.secs)),
        ],
        const SizedBox(height: 14),
        // 12-13 대표님: 지도 앱으로 넘기지 말고 앱 안 지도에 경로 선 · 타는 곳 (단계를 누르면 그 구간으로)
        _routeMap(),
        // 단계
        _node(Icons.trip_origin_rounded, kInk, widget.sName, '출발'),
        for (final (i, s) in steps) _step(i, s),
        _node(Icons.place_rounded, const Color(0xFFE5483D), widget.dName, '도착'),
        const SizedBox(height: 18),
        Center(
          child: OutlinedButton.icon(
            onPressed: () => openTransit(context, widget.c, widget.to, fromHere: widget.fromHere, reverse: widget.reverse),
            icon: const Icon(Icons.map_outlined, size: 17, color: kInk),
            label: const Text('다른 지도 앱으로 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kSub)),
            style: OutlinedButton.styleFrom(side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
          ),
        ),
        const SizedBox(height: 10),
        const Text('경로: 카카오맵 · 버스 위치·도착: 국토교통부·지자체 버스 정보\n실시간 정보가 없는 지역은 경로만 보여요', textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, color: kMute, height: 1.5)),
      ]),
    );
  }

  static bool _ridable(_Step s) => s.type == 'SUBWAY' && s.stops.length >= 2 && s.from != null;

  // 첫 지하철부터 이어 타는 지하철 구간들 (중간에 버스가 끼면 그 앞까지)
  Future<List<RideSpec>> _rideSpecs() async {
    final out = <RideSpec>[];
    var gap = 0;
    for (final s in widget.r.steps) {
      if (_ridable(s)) {
        final line = s.vehicles.isNotEmpty ? s.vehicles.first.$2 : s.line;
        var st = s.stops;
        // 가운데 역 없이 타는 역·내리는 역만 온 경우 우리 노선 자료로 채움
        if (st.length == 2 && s.secs > 4 * 60) {
          final f = await fillStops(s.from!, line, st.first, st.last);
          if (f.length > 2) st = f;
        }
        final each = s.secs / 60 / (st.length - 1);
        out.add(RideSpec(line: line, color: lineColor(rideLineName(line)).toARGB32(), pos: s.from!, stops: st, est: List.filled(st.length - 1, each), gap: math.max(120, gap)));
        gap = 0;
      } else if (s.type == 'BUS') {
        if (out.isNotEmpty) break;
      } else {
        gap += s.secs;
      }
    }
    return out;
  }

  // 출발·도착 점
  Widget _node(IconData ic, Color col, String name, String tag) => Row(children: [
        SizedBox(width: 28, child: Icon(ic, size: 18, color: col)),
        const SizedBox(width: 8),
        Text(tag, style: const TextStyle(fontSize: 11.5, color: kMute, fontWeight: FontWeight.w700)),
        const SizedBox(width: 6),
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3))),
      ]);

  static const _bus = Color(0xFF2DB86A), _sub = kSubwayCol;

  Color _col(_Step s) {
    if (s.type == 'SUBWAY') return _sub;
    final t = s.vehicles.isEmpty ? '' : s.vehicles.first.$1;
    if (t.isEmpty) return _bus;
    // 12-14 대표님: 버스는 한 색으로 묶지 말고 종류별 색 그대로(광역·직행 빨강, 간선 파랑, 나머지 초록)
    if (t.contains('광역') || t.contains('직행')) return const Color(0xFFE5483D);
    if (t.contains('간선')) return const Color(0xFF3D6FD8);
    return _bus;
  }

  // 왼쪽 세로줄(걷기는 점선, 타는 구간은 색 굵은 선) + 오른쪽 내용
  // 12-13 대표님 화면: 글이 서로 포개짐 — 높이를 미리 재는 방식(IntrinsicHeight)이 버스 띠와 안 맞아서, 줄은 내용 뒤 배경으로 그림
  Widget _rail(Color col, bool dotted, Widget child, {VoidCallback? onTap}) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTap,
        child: CustomPaint(
          painter: _RailPainter(col, dotted),
          child: Padding(padding: const EdgeInsets.fromLTRB(36, 10, 0, 10), child: child),
        ),
      );

  Widget _step(int i, _Step s) {
    if (s.type == 'WALKING') {
      final m = (s.secs / 60).round();
      return _rail(const Color(0xFFBFC7C3), true, onTap: () => _focus(s), Row(children: [
        const Icon(Icons.directions_walk_rounded, size: 16, color: kSub),
        const SizedBox(width: 4),
        Text('걷기 ${m < 1 ? 1 : m}분${s.meters > 0 ? ' · ${s.meters}m' : ''}', style: const TextStyle(fontSize: 12.5, color: kSub, fontWeight: FontWeight.w600)),
      ]));
    }
    final col = _col(s);
    final sub = s.type == 'SUBWAY';
    final st = _stop[i];
    final name = s.vehicles.isEmpty ? s.line : s.vehicles.first.$2;
    return _rail(col, false, onTap: () => _focus(s), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // 타는 곳
      Row(children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5)),
          child: sub ? TrainMark(size: 15, color: Colors.white) : Icon(Icons.directions_bus_rounded, size: 15, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(s.stops.isEmpty ? '' : '${s.stops.first}${sub && !s.stops.first.endsWith('역') ? '역' : ''} 승차', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.3))),
      ]),
      const SizedBox(height: 5),
      // 길 양쪽 같은 이름 정류장 / 지하철 방면 — 어느 쪽에서 타는지
      Wrap(spacing: 6, runSpacing: 4, children: [
        if (!sub && st != null && st.no.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 1), child: StopNoTag(st.no, size: 12)), // 12-15: 버스 화면과 같은 테두리 꼬리표
        if (s.stops.length > 1) _tag('다음 ${s.stops[1]} 방면'),
      ]),
      const SizedBox(height: 8),
      // 탈 것
      Wrap(spacing: 10, runSpacing: 4, children: [
        for (final v in s.vehicles.take(4))
          Text(sub ? v.$2 : '${v.$2}번', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: col)),
        if (s.vehicles.isEmpty && name.isNotEmpty) Text(name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: col)),
      ]),
      // 버스가 다가오는 그림 (타는 정류장을 찾았을 때)
      if (!sub && st != null)
        for (final v in s.vehicles.take(2)) Padding(padding: const EdgeInsets.only(top: 10), child: _Approach(stop: st, routeNo: v.$2, col: col)),
      if (!sub && _stop.containsKey(i) && st == null)
        const Padding(padding: EdgeInsets.only(top: 6), child: Text('이 정류장은 실시간 버스 위치가 없어요', style: TextStyle(fontSize: 11.5, color: kMute))),
      const SizedBox(height: 10),
      // 지나는 정류장 (접어 둠) + 내리는 곳
      if (s.stops.length > 2)
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            dense: true,
            visualDensity: VisualDensity.compact,
            title: Text('${s.stops.length - 1}${sub ? '개 역' : '정거장'} 이동 · ${(s.secs / 60).round()}분', style: const TextStyle(fontSize: 12.5, color: kSub, fontWeight: FontWeight.w700)),
            children: [
              for (final n in s.stops.sublist(1, s.stops.length - 1))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Container(width: 5, height: 5, decoration: BoxDecoration(color: col.withValues(alpha: 0.5), shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(n, style: const TextStyle(fontSize: 12, color: kSub))),
                  ]),
                ),
            ],
          ),
        )
      else
        Text('${s.stops.length - 1}${sub ? '개 역' : '정거장'} 이동 · ${(s.secs / 60).round()}분', style: const TextStyle(fontSize: 12.5, color: kSub, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text(s.stops.isEmpty ? '' : '${s.stops.last}${sub && !s.stops.last.endsWith('역') ? '역' : ''} 하차', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
    ]));
  }

  Widget _tag(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFFFF6E0), borderRadius: BorderRadius.circular(4)),
        child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF8A5A00))),
      );
}

class _RailPainter extends CustomPainter {
  final Color col;
  final bool dotted;
  _RailPainter(this.col, this.dotted);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = col
      ..strokeWidth = dotted ? 2 : 4
      ..strokeCap = StrokeCap.round;
    const x = 14.0; // 왼쪽 28칸 가운데
    if (!dotted) {
      c.drawLine(Offset(x, 2), Offset(x, s.height - 2), p);
      return;
    }
    for (var y = 3.0; y < s.height - 2; y += 7) {
      c.drawLine(Offset(x, y), Offset(x, math.min(y + 2, s.height - 2)), p);
    }
  }

  @override
  bool shouldRepaint(_RailPainter o) => o.col != col || o.dotted != dotted;
}

// ---- 다가오는 버스 띠 ----
// 내 정류장 앞 다섯 정거장을 가로로 놓고, 지금 그 구간을 달리는 이 번호 버스를 그 위에 — 30초마다 새 자리로 미끄러짐
class _Approach extends StatefulWidget {
  final Stop stop;
  final String routeNo;
  final Color col;
  const _Approach({required this.stop, required this.routeNo, required this.col});
  @override
  State<_Approach> createState() => _ApproachState();
}

class _ApproachState extends State<_Approach> {
  static const _span = 5; // 앞 몇 정거장까지 보일지
  Arrival? _a; // 이 번호의 가장 먼저 오는 버스
  List<Arrival> _all = [];
  List<RouteStop> _rs = [];
  Set<String> get _rsIds => {for (final r in _rs) r.id};
  List<BusOnRoute> _buses = [];
  int _here = -1;
  bool _done = false;
  // 띠 위 버스까지 남은 정거장 수 (가까운 순) — 도착 정보가 없어도 위치로 알려 줌
  List<int> get _onStrip {
    if (_here < 0) return const [];
    final hereOrd = _rs[_here].ord, fromOrd = _rs[math.max(0, _here - _span)].ord;
    final ids = {for (var k = math.max(0, _here - _span); k <= _here; k++) _rs[k].id};
    return [
      for (final b in _buses)
        if (b.ord >= fromOrd && b.ord < hereOrd && (!_rsIds.contains(b.nodeId) || ids.contains(b.nodeId))) hereOrd - b.ord
    ]..sort();
  }
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (busShown()) _load();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final arr = await arrivalsSteady(widget.stop);
    if (!mounted) return;
    final no = _no(widget.routeNo);
    _all = [for (final a in arr ?? const <Arrival>[]) if (_no(a.routeNo) == no) a]..sort((x, y) => x.secs.compareTo(y.secs));
    final rid = _all.isNotEmpty ? _all.first.routeId : _a?.routeId;
    _a = _all.firstOrNull ?? _a;
    if (rid != null && rid.isNotEmpty) {
      if (_rs.isEmpty) {
        _rs = await routeStops(widget.stop.city, rid);
        _here = _rs.indexWhere((r) => r.id == widget.stop.id);
      }
      final b = await busesOn(widget.stop.city, rid);
      if (b != null) _buses = b;
    }
    _done = true;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.col;
    final a = _all.firstOrNull;
    // 위쪽 글: 몇 분 후 · 몇 정거장 전
    final head = !_done
        ? '버스 위치 불러오는 중'
        : (a == null
            // 12-13 대표님 화면: 「정보가 없어요」인데 띠에 버스가 있음 — 도착 예정 시각만 없고 위치는 있는 것
            ? (_onStrip.isNotEmpty ? '${widget.routeNo}번 ${_onStrip.first}정거장 전 (도착 시각 정보는 아직 없음)' : '지금 다가오는 ${widget.routeNo}번 정보가 없어요') : '${widget.routeNo}번 ${a.soon ? '곧 도착' : '${a.mins}분 후'} · ${a.leftText}${_all.length > 1 ? '  (다음 ${_all[1].mins}분 후)' : ''}');
    // 띠에 놓을 정류장: 내 정류장 앞 _span 개 + 내 정류장
    final here = _here;
    final from = here < 0 ? -1 : math.max(0, here - _span);
    final names = here < 0 ? <String>[] : [for (var k = from; k <= here; k++) _rs[k].name];
    final hereOrd = here < 0 ? -1 : _rs[here].ord;
    final fromOrd = here < 0 ? -1 : _rs[from].ord;
    // 띠 위 버스: ord 가 fromOrd..hereOrd 사이 (ord = 지금 지난 정류장)
    // 12-13 대표님 화면: 「12정거장 전」인데 버스가 「여기서 타요」에 붙어 있음 — 반대 방향(같은 정류장 순번) 버스였음
    final ids = here < 0 ? <String>{} : {for (var k = from; k <= here; k++) _rs[k].id};
    final on = [
      for (final b in _buses)
        if (here >= 0 && b.ord >= fromOrd && b.ord <= hereOrd && (!_rsIds.contains(b.nodeId) || ids.contains(b.nodeId)) && (b.ord < hereOrd || (a != null && a.left <= 1))) b
    ];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: a == null && _a == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusRoutePage(stop: widget.stop, arrival: (a ?? _a)!))),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(head, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: a != null ? const Color(0xFFE5483D) : kSub))),
            if (_a != null) const Text('노선 전체', style: TextStyle(fontSize: 11.5, color: kBlue, fontWeight: FontWeight.w700)),
            if (_a != null) const Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
          ]),
          if (names.length >= 2) ...[
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth;
              final n = names.length - 1;
              double xOf(double k) => 10 + (w - 20) * k / n; // 정류장 k 번째 자리
              return SizedBox(
                height: 58,
                child: Stack(clipBehavior: Clip.none, children: [
                  // 선
                  Positioned(left: 10, right: 10, top: 22, child: Container(height: 3, decoration: BoxDecoration(color: col.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(2)))),
                  // 정류장 점 + 이름
                  for (var k = 0; k <= n; k++) ...[
                    Positioned(
                      left: xOf(k.toDouble()) - (k == n ? 7 : 4),
                      top: k == n ? 16.5 : 19.5,
                      child: Container(
                        width: k == n ? 14 : 8,
                        height: k == n ? 14 : 8,
                        decoration: BoxDecoration(color: k == n ? col : Colors.white, shape: BoxShape.circle, border: Border.all(color: col, width: k == n ? 3 : 1.5)),
                      ),
                    ),
                    Positioned(
                      left: (xOf(k.toDouble()) - 32).clamp(-6.0, w - 58),
                      width: 64,
                      top: 36,
                      child: Text(
                        k == n ? '여기서 타요' : (k == 0 ? names[k] : ''),
                        textAlign: k == n ? TextAlign.right : (k == 0 ? TextAlign.left : TextAlign.center),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, fontWeight: k == n ? FontWeight.w800 : FontWeight.w500, color: k == n ? col : kMute),
                      ),
                    ),
                  ],
                  // 버스 — 지난 정류장과 다음 정류장 사이 반쯤에 둠, 새 자리로 미끄러짐
                  for (final b in on)
                    AnimatedPositioned(
                      key: ValueKey(b.vehicleNo),
                      duration: const Duration(milliseconds: 1200),
                      curve: Curves.easeInOutCubic,
                      left: xOf(math.min(n.toDouble(), (b.ord - fromOrd).toDouble() + (b.ord < hereOrd ? 0.45 : 0))) - 12,
                      top: 0,
                      child: Container(
                        width: 24,
                        height: 18,
                        decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5), boxShadow: [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 4)]),
                        child: const Icon(Icons.directions_bus_rounded, size: 13, color: Colors.white),
                      ),
                    ),
                ]),
              );
            }),
            if (on.isEmpty && _done)
              Text('앞 $_span정거장 안에는 아직 버스가 없어요', style: const TextStyle(fontSize: 11, color: kMute)),
          ],
        ]),
      ),
    );
  }
}
