// 단지 앞 버스 (이 폴더는 단지 앞 버스 담당 방만 고침)
// 단지 홈 반쪽 카드: 단지에서 가장 가까운(또는 고정한) 정류장에 먼저 오는 버스 2대 — 몇 분 · 몇 정거장
// 즐겨찾기 버스를 고정하면 홈 카드엔 그 버스만 (11-25)
// 상세 화면(11-25): 지도 + 아래 창(가까운 정류장 2곳 양방향) · 정류장 누르면 그 정류장 · 목록 보기는 단추로
// (예전) 상세 화면: 둘레 정류장 고르기 · 실시간 도착(30초마다) · 자주 타는 정류장 고정 · 노선 보기(정류장 순서·지금 버스 위치·첫차 막차) · 지도
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/here.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import 'data.dart';
import 'page.dart';
import '../../core/remote.dart';

class BusFeature extends Feature {
  @override
  String get id => 'bus';
  @override
  String get name => '단지 앞 버스';
  @override
  String get icon => 'bus';
  @override
  Slot get slot => Slot.tail; // 대표님 11-24: 실시간이라 늦게 떠서 홈 맨 아래 가로 한 줄 크게
  @override
  int get order => 10;
  @override
  String get version => '0.6.0';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoft;

  @override
  Widget? homeCard(BuildContext context, Complex c) => _HomeCard(feature: this, complex: c);

  @override
  Widget page(BuildContext context, Complex c) => BusPage(complex: c);

  // 「지금 우리 단지」 카드: 출퇴근 시간에 높게, 곧 오는 버스 두 대
  @override
  Future<Brief?> brief(Complex c, DateTime now) async {
    final stops = await stopsFor(c);
    if (stops.isEmpty) return null;
    final arr = await arrivals(stops.first);
    if (arr == null || arr.isEmpty) return null;
    final a = [...arr]..sort((x, y) => x.secs.compareTo(y.secs));
    final f = a.first;
    final rush = (now.hour >= 6 && now.hour < 10) || (now.hour >= 17 && now.hour < 20);
    return Brief(
      icon: 'bus',
      kicker: '${rush ? (now.hour < 12 ? '출근길' : '퇴근길') : '지금'} · ${stops.first.name}',
      bold: '${f.routeNo}번 ',
      hot: f.soon ? '곧 도착' : '${f.mins}분 뒤',
      rest: f.soon ? '' : ' 도착',
      sub: a.length > 1 ? '다음 ${a[1].routeNo}번 ${a[1].mins}분 · ${a[1].left}정거장 전' : '${f.left}정거장 전',
      score: rush ? 80 : 45,
    );
  }

  @override
  Future<List<MapPoint>> mapPoints(Complex c) async {
    final list = await stopsNear(c);
    return [
      for (final s in list)
        MapPoint(
          id: 'bus.${s.id}',
          name: s.name,
          sub: '${distText(meters(c.pos, s.pos))}${s.no.isEmpty ? '' : ' · ${s.no}'}',
          pos: s.pos,
          onTap: (ctx) => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => BusPage(complex: c, startStop: s.id))),
        ),
    ];
  }
}

class _HomeCard extends StatefulWidget {
  final BusFeature feature;
  final Complex complex;
  const _HomeCard({required this.feature, required this.complex});
  @override
  State<_HomeCard> createState() => _HomeCardState();
}

class _HomeCardState extends State<_HomeCard> {
  Stop? stop;
  List<Arrival>? arr;
  var loading = true;
  // 즐겨찾기 버스 (대표님 11-25): 고정한 버스가 있으면 홈 카드엔 그 버스만 — (노선, 타는 정류장, 지금 도착)
  List<(Map, Stop, Arrival?)> favRows = [];
  Timer? _t;
  // 홈 카드도 집·단지에서 1.5km 넘게 나와 있으면 지금 있는 곳 기준 (대표님 11-27: 버스 화면엔 정류장이 뜨는데 홈 카드는 「없어요」)
  late Complex _c = widget.complex;

  Complex _base() {
    final p = myPos.value, h = widget.complex;
    if (p != null && hereChoice.value != false && meters(p, h.pos) > 1500) return hereComplex(p, h);
    return h;
  }

