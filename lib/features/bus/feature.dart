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
import '../../core/home_widget.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'go_page.dart';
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
  String get version => '0.6.2';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoft;

  @override
  Widget? homeCard(BuildContext context, Complex c) => _HomeCard(feature: this, complex: c);

  @override
  Widget page(BuildContext context, Complex c) => BusPage(complex: c);

  // 「지금 우리 단지」 카드: 12-05 대표님 「버스는 거기서 빼야 함」 — 버스는 아래 「단지 앞 버스」 카드가 따로 있어 겹침.
  //  (다시 넣으려면 아래 _brief 를 brief 로 되돌리면 됨 · 날씨 방이 대표님 지시로 한 줄만 바꿈)
  @override
  Future<Brief?> brief(Complex c, DateTime now) async => null;

  // ignore: unused_element
  Future<Brief?> _brief(Complex c, DateTime now) async {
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

  // 정류장 고정·즐겨찾기 버스가 바뀌면 바로 다시 고름 (12-13)
  void _onPrefs() {
    if (!mounted) return;
    arr = null;
    setState(() => loading = true);
    _load();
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
    busPrefsVer.addListener(_onPrefs);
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
    busPrefsVer.removeListener(_onPrefs);
    super.dispose();
  }

  Future<void> _load() async {
    _c = _base();
    final list = await stopsFor(_c);
    if (!mounted) return;
    stop = list.isEmpty ? null : list.first;
    await _refresh();
    // 12-13: 나라 서버 탓(gov)만이 아니라 받기 실패(fail·blocked)도 잠깐 뒤 다시 — 앱에서 「모으고 있어요」에 멈춰 있던 것
    if (list.isEmpty && lastErr != BusErr.none && lastErr != BusErr.noKey && _govTry < 10) {
      _govTry++;
      Future.delayed(Duration(seconds: lastErr == BusErr.gov ? 30 : 8), () {
        if (mounted && stop == null) _load();
      });
    }
  }

  var _govTry = 0;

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
      // 바탕화면 위젯 (12-05)
      setWidgetPlan('bus', [
        for (final f in favs.take(2))
          {'s': f.$2.toJson(), 'w': towardCached(f.$2) ?? '', 'r': f.$1['r'], 'no': f.$1['no'], ..._wArr(byStop[f.$2.id])},
      ]);
    } else {
      favRows = [];
      if (s != null) arr = await arrivals(s);
      setWidgetPlan('bus', [
        if (s != null) {'s': s.toJson(), 'w': towardCached(s) ?? '', ..._wArr(arr)},
      ]);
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

  // 위젯에 넘길 도착 (못 받았으면 시각 0 — 위젯이 새로 받은 것을 씀)
  Map<String, dynamic> _wArr(List<Arrival>? l) => {
        'at': l == null ? 0 : DateTime.now().millisecondsSinceEpoch,
        'a': [for (final a in l ?? const <Arrival>[]) {'r': a.routeId, 'no': a.routeNo, 's': a.secs, 'l': a.left}],
      };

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
      // 12-02 대표님 화면(속초): 정류장이 없으면 머리줄(「2km 안에 정류장 없음」)만 — 큰 빈 칸을 남기지 않음
      body = lastErr == BusErr.none
          ? const SizedBox.shrink()
          : lastErr == BusErr.gov
              ? _gov()
              : const _Wait('정류장 자료를 모으고 있어요');
    } else if (arr == null) {
      body = lastErr == BusErr.noKey ? _msg(errText(lastErr)) : lastErr == BusErr.gov && _retry >= 2 ? _gov() : _retry < 12 ? const _Wait('버스 도착 정보를 불러오고 있어요') : _msg('지금은 도착 정보가 늦어요 · 잠시 뒤 다시 볼게요');
    } else if (arr!.isEmpty) {
      body = _msg(noArrTitle);
    } else {
      final rows = byRoute(arr!).take(4).toList();
      body = Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEEF1F5), indent: 76),
          _Row(r: rows[i], hot: i == 0),
        ],
      ]);
    }
    // 12-01 대표님 1안: 진한 머리띠 걷고 연한 머리 + 입체 버스가 카드 위로 톡 튀어나옴, 첫 도착을 크게
    final noStop = favRows.isEmpty && s == null && !loading && lastErr == BusErr.none;
    final sub = favRows.isNotEmpty
        ? '즐겨찾기 버스 ${favRows.length}개'
        : s == null
            ? (loading ? '정류장을 찾고 있어요' : lastErr == BusErr.none ? '이 지역은 버스 실시간 정보가 아직 없어요' : lastErr == BusErr.gov ? '정부 버스 정보 서버 응답 지연' : '정류장 자료를 모으고 있어요')
            : '${c.isHere ? '지금 위치 · ' : ''}${s.name} · ${distText(meters(c.pos, s.pos))}';
    return TransitCard(
      icon: 'bus',
      tint: const Color(0xFFF1F8F4),
      bold: '단지 앞',
      thin: '버스',
      sub: sub,
      subIcon: favRows.isNotEmpty ? Icons.star_rounded : Icons.place_rounded,
      // 12-02 대표님(속초): 실시간 버스 자료가 없는 지역은 「실시간」 대신 길찾기로 보냄
      action: noStop ? '길찾기' : '실시간',
      onTap: noStop ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => GoPage(c: c))) : () => openFeature(context, f),
      body: body,
    );
  }

  Widget _msg(String t) => SizedBox(height: 72, child: Center(child: Text(t, style: T.small)));

  // 정부 서버 문제 안내 (12-12 대표님: 그냥 안 나오면 앱 불만만 생김 — 우리 문제가 아니라고 이해시키기)
  Widget _gov() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(errText(BusErr.gov), textAlign: TextAlign.center, style: T.body.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(kGovNote, textAlign: TextAlign.center, style: T.small),
        ]),
      );
}


// 노선 종류 색 — 12-11 대표님: 배지를 선만 그리는 모양으로 바꿔 색이 넓게 안 보이니
// 버스 색(간선 파랑 · 지선 초록 · 광역 빨강)으로 다시 구분. 선과 글자만 이 색.
Color _typeColor(String t) {
  if (t.contains('광역') || t.contains('급행') || t.contains('좌석')) return const Color(0xFFD9474B);
  if (t.contains('지선') || t.contains('마을')) return const Color(0xFF1E944F);
  return const Color(0xFF2F6FD6);
}

// 노선 번호를 작은 버스 모양으로 (12-11 대표님: 흰 바탕 + 가는 선, 바퀴 없음)
// 「5분」 → 「5분 전」 (곧 도착은 그대로) — 12-01 대표님: 버스 아이콘 대신 글로
String _ago(String m) => m.endsWith('분') ? '$m 전' : m;

class _BusBadge extends StatelessWidget {
  final String no;
  final Color col;
  const _BusBadge(this.no, this.col);
  // 12-11 대표님: 색을 꽉 채우면 톡톡 튀어서 — 흰 바탕 + 1px 종류 색 선으로 버스 모양만 단순하게,
  // 바퀴 빼고 앞 유리 세로선 하나, 글자는 선과 같은 색
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 50,
        height: 21,
        child: Stack(children: [
          Positioned.fill(
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.only(left: 3, right: 9), // 오른쪽 앞 유리 자리만큼
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: col, width: 1),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), bottomLeft: Radius.circular(4), topRight: Radius.circular(8), bottomRight: Radius.circular(4)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(no, maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: col, letterSpacing: -0.3, height: 1.1)),
              ),
            ),
          ),
          // 앞 유리: 위 테두리에서 내려오는 세로선 + 가로선 (글자 끝 「|」로 안 보이게 위쪽 절반만)
          Positioned(right: 0, top: 0, width: 8, height: 11, child: DecoratedBox(decoration: BoxDecoration(border: Border(left: BorderSide(color: col), bottom: BorderSide(color: col))))),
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
      height: 43, // 12-05 대표님: 첫 줄 초록 알약도 아래 회색과 같은 크기
      child: Row(children: [
        // 노선 번호: 종류 색 작은 버스 모양 + 흰 글자
        _BusBadge(a.routeNo, col),
        const SizedBox(width: 12),
        Expanded(
          child: Text(n == null ? a.leftText : '${a.leftText} · 다음 ${n.minsText}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5468))),
        ),
        // 도착 시간: 옅은 녹색 알약 + 버스 아이콘
        // 12-05 대표님: 도착 시간 알약은 「3분 전」·「12분 전」·「곧 도착」 모두 같은 폭
        // 12-07 대표님: 알약이 줄 높이를 꽉 채워 위아래로 붙어 보임 → 높이 고정
        Container(
          width: 70,
          height: 28,
          alignment: Alignment.center,
          padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
          decoration: BoxDecoration(color: hot ? kBlue : const Color(0xFFF2F5F3), borderRadius: BorderRadius.circular(5)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_ago(a.minsText), maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, fontFeatures: const [FontFeature.tabularFigures()], color: hot ? Colors.white : kInk)),
          ),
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
      height: hot ? 50 : 43,
      child: Row(children: [
        _BusBadge(no, col),
        const SizedBox(width: 12),
        Expanded(
          child: Text(a == null ? '${stop.name} · 정부 서버에 도착 예정이 아직 안 올라왔어요' : '${stop.name} · ${a!.leftText}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5468))),
        ),
        const SizedBox(width: 8),
        Container(
          width: hot ? 84 : 70, // 12-05 대표님: 도착 시간 알약 같은 폭
          height: hot ? 34 : 28, // 12-07 대표님: 줄 높이 꽉 채우지 않게
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: hot ? 5 : 3),
          decoration: BoxDecoration(color: hot && a != null ? kBlue : const Color(0xFFF2F5F3), borderRadius: BorderRadius.circular(5)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(a == null ? '–' : _ago(a!.minsText), maxLines: 1, style: TextStyle(fontSize: hot && a != null ? 17 : 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, fontFeatures: const [FontFeature.tabularFigures()], color: hot && a != null ? Colors.white : kInk)),
          ),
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