  void _onPos() {
    if (_base().id != _c.id) {
      stop = null;
      arr = null;
      setState(() => loading = true);
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    myPos.addListener(_onPos);
    hereChoice.addListener(_onPos);
    _load();
    myLocation(ask: false);
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant _HomeCard old) {
    super.didUpdateWidget(old);
    if (old.complex.id != widget.complex.id) {
      stop = null;
      arr = null;
      loading = true;
      _load();
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    myPos.removeListener(_onPos);
    hereChoice.removeListener(_onPos);
    super.dispose();
  }

  Future<void> _load() async {
    _c = _base();
    final list = await stopsFor(_c);
    if (!mounted) return;
    stop = list.isEmpty ? null : list.first;
    await _refresh();
  }

  Future<void> _refresh() async {
    final s = stop;
    final c = _c;
    final favs = <(Map, Stop)>[];
    for (final m in await favRoutes()) {
      final fs = Stop.fromJson(m['s']) ?? s;
      if (fs == null || meters(c.pos, fs.pos) > 1500) continue;
      favs.add((m, fs));
    }
    if (favs.isNotEmpty) {
      final byStop = <String, List<Arrival>?>{};
      for (final f in favs) {
        if (!byStop.containsKey(f.$2.id)) byStop[f.$2.id] = await arrivals(f.$2);
      }
      favRows = [
        for (final f in favs.take(4))
          (f.$1, f.$2, (byStop[f.$2.id] ?? const <Arrival>[]).where((a) => a.routeId == f.$1['r']).firstOrNull),
      ];
    } else {
      favRows = [];
      if (s != null) arr = await arrivals(s);
    }
    if (!mounted) return;
    setState(() => loading = false);
    // 12-01 대표님: 못 불러와도 「못했어요」로 끝내지 말고 잠깐씩 다시 — 조금 있으면 나오니까
    if (favRows.isEmpty && s != null && arr == null && lastErr != BusErr.noKey && _retry < 12) {
      _retry++;
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && stop?.id == s.id && arr == null) _refresh();
      });
    } else if (arr != null) {
      _retry = 0;
    }
  }

  var _retry = 0;

  @override
  Widget build(BuildContext context) {
    final f = widget.feature, c = _c, s = stop;
    // 가로 한 줄 큰 카드: 파란 머리띠(정류장) + 노선별 줄 (최대 4개). 불러오는 동안도 높이를 잡아 둬 화면이 안 튐
    Widget body;
    if (loading) {
      body = Column(children: [for (var i = 0; i < 3; i++) const _Ghost()]);
    } else if (favRows.isNotEmpty) {
      body = Column(children: [
        for (var i = 0; i < favRows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEEF1F5), indent: 76),
          _FavRow(m: favRows[i].$1, stop: favRows[i].$2, a: favRows[i].$3, hot: i == 0),
        ],
      ]);
    } else if (s == null) {
      body = lastErr == BusErr.none ? _msg('가까운 정류장이 없어요') : const _Wait('정류장 자료를 모으고 있어요');
    } else if (arr == null) {
      body = lastErr == BusErr.noKey ? _msg(errText(lastErr)) : _retry < 12 ? const _Wait('버스 도착 정보를 불러오고 있어요') : _msg('지금은 도착 정보가 늦어요 · 잠시 뒤 다시 볼게요');
    } else if (arr!.isEmpty) {
      body = _msg('지금 오는 버스가 없어요');
    } else {
      final rows = byRoute(arr!).take(4).toList();
      body = Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEEF1F5), indent: 76),
          _Row(r: rows[i], hot: i == 0),
        ],
      ]);
    }
    // 12-01 대표님: 그림 빼고 진한 녹색 머리띠 + 흰 글자, 머리띠 색이 바깥 테두리로 타고 내려옴
    // 대표님 시안(11-24): 진한 파랑 머리띠 + 오른쪽 정류장·버스 그림 + 흰 「실시간」 단추, 흰 판이 둥글게 겹쳐 올라옴
    // 모서리까지 깔끔하게 잘리도록: 그림자 상자 > 둥글게 자르기 > 흰 바탕 > 누르기
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), boxShadow: kShadow),
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: _band)), // 테두리를 위에 그려 흰 판에 가려지지 않게
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Material(
          color: Colors.white,
          child: InkWell(
            onTap: () => openFeature(context, f),
            child: Stack(children: [
              Container(
                height: 78, // 12-01 대표님: 위아래 여백 반으로 (104 → 78)
                decoration: const BoxDecoration(color: _band),
                child: Stack(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 12, 10),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        child: Image.asset('assets/icons/w/bus.png', width: 30, height: 30, filterQuality: FilterQuality.medium), // 12-01 진한 바탕엔 흰 선 아이콘
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          const Text('단지 앞 버스', style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.2)),
                          const SizedBox(height: 2),
                          Row(children: [
                            Icon(favRows.isNotEmpty ? Icons.star_rounded : Icons.place_rounded, size: 13, color: Color(0xD9FFFFFF)),
                            const SizedBox(width: 2),
                            Flexible(
                              child: Text(
                                favRows.isNotEmpty
                                    ? '즐겨찾기 버스 ${favRows.length}개'
                                    : s == null
                                        ? (loading ? '정류장을 찾고 있어요' : '800m 안에 정류장 없음')
                                        : '${c.isHere ? '지금 위치 · ' : ''}${s.name} · ${distText(meters(c.pos, s.pos))}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Color(0xD9FFFFFF), height: 1.3),
                              ),
                            ),
                          ]),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5)), // 12-01 대표님: 선 없이 흰색만 · 바깥 7과 맞춘 5
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('실시간', style: TextStyle(fontSize: 12, color: _band, fontWeight: FontWeight.w800)),
                          Icon(Icons.chevron_right_rounded, color: _band, size: 18),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 68),
                child: Container(
                  decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(6))),
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: body,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _msg(String t) => SizedBox(height: 120, child: Center(child: Text(t, style: T.small)));
}

const _band = Color(0xFF14804A); // 버스 카드 머리띠·테두리 진한 녹색

// 노선 종류 색 (광역 빨강 · 간선 파랑 · 지선 초록 · 그 밖 파랑)
// 12-01 대표님: 빨강·파랑은 너무 튀어서 녹색 둘레의 가까운 색으로만 변화 (간선 녹색 · 지선 청록 · 광역 올리브)
Color _typeColor(String t) {
  // 12-01 둘째: 녹색 둘레를 더 넓게 — 파랑 쪽 청록 · 녹색 · 황토 쪽 올리브 (탁하지 않게 맑은 색)
  if (t.contains('광역') || t.contains('급행') || t.contains('좌석')) return const Color(0xFFB08A1E);
  if (t.contains('지선') || t.contains('마을')) return const Color(0xFF1A8AAE);
  return const Color(0xFF22A05C);
}

// 노선 번호를 작은 버스 모양으로 (대표님 시안 12-01): 몸통 + 오른쪽 위 유리 빛 + 아래 바퀴 두 개
// 「5분」 → 「5분 전」 (곧 도착은 그대로) — 12-01 대표님: 버스 아이콘 대신 글로
String _ago(String m) => m.endsWith('분') ? '$m 전' : m;

class _BusBadge extends StatelessWidget {
  final String no;
  final Color col;
  const _BusBadge(this.no, this.col);
  // 12-01 대표님: 바퀴는 몸통과 같은 단색, 앞 유리는 가는 흰 세로선
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 50,
        height: 23,
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 3,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.only(left: 3, right: 6), // 오른쪽 앞 유리 자리만큼
              decoration: BoxDecoration(
                color: col,
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(8), bottomLeft: Radius.circular(4), bottomRight: Radius.circular(4)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(no, maxLines: 1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3, height: 1.1)),
              ),
            ),
          ),
          // 12-01 대표님 그림: 앞 유리 — 앞쪽은 몸통 둥근 모서리를 따라가고(테두리는 아주 가늘게 남김), 뒤쪽은 수직·아래는 수평
          Positioned(
            right: 1,
            top: 1,
            width: 3.6, // 12-01 대표님: 창문 폭 60%
            height: 11,
            child: Container(decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: const BorderRadius.only(topRight: Radius.circular(7), bottomRight: Radius.circular(1.5)))),
          ),
          Positioned(left: 9, bottom: 0, child: Container(width: 7, height: 5, decoration: BoxDecoration(color: col, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4))))),
          Positioned(right: 9, bottom: 0, child: Container(width: 7, height: 5, decoration: BoxDecoration(color: col, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4))))),
        ]),
      );
}

class _Row extends StatelessWidget {
  final RouteArrivals r;
  final bool hot;
  const _Row({required this.r, required this.hot});
  @override
  Widget build(BuildContext context) {
    final a = r.first, n = r.next;
    final col = _typeColor(a.type);
    return SizedBox(
      height: 43, // 12-01: 세 줄이 전의 두 줄 반 높이
      child: Row(children: [
        // 노선 번호: 종류 색 작은 버스 모양 + 흰 글자
        _BusBadge(a.routeNo, col),
        const SizedBox(width: 12),
        Expanded(
          child: Text(n == null ? a.leftText : '${a.leftText} · 다음 ${n.minsText}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5468))),
        ),
        // 도착 시간: 옅은 녹색 알약 + 버스 아이콘
        Container(
          padding: const EdgeInsets.fromLTRB(9, 3, 10, 3),
          decoration: BoxDecoration(color: const Color(0xFFEAF6EF), borderRadius: BorderRadius.circular(5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_ago(a.minsText), style: TextStyle(fontSize: hot ? 14.5 : 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: hot ? kBlue : kInk)),
          ]),
        ),
      ]),
    );
  }
}

// 즐겨찾기 버스 한 줄: 노선 알약 · 타는 정류장 · 도착 (없으면 「정보 없음」)
class _FavRow extends StatelessWidget {
  final Map m;
  final Stop stop;
  final Arrival? a;
  final bool hot;
  const _FavRow({required this.m, required this.stop, required this.a, required this.hot});
  @override
  Widget build(BuildContext context) {
    final col = _typeColor('${a?.type ?? m['t'] ?? ''}');
    final no = a?.routeNo ?? '${m['no'] ?? ''}';
    return SizedBox(
      height: 43,
      child: Row(children: [
        _BusBadge(no, col),
        const SizedBox(width: 12),
        Expanded(
          child: Text(a == null ? '${stop.name} · 지금 오는 버스 정보가 없어요' : '${stop.name} · ${a!.leftText}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5468))),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(9, 3, 10, 3),
          decoration: BoxDecoration(color: const Color(0xFFEAF6EF), borderRadius: BorderRadius.circular(5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(a == null ? '–' : _ago(a!.minsText), style: TextStyle(fontSize: hot ? 14.5 : 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: hot && a != null ? kBlue : kInk)),
          ]),
        ),
      ]),
    );
  }
}

// 12-01 대표님: 불러오는 중 — 입체 버스가 살짝 달리듯 흔들리고 점 세 개가 차례로 (멈춘 화면이면 「안 나오나」로 오해)
class _Wait extends StatefulWidget {
  final String text;
  const _Wait(this.text);
  @override
  State<_Wait> createState() => _WaitState();
}

class _WaitState extends State<_Wait> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 120,
        child: AnimatedBuilder(
          animation: a,
          builder: (_, __) {
            final v = a.value;
            final bob = (v * 4 % 1) < 0.5 ? -1.5 : 0.0; // 통통 튀는 바퀴 느낌
            final slide = 6 * (0.5 - (v - 0.5).abs()) - 1.5; // 앞뒤로 살짝
            return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Transform.translate(offset: Offset(slide, bob), child: const LineIcon('bus', size: 38)),
              const SizedBox(height: 8),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(widget.text, style: T.small),
                const SizedBox(width: 3),
                for (var i = 0; i < 3; i++)
                  Opacity(
                    opacity: ((v * 3).floor() % 3) >= i ? 1 : 0.2,
                    child: const Text('·', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kBlue, height: 1)),
                  ),
              ]),
            ]);
          },
        ),
      );
}

class _Ghost extends StatelessWidget {
  const _Ghost();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 46,
        child: Row(children: [
          Container(width: 50, height: 22, decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 10, margin: const EdgeInsets.only(right: 60), decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(5)))),
          Container(width: 40, height: 16, decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(5))),
        ]),
      );
}
