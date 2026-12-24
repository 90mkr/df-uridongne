// 단지 앞 버스 — 정류장 화면 (대표님 시안 11-24) (이 폴더는 단지 앞 버스 담당 방만 고침)
// 그림 머리 · 둘레 정류장 카드 · 정류장 카드(방면·번호·거리, 갱신 줄, 노선별 도착 카드) · 안내 · 노선 정보 카드
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/feature.dart' show MapPoint;
import '../../core/here.dart' show ComplexHere;
import '../../core/map.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/collapse_head.dart';
import '../../core/icons.dart';
import 'data.dart';
import 'go_page.dart' show GoBar;
import 'route_page.dart';
import 'bus3d_view.dart';
import 'widgets.dart';

const _refreshSec = 30;
const _goLift = 46.0; // 길찾기 칸을 위 그림에 겹쳐 올리는 만큼 (12-15)

class BusPage extends StatefulWidget {
  final Complex complex;
  final String? startStop;
  const BusPage({super.key, required this.complex, this.startStop});
  @override
  State<BusPage> createState() => _BusPageState();
}

class _BusPageState extends State<BusPage> {
  List<Stop> stops = [];
  var _govTry = 0;
  Set<String> pins = {};
  var sel = 0;
  var loading = true;
  var mapView = false; // 대표님 12-01: 버스 카드 누르면 정류장 목록(도착 정보)이 먼저, 지도는 「지도로 보기」로 (11-25엔 지도가 먼저였음)
  // 지도 화면: 아래 창에 보일 정류장들의 도착 정보 (정류장마다 따로 30초 새로 고침)
  List<Stop> pair = []; // 가까운 정류장 2곳 (양방향)
  Stop? picked; // 지도에서 누른 정류장
  final Map<String, List<Arrival>?> arrOf = {};
  final Map<String, DateTime> atOf = {};
  final Set<String> busy = {};
  final Map<String, String> towardMap = {};
  Set<String> favs = {}; // 'city/routeId'
  List<Arrival>? arr;
  var fetching = false;
  DateTime? at;
  // 12-15 대표님: 늦거나 실패하면 30초를 멍하니 기다리지 말고 2·4·8·15초 뒤 바로 다시 (성공하면 그 순간 보여 줌)
  var _fails = 0;
  var _gap = _refreshSec; // 다음 불러오기까지 초
  var _stale = false; // 지금 보이는 것이 지난 정보로 어림한 것
  final Map<String, int> _failsOf = {};
  final Map<String, DateTime> _nextOf = {};
  String toward = '';
  RouteInfo? firstInfo;
  Timer? _tick;

  Complex get c => widget.complex;
  // 송도(단지 자료 songdo 또는 송도 국제도시 안 좌표)면 3D 버스 지도
  // 12-18 대표님 「부산쪽은 버스 3D 안 했니」: 송도 + 니즈콕 서버 목록(data/bus/3d.json)에 든 도시는 3D (새 지역은 출시 없이 켜짐)
  bool get _songdo3d => c.areaId == 'songdo' || bus3dOk(c.pos, city: stop?.city ?? (stops.isEmpty ? 0 : stops.first.city));
  // 기준 이름 (대표님 11-27: 내 위치 기준인데 「단지에서」로 나옴)
  String get _from => c.isHere ? '여기서' : (c.isHome ? '집에서' : '단지에서');
  String get _round => c.isHere ? '지금 있는 곳' : (c.isHome ? '우리 집' : '단지');
  Stop? get stop => stops.isEmpty ? null : stops[sel.clamp(0, stops.length - 1)];
  // 12-17 대표님: 같은 이름 정류장이 길 양쪽에 있으면 「단지 쪽 / 길 건너」
  String get _near => c.isHere ? '내 쪽' : (c.isHome ? '집 쪽' : '단지 쪽');
  String _side(Stop s) => sideOf(s, stops, c.pos, _near);
  int get _ago => at == null ? 0 : DateTime.now().difference(at!).inSeconds;

  @override
  void initState() {
    super.initState();
    loadBus3dCities().then((_) {
      if (mounted) setState(() {});
    });
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (mapView) {
        for (final s in _shown) {
          final t = atOf[s.id], nx = _nextOf[s.id];
          final due = nx != null ? !DateTime.now().isBefore(nx) : (t != null && DateTime.now().difference(t).inSeconds >= _refreshSec);
          if (due && !busy.contains(s.id)) _fetchOne(s);
        }
        setState(() {});
        return;
      }
      if (at != null && _ago >= _gap && !fetching) {
        _fetch();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel(); // 화면을 닫으면 자동 갱신 멈춤
    super.dispose();
  }

  Future<void> _load() async {
    final list = await stopsFor(c);
    final p = await pinnedStops();
    if (!mounted) return;
    stops = list;
    pins = {for (final s in p) s.id};
    final i = widget.startStop == null ? -1 : list.indexWhere((s) => s.id == widget.startStop);
    sel = i >= 0 ? i : 0;
    pair = nearPair(list, c.pos);
    if (i >= 0) picked = list[i];
    favs = {for (final m in await favRoutes()) '${m['c']}/${m['r']}'};
    loading = false;
    if (mounted) setState(() {});
    // 정부 서버 문제로 정류장을 못 받았으면 30초 뒤 다시 (12-12)
    if (list.isEmpty && lastErr == BusErr.gov && _govTry++ < 10) {
      Future.delayed(const Duration(seconds: 30), () {
        if (mounted && stops.isEmpty) _load();
      });
    }
    for (final s in _shown) {
      _fetchOne(s);
    }
    _towards(list);
    await _fetch();
  }

  // 지도 화면 아래 창에 보이는 정류장
  List<Stop> get _shown => picked != null ? [picked!] : pair;

  Future<void> _fetchOne(Stop s) async {
    busy.add(s.id);
    if (mounted) setState(() {});
    if (arrOf[s.id] == null) {
      final sv = await savedArrivals(s); // 12-15: 열자마자 지난 정보부터
      if (sv != null && mounted && arrOf[s.id] == null) setState(() => arrOf[s.id] = sv.$1);
    }
    final a = await arrivalsSteady(s);
    final ok = a != null && lastArrOk;
    busy.remove(s.id);
    if (!mounted) return;
    setState(() {
      // 못 받으면 직전에 받은 도착 정보를 그대로 둔다 (빈 오류 칸보다 낫게)
      if (a != null || arrOf[s.id] == null) arrOf[s.id] = a;
      if (ok) {
        atOf[s.id] = DateTime.now();
        _failsOf.remove(s.id);
        _nextOf.remove(s.id);
      } else {
        // 12-15: 실패하면 2·4·8·15초 뒤 다시 (그 뒤엔 30초마다)
        final n = _failsOf[s.id] ?? 0;
        _failsOf[s.id] = n + 1;
        _nextOf[s.id] = DateTime.now().add(Duration(seconds: n < kArrRetry.length ? kArrRetry[n] : _refreshSec));
      }
    });
  }

  // 정류장마다 「○○ 방면」 (같은 이름 정류장 구분) — 하나씩 천천히 (노선 목록은 12시간 묶음이라 부담 적음)
  Future<void> _towards(List<Stop> list) async {
    final order = [...pair, ...list.where((s) => !pair.any((p) => p.id == s.id))];
    for (final s in order) {
      final t = await towardOf(s, arrOf[s.id] ?? const []);
      if (!mounted) return;
      if (t.isNotEmpty) setState(() => towardMap[s.id] = t);
    }
  }

  void _pickOnMap(String? id) {
    final s = id == null ? null : stops.where((x) => x.id == id).firstOrNull;
    if (s?.id == picked?.id) return;
    setState(() => picked = s);
    if (s != null && (atOf[s.id] == null || DateTime.now().difference(atOf[s.id]!).inSeconds >= _refreshSec)) _fetchOne(s);
  }

  Future<void> _fav(Stop s, Arrival a) async {
    final on = await toggleFavRoute(s.city, a.routeId, a.routeNo, stop: s, type: a.type);
    if (!mounted) return;
    setState(() => on ? favs.add('${s.city}/${a.routeId}') : favs.remove('${s.city}/${a.routeId}'));
    toast(context, on ? '${a.routeNo}번을 즐겨찾기 버스로 고정했어요 · 홈에도 보여요' : '즐겨찾기를 풀었어요');
  }

  Future<void> _fetch() async {
    final s = stop;
    if (s == null) {
      setState(() {});
      return;
    }
    fetching = true;
    if (mounted) setState(() {});
    // 12-15 대표님: 처음 열 때 빈 화면에 오래 두지 말고 지난번 받은 정보(10분 안)를 「어림」으로 먼저
    if (arr == null) {
      final sv = await savedArrivals(s);
      if (sv != null && mounted && stop?.id == s.id && arr == null) {
        arr = sv.$1;
        _stale = true;
        setState(() {});
      }
    }
    final a = await arrivalsSteady(s);
    if (!mounted || stop?.id != s.id) return;
    final ok = a != null && lastArrOk;
    fetching = false;
    if (ok) {
      arr = a;
      _stale = false;
      _fails = 0;
      _gap = _refreshSec;
    } else {
      // 실패: 30초를 기다리지 않고 2·4·8·15초 뒤 다시 → 그래도 안 되면 평소처럼 30초마다
      if (a != null) {
        arr = a; // 직전 정보에서 지난 시간을 뺀 어림
        _stale = true;
      } else if (!_stale) {
        arr = null;
      }
      _gap = _fails < kArrRetry.length ? kArrRetry[_fails] : _refreshSec;
      _fails++;
    }
    at = DateTime.now();
    setState(() {});
    if (a != null && a.isNotEmpty) {
      final t = await towardOf(s, a);
      final first = byRoute(a).first.first;
      final info = firstInfo?.id == first.routeId ? firstInfo : await routeInfo(s.city, first.routeId);
      if (mounted && stop?.id == s.id) {
        setState(() {
          toward = t;
          firstInfo = info;
        });
      }
    }
  }

  void _pick(int i) {
    if (i == sel && !mapView) return;
    setState(() {
      sel = i;
      arr = null;
      at = null;
      _fails = 0;
      _gap = _refreshSec;
      _stale = false;
      toward = '';
      firstInfo = null;
      mapView = false;
    });
    _fetch();
  }

  Future<void> _pin(Stop s) async {
    final on = await togglePin(s);
    if (!mounted) return;
    setState(() => on ? pins.add(s.id) : pins.remove(s.id));
    toast(context, on ? '자주 타는 정류장으로 고정했어요' : '고정을 풀었어요');
  }

  void _toggleMap() {
    // 12-14 대표님: 지도에서 고른 정류장이 목록으로 돌아와도 그대로 이어지게
    if (mapView && picked != null) {
      final i = stops.indexWhere((x) => x.id == picked!.id);
      if (i >= 0) {
        _pick(i);
        return;
      }
    }
    // 12-17 대표님 「송도부터 정류소 지도를 누르면 3D로」: 송도는 앱 지도 대신 새 3D 버스 지도(needzkok.com/bus3d.html)를 열고, 보던 정류장을 바로 골라 둠
    if (!mapView && _songdo3d) {
      final s = stop;
      openUrl(
        'https://needzkok.com/bus3d.html?lat=${c.pos.latitude.toStringAsFixed(5)}&lng=${c.pos.longitude.toStringAsFixed(5)}'
        '${s == null ? '' : '&c=${s.city}&s=${Uri.encodeComponent(s.id)}&sy=${s.pos.latitude.toStringAsFixed(6)}&sx=${s.pos.longitude.toStringAsFixed(6)}&sn=${Uri.encodeComponent(s.name)}'}',
        inApp: true,
      );
      return;
    }
    setState(() => mapView = !mapView);
    if (mapView) {
      for (final s in _shown) {
        _fetchOne(s);
      }
    } else {
      _fetch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    // 12-11 대표님(밤): 이 첫 화면엔 위 정류장 그림을 살림 — 그림을 빼라고 한 곳은 노선을 누르고 들어간 노선 화면.
    // 그림은 고정이 아니라 스크롤하면 위로 같이 사라짐 (ArtScrollPage)
    final header = BusHeader(
      title: '${c.front} 버스',
      alignW: mapView ? 900 : 720,
      trailing: stops.isEmpty || !mapView ? null : BusPillBtn('도착 정보 보기', Icons.view_list_outlined, _toggleMap, glass: true), // 12-14 대표님: 목록 화면은 위 단추 대신 「정류장 고르기」 줄의 「지도에서 고르기」
    );
    if (wide && mapView && !loading && stops.isNotEmpty) {
      return Scaffold(backgroundColor: kBg, body: Column(children: [BusHeader(title: '${c.front} 버스', alignW: 900, art: false, trailing: header.trailing), Expanded(child: _mapPanelWide())])); // 12-11 화면 규칙: 흰 머리 줄
    }
    // 12-10 대표님: 처음엔 그림 머리가 다 보이고, 스크롤하면 그림을 넘어 지도·정보가 위로 올라옴 (정보가 지도 밑으로 숨지 않게)
    final ready = !loading && stops.isNotEmpty;
    return Scaffold(
      backgroundColor: kBg,
      body: ArtScrollPage(
        fullH: top + (stops.isEmpty ? 104 : 136),
        // 12-11 화면 규칙: 단추는 흰 머리 줄에만 — 그림 칸에는 단추를 다시 그리지 않음
        header: BusHeader(title: '${c.front} 버스', alignW: mapView ? 900 : 720),
        slimBar: SlimBar(
          icon: const LineIcon('bus', size: 26),
          title: '${c.front} 버스',
          // 12-11 대표님: 스크롤해도 위 단추와 같은 단추·같은 글 (오른쪽 끝도 내용 선에 맞춤)
          actions: [if (stops.isNotEmpty && mapView) ...[BusPillBtn('도착 정보 보기', Icons.view_list_outlined, _toggleMap, glass: true), const SizedBox(width: kPad - 8)]],
        ),
        map: ready && mapView ? _mapWidget() : null,
        maxWidth: mapView ? 900 : 720,
        padding: mapView ? const EdgeInsets.fromLTRB(kPad, 2, kPad, 28) : const EdgeInsets.fromLTRB(0, 18, 0, 30),
        onRefresh: !ready ? null : (mapView ? _refreshShown : _fetch),
        overlap: !loading && stops.isNotEmpty && !mapView && stop != null ? _goLift : 0,
        children: loading
            ? const [BusSlow(child: Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator(strokeWidth: 2))))]
            : stops.isEmpty
                ? [_empty()]
                : (mapView ? _panelItems() : _listItems()),
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(lastErr == BusErr.none ? '$_round 둘레 2km 안에 나라 버스 정보로 잡히는 정류장이 없어요' : lastErr == BusErr.gov ? errText(lastErr) : '정류장 자료를 모으고 있어요', textAlign: TextAlign.center, style: T.h2),
            if (lastErr == BusErr.gov) ...[
              const SizedBox(height: 6),
              const Text(kGovNote, textAlign: TextAlign.center, style: T.small),
            ],
            // 서울 안내는 서울에 있을 때만
            if ((c.area?.sido ?? '').contains('서울')) ...[
              const SizedBox(height: 6),
              const Text('서울은 서울시 버스 자료로 따로 준비하고 있어요.', textAlign: TextAlign.center, style: T.small),
            ],
          ]),
        ),
      );

  Widget _list() => RefreshIndicator(
        onRefresh: _fetch,
        child: ListView(padding: const EdgeInsets.fromLTRB(0, 18, 0, 30), children: _listItems()),
      );

  List<Widget> _listItems() {
    final s = stop!;
    // 12-15 대표님: 길찾기 칸이 위 그림과 떨어져 보임 → 그림 아래쪽에 겹쳐 올림 (조금 덮어도 됨),
    //  길찾기와 정류장 고르기는 내용이 달라 사이를 두 배로 (14 → 28)
    return [
      // 12-17 대표님 「길찾기 링크 안 됨」: Transform 으로 올리면 보이는 자리만 올라가고 누르는 자리는 그대로라 길찾기 칸이 안 눌렸음
      //  → 겹쳐 올리기는 ArtScrollPage(overlap) 가 머리 칸을 줄여서 함 (누르는 자리도 같이 올라감)
      Align(
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: GoBar(c: c)),
        const SizedBox(height: 28),
        _tabs(),
        const SizedBox(height: 14),
        Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: _stopCard(s)),
        const SizedBox(height: 12),
        Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: _notice()),
        if (firstInfo != null && arr != null && arr!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: _routeCard(s, byRoute(arr!).first.first, firstInfo!)),
        ],
        ]),
      ),
    ];
  }

  // 둘레 정류장 고르기 (옆으로 밀기)
  // 12-14 대표님: 정류장인데 버스 그림 · 이름이 잘리고 상자가 너무 큼 → 지도 앱처럼 같은 이름은 빼고 다른 부분(정문·후문)과
  // 「○○ 방면」으로 구분, 작은 알약 모양, 고른 것은 테두리·굵은 글씨만
  Widget _tabs() {
    String short(Stop s) {
      final m = RegExp(r'\(([^)]+)\)\s*$').firstMatch(s.name);
      if (m != null && stops.where((x) => x.name.replaceAll(RegExp(r'\([^)]*\)\s*$'), '') == s.name.replaceAll(RegExp(r'\([^)]*\)\s*$'), '')).length > 1) return m.group(1)!;
      return s.name;
    }

    // 12-14 대표님: 이 줄이 무엇인지 몰라 헷갈림 → 위에 「정류장 고르기 · 가까운 순 N곳」 + 오른쪽 「지도에서 고르기」,
    // 옆으로 더 있다는 것은 오른쪽 끝을 흐리게 + 작은 화살표로
    final more = stops.length > 2;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad + 2, 0, kPad - 6, 6),
        child: Row(children: [
          const Text('정류장 고르기', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(more ? '가까운 순 ${stops.length}곳 · 옆으로 밀어 보기' : '가까운 순 ${stops.length}곳',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kSub)),
          ),
          const SizedBox(width: 4),
          // 12-15 대표님: 눈에 띄게 녹색 바탕 단추로
          Material(
            color: kBlue,
            borderRadius: BorderRadius.circular(5),
            child: InkWell(
              borderRadius: BorderRadius.circular(5),
              onTap: _toggleMap,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.map_outlined, size: 15, color: Colors.white),
                  SizedBox(width: 4),
                  Text('지도에서 고르기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                ]),
              ),
            ),
          ),
        ]),
      ),
      Stack(children: [
        _chipRow(short),
        if (more)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                width: 34,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(gradient: LinearGradient(colors: [kBg.withValues(alpha: 0), kBg])),
                child: const Icon(Icons.chevron_right_rounded, size: 18, color: kSub),
              ),
            ),
          ),
      ]),
    ]);
  }

  Widget _chipRow(String Function(Stop) short) {
    return SizedBox(
      height: 54,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(kPad, 2, kPad, 2),
        itemCount: stops.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final s = stops[i], on = i == sel;
          return InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _pick(i),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 230),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFF1FAF5) : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: on ? kBlue : const Color(0xFFDDE2DF)),
              ),
              // 12-15 대표님: 칸 왼쪽에 세로 정류장 표지판 — 「정류장」이 한눈에
              child: Row(mainAxisSize: MainAxisSize.min, children: [
               BusStopSign(height: 26, color: on ? kBlue : const Color(0xFFB4BBB7)),
               const SizedBox(width: 9),
               Flexible(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                FutureBuilder<String>(
                  future: towardOf(s),
                  initialData: towardCached(s),
                  builder: (_, snap) {
                    final dir = snap.data ?? '';
                    return Text.rich(
                      TextSpan(children: [
                        TextSpan(text: short(s), style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? kBlue : kInk)),
                        if (_side(s).isNotEmpty) TextSpan(text: '  ${_side(s)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: on ? kBlue : kInk)),
                        if (dirText(s, dir, short: true).isNotEmpty) TextSpan(text: '  ${dirText(s, dir, short: true)}', style: TextStyle(fontSize: 12, color: on ? kBlue : kSub)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    if (pins.contains(s.id)) const TextSpan(text: '★ '),
                    if (s.no.isNotEmpty) ...[stopNoSpan(s.no, size: 10.5), const TextSpan(text: '  ')],
                    TextSpan(text: distText(meters(c.pos, s.pos))),
                  ]),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 11, color: kSub),
                ),
              ])),
              ]),
            ),
          );
        },
      ),
    );
  }

  // 12-11 대표님: 상세 화면은 박스 없이 (박스 속 박스가 복잡하고 폭을 잃음) — 홈 위젯만 박스
  Widget _stopCard(Stop s) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 0, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1, left: 2), child: BusStopSign(height: 26)), // 12-15 대표님: 위치 핀 대신 정류장 표지판
            const SizedBox(width: 9),
            Expanded(
              child: Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.7, height: 1.25)),
            ),
            // 12-15 대표님 「별표가 뭔지 알까?」 → 별 밑에 작은 이름표 (누르면 이 정류장이 늘 먼저 나옴)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _pin(s),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(pins.contains(s.id) ? Icons.star_rounded : Icons.star_outline_rounded, size: 24, color: pins.contains(s.id) ? kBlue : kSub),
                  Text(pins.contains(s.id) ? '고정됨' : '자주 타요', style: TextStyle(fontSize: 10, height: 1.2, fontWeight: FontWeight.w600, color: pins.contains(s.id) ? kBlue : kSub)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: BusDotLine([
              if (_side(s).isNotEmpty) TextSpan(text: _side(s), style: const TextStyle(color: kBlue, fontWeight: FontWeight.w800)),
              if (dirText(s, toward).isNotEmpty) TextSpan(text: dirText(s, toward), style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
              if (s.no.isNotEmpty) stopNoSpan(s.no, size: 12), // 12-15 대표님: 위 정류장 고르기와 똑같이 「정류장 번호」 글자 없이 테두리만
              TextSpan(children: [
                TextSpan(text: '$_from '),
                TextSpan(text: distText(meters(c.pos, s.pos)), style: const TextStyle(color: kBlue, fontWeight: FontWeight.w800)),
              ]),
            ], size: 12.5),
          ),
          const SizedBox(height: 12),
          _whereMap(s),
          // 12-17 22:30 대표님 「지도 밑 선 빼고 지도를 조금이라도 크게」: 구분선 없애고 그 자리만큼 지도 키움 (170 → 200)
          const SizedBox(height: 12),
          _refreshRow(),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.only(right: 8), child: _arrivals(s)),
        ]),
      );

  // 12-17 대표님 추천안: 정류장 카드 위에 「타는 곳」 작은 지도 — 고른 정류장과 길 건너 같은 이름 정류장, 기준(단지) 자리.
  //  처음(아직 「자주 타요」로 고정 안 한 정류장)엔 지도를 펼쳐 두고, 고정한 정류장은 한 줄로 접음 (매일 타는 사람은 시간만 빨리)
  //  누르면 송도는 3D 버스 지도, 다른 곳은 앱 지도
  final Set<String> _mapOpen = {};
  Widget _whereMap(Stop s) {
    final same = stops.where((x) => x.id != s.id && x.name == s.name && meters(x.pos, s.pos) < 250).toList();
    final open = !pins.contains(s.id) || _mapOpen.contains(s.id);
    final label = _songdo3d ? '3D로 크게 보기' : '지도로 크게 보기';
    if (!open) {
      return InkWell(
        onTap: () => setState(() => _mapOpen.add(s.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: const [
            Icon(Icons.place_outlined, size: 16, color: kBlue),
            SizedBox(width: 4),
            Text('타는 곳 지도 보기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue)),
            Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
          ]),
        ),
      );
    }
    final mid = LatLng((s.pos.latitude * 2 + c.pos.latitude) / 3, (s.pos.longitude * 2 + c.pos.longitude) / 3);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 200,
          child: Stack(children: [
            // 작은 지도는 손으로 움직이지 않게 (화면 스크롤과 엉킴) — 누르면 크게
            if (bus3dOk(s.pos, city: s.city))
              Bus3dView(
                key: ValueKey('where3d-${s.id}'),
                url: 'https://needzkok.com/bus3d.html?e=1&c=${s.city}&lat=${s.pos.latitude.toStringAsFixed(5)}&lng=${s.pos.longitude.toStringAsFixed(5)}'
                    '&s=${Uri.encodeComponent(s.id)}&sy=${s.pos.latitude.toStringAsFixed(6)}&sx=${s.pos.longitude.toStringAsFixed(6)}&sn=${Uri.encodeComponent(s.name)}',
              )
            else
            IgnorePointer(
              child: DongneMap(
                key: ValueKey('where-${s.id}'),
                center: mid,
                zoom: 17.4,
                icon: 'bus',
                names: true,
                pick: s.id,
                points: [
                  MapPoint(id: s.id, name: same.isEmpty ? '여기서 타요' : '여기서 타요 · ${_side(s)}', sub: '', pos: s.pos),
                  for (final x in same) MapPoint(id: x.id, name: '${_side(x)} · 반대 방향', sub: '', pos: x.pos),
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(onTap: () {
                  picked = s; // 앱 지도로 열 때도 이 정류장이 골라진 채로
                  _toggleMap();
                }),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(5)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.open_in_full_rounded, size: 13, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
                  ]),
                ),
              ),
            ),
            if (pins.contains(s.id))
              Positioned(
                right: 6,
                top: 6,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _mapOpen.remove(s.id)),
                    child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 16, color: kSub)),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  // 12-15 대표님: 「27초 전 갱신 | 3초 뒤 새로고침」 글자가 계속 바뀌어 복잡 → 글자 없이 칸이 착착 차오르는 막대 + 새로고침 단추
  Widget _refreshRow() => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Row(children: [
          // 12-17: 돌아가는 화살표 그림도 막대와 같은 말이라 뺌 — 받는 중일 때만 작은 동그라미
          if (fetching) ...[
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.4)),
            const SizedBox(width: 8),
          ],
          Expanded(child: RefreshTicks(ago: at == null ? 0 : _ago, total: _gap, busy: fetching)),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: fetching ? null : _fetch,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('새로고침'),
            style: OutlinedButton.styleFrom(
              foregroundColor: kBlue,
              side: const BorderSide(color: Color(0xFFC8F2DA)),
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      );

  Widget _arrivals(Stop s) {
    final a = arr;
    final retrying = _fails > 0 && _fails <= kArrRetry.length; // 12-15: 다시 묻는 중엔 오류 대신 「다시 불러오는 중」
    if (a == null) {
      if (fetching || retrying || at == null && lastErr == BusErr.none) {
        return Padding(
          padding: const EdgeInsets.all(26),
          child: Column(children: [
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
            if (_fails > 0) ...[
              const SizedBox(height: 10),
              const Text('정부 버스 서버가 늦게 답해서 다시 불러오고 있어요', textAlign: TextAlign.center, style: T.small),
            ],
          ]),
        );
      }
      return _note(errText(lastErr), lastErr == BusErr.gov ? kGovNote : '잠시 뒤 새로고침해 주세요.');
    }
    if (a.isEmpty) return _note(noArrTitle, noArrSub);
    final rows = byRoute(a);
    return Column(children: [
      // 12-15: 지난 정보로 어림해 보여 줄 때는 작게 알림 (새로 받으면 사라짐)
      if (_stale)
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 2),
          child: Row(children: [
            SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.4)),
            SizedBox(width: 7),
            Expanded(child: Text('지난 정보로 어림한 시간이에요 · 새 정보를 불러오는 중', style: TextStyle(fontSize: 11.5, color: kSub))),
          ]),
        ),
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) Container(height: 1, color: kLine), // 12-11: 줄마다 박스 대신 가는 선
        _ArrCard(r: rows[i], gone: _ago, onTap: () => openRoute(context, s, rows[i].first)),
      ],
    ]);
  }

  Widget _note(String t, String sub) => Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: kLine)),
        child: Column(children: [
          Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(sub, textAlign: TextAlign.center, style: T.small),
        ]),
      );

  // 12-11: 바탕색 상자 빼고 글만
  Widget _notice() => const Padding(
        padding: EdgeInsets.fromLTRB(2, 0, 0, 0),
        child: Row(children: [
          Icon(Icons.info_outline_rounded, size: 18, color: kSub),
          SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('지금 이 정류장으로 오고 있는 버스만 보여요.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3)),
              SizedBox(height: 2),
              Text('노선을 누르면 지나는 정류장과 버스 위치를 볼 수 있어요.  |  국토교통부 TAGO 자료', style: T.tiny),
            ]),
          ),
        ]),
      );

  // 먼저 오는 노선 정보
  Widget _routeCard(Stop s, Arrival a, RouteInfo i) {
    Widget head(IconData ic, String t) => Row(children: [
          Icon(ic, size: 20, color: kBlue),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ]);
    const v = TextStyle(fontSize: 12.5, color: kInk, height: 1.35);
    const b = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.2);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => openRoute(context, s, a),
      child: Container(
        // 12-11: 박스 빼고 위에 옅은 녹색 굵은 선으로 구간만 나눔 (지하철 화면과 같게)
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFDDEFE3), width: 3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 0, 12),
            child: Row(children: [
              Container(
                width: 34,
                height: 24,
                decoration: BoxDecoration(gradient: kBusGrad, borderRadius: BorderRadius.circular(4)),
                child: const Icon(Icons.route_outlined, size: 17, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('${a.routeNo}번 노선 정보', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
              const Icon(Icons.chevron_right_rounded, size: 24, color: kSub),
            ]),
          ),
          Container(height: 1, color: kLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 0, 16),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 5,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    head(Icons.alt_route_rounded, '운행구간'),
                    const SizedBox(height: 8),
                    Text('${i.start} ↔ ${i.end}', maxLines: 2, overflow: TextOverflow.ellipsis, style: v),
                  ]),
                ),
                const VerticalDivider(width: 22, thickness: 1, color: kLine),
                Expanded(
                  flex: 4,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    head(Icons.schedule_rounded, '운행시간'),
                    const SizedBox(height: 8),
                    Text.rich(TextSpan(children: [
                      const TextSpan(text: '첫차 ', style: v),
                      TextSpan(text: i.first.isEmpty ? '-' : i.first, style: b),
                    ])),
                    Text.rich(TextSpan(children: [
                      const TextSpan(text: '막차 ', style: v),
                      TextSpan(text: i.last.isEmpty ? '-' : i.last, style: b),
                    ])),
                  ]),
                ),
                const VerticalDivider(width: 22, thickness: 1, color: kLine),
                Expanded(
                  flex: 3,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    head(Icons.timer_outlined, '배차간격'),
                    const SizedBox(height: 8),
                    Text(i.gap.isEmpty ? '-' : i.gap, style: b),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  // ---------------- 지도 + 아래 창 (대표님 11-25) ----------------
  // 열자마자 가까운 정류장 2곳(양방향) 도착 정보가 아래 창에. 지도 정류장은 작은 버스 아이콘만, 누르면 이름·방면
  Widget _mapWidget() => DongneMap(
          center: c.pos,
          zoom: 16.6,
          icon: 'bus',
          names: false,
          pick: picked?.id,
          onPick: _pickOnMap,
          points: [
            for (final s in stops)
              MapPoint(
                id: s.id,
                name: s.name,
                sub: [if (_side(s).isNotEmpty) _side(s), if (dirText(s, towardMap[s.id] ?? '', short: true).isNotEmpty) dirText(s, towardMap[s.id] ?? '', short: true), distText(meters(c.pos, s.pos))].join(' · '),
                pos: s.pos,
              ),
          ],
        );

  // 태블릿(넓은 화면): 왼쪽 창 · 오른쪽 지도
  Widget _mapPanelWide() => LayoutBuilder(builder: (context, box) => Row(children: [
        SizedBox(width: (box.maxWidth * 0.42).clamp(360.0, 460.0), child: Container(color: kBg, child: _panel(top: 14))),
        Container(width: 1, color: kLine),
        Expanded(child: _mapWidget()),
      ]));

  Widget _panel({double top = 10}) {
    return RefreshIndicator(
      onRefresh: _refreshShown,
      child: ListView(padding: EdgeInsets.fromLTRB(kPad, top, kPad, 28), children: _panelItems()),
    );
  }

  Future<void> _refreshShown() async {
    await Future.wait([for (final s in _shown) _fetchOne(s)]);
  }

  List<Widget> _panelItems() {
    final shown = _shown;
    final t = shown.map((s) => atOf[s.id]).whereType<DateTime>().fold<DateTime?>(null, (m, x) => m == null || x.isBefore(m) ? x : m);
    final left = t == null ? _refreshSec : (_refreshSec - DateTime.now().difference(t).inSeconds).clamp(0, _refreshSec);
    final anyBusy = shown.any((s) => busy.contains(s.id));
    return [
        // 12-13 대표님: 「어디로 가세요?」 길찾기 칸 다시 넣음 (통합 길찾기 — 버스·지하철 함께)
        const SizedBox(height: 4),
        GoBar(c: c),
        const SizedBox(height: 12),
        Row(children: [
          if (picked != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _pickOnMap(null),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(2, 6, 8, 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.chevron_left_rounded, size: 20, color: kBlue),
                  Text('가까운 정류장', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kBlue)),
                ]),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(c.isHere ? '지금 있는 곳 가까운 정류장' : (c.isHome ? '집 앞 가까운 정류장' : '단지 앞 가까운 정류장'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
            ),
          const Spacer(),
          if (anyBusy)
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))
          else
            SizedBox(width: 70, child: RefreshTicks(ago: _refreshSec - left, total: _refreshSec, h: 5)), // 12-15 글자 대신 막대
        ]),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (w, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: w),
          ),
          child: Column(
            key: ValueKey(shown.map((s) => s.id).join(',')),
            children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _stopBlock(shown[i]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('지도의 버스 아이콘을 누르면 그 정류장 도착 정보가 보여요  ·  국토교통부 TAGO', textAlign: TextAlign.center, style: T.tiny),
    ];
  }

  // 정류장 한 곳: 이름 · 방면 · 거리 / 버스별 한 줄 「103 · 3분 후 · 2정거장 전」
  Widget _stopBlock(Stop s) {
    final a = arrOf[s.id];
    final gone = atOf[s.id] == null ? 0 : DateTime.now().difference(atOf[s.id]!).inSeconds;
    final tw = towardMap[s.id] ?? '';
    Widget body;
    if (a == null) {
      body = busy.contains(s.id) || atOf[s.id] == null
          ? const BusSlow(child: Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))))
          : BusGovNote(errText(lastErr), sub: lastErr == BusErr.noKey ? null : kGovNote, margin: const EdgeInsets.only(bottom: 10));
    } else if (a.isEmpty) {
      body = _quiet(noArrTitle);
    } else {
      final rows = byRoute(a);
      body = Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEFF2F6)),
          _busLine(s, rows[i].first, gone),
        ],
      ]);
    }
    return Container(
      decoration: cardBox(),
      padding: const EdgeInsets.fromLTRB(0, 13, 0, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: LineIconBus()),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.25)),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(children: [
                  if (_side(s).isNotEmpty) TextSpan(text: '${_side(s)}  ·  ', style: const TextStyle(color: kBlue, fontWeight: FontWeight.w800)),
                  if (dirText(s, tw, short: true).isNotEmpty) TextSpan(text: dirText(s, tw, short: true), style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
                  if (dirText(s, tw, short: true).isNotEmpty) const TextSpan(text: '  ·  '),
                  TextSpan(text: '$_from ${distText(meters(c.pos, s.pos))}'),
                  if (s.no.isNotEmpty) ...[const TextSpan(text: '  '), stopNoSpan(s.no)],
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: kSub, height: 1.3),
              ),
            ]),
          ),
          IconButton(
            tooltip: pins.contains(s.id) ? '고정 풀기' : '자주 타는 정류장으로 고정',
            visualDensity: VisualDensity.compact,
            onPressed: () => _pin(s),
            icon: Icon(pins.contains(s.id) ? Icons.push_pin_rounded : Icons.push_pin_outlined, size: 19, color: pins.contains(s.id) ? kBlue : kMute),
          ),
        ]),
        const SizedBox(height: 6),
        Padding(padding: const EdgeInsets.only(right: 10), child: body),
      ]),
    );
  }

  Widget _quiet(String t) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFFF6F9F7), borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: const TextStyle(fontSize: 12.5, color: kSub, fontWeight: FontWeight.w600)),
      );

  Widget _busLine(Stop s, Arrival a, int gone) {
    final secs = (a.secs - gone).clamp(0, 99999);
    final soon = secs <= 120 || a.left <= 1;
    final col = busTypeColor(a.type);
    final fav = favs.contains('${s.city}/${a.routeId}');
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: () => openRoute(context, s, a),
      child: SizedBox(
        height: 48,
        child: Row(children: [
          Container(
            constraints: const BoxConstraints(minWidth: 58),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: col), borderRadius: BorderRadius.circular(6)),
            child: Text(a.routeNo, maxLines: 1, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: col, letterSpacing: -0.3, height: 1.2)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: soon ? '곧 도착' : '${(secs / 60).ceil()}분 후', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: soon ? const Color(0xFFE5484D) : kBlue, letterSpacing: -0.4)),
                TextSpan(text: '  ·  ${a.leftText}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF5A6475))),
                if (a.lowFloor) const TextSpan(text: '  ·  저상', style: TextStyle(fontSize: 11.5, color: kSub)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: fav ? '즐겨찾기 풀기' : '즐겨찾기 버스로 고정 (홈에 이 버스만)',
            visualDensity: VisualDensity.compact,
            onPressed: () => _fav(s, a),
            icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: fav ? const Color(0xFFFFB020) : const Color(0xFFB4BCC9)),
          ),
        ]),
      ),
    );
  }
}

// 정류장 머리 작은 정류장(쉼터) 그림 — 버스 그림은 달리는 버스에만
class LineIconBus extends StatelessWidget {
  const LineIconBus({super.key});
  @override
  Widget build(BuildContext context) => Image.asset('assets/art/bus_stop.png', width: 36, height: 36, filterQuality: FilterQuality.medium); // 정류장 = 대표님 쉼터 그림 (11-26)
}

// 노선 하나 도착 카드: 파란 번호 칸 | 도착 예정 큰 분 · 남은 정거장 막대
class _ArrCard extends StatelessWidget {
  final RouteArrivals r;
  final int gone; // 마지막으로 불러온 뒤 지난 초 (화면에서 줄여 보여 줌)
  final VoidCallback onTap;
  const _ArrCard({required this.r, required this.gone, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final a = r.first;
    final secs = (a.secs - gone).clamp(0, 99999);
    final soon = secs <= 120 || a.left <= 1;
    final mins = (secs / 60).ceil();
    final n = r.next;
    // 막대: 30정거장 전부터 정류장까지
    final prog = (1 - a.left / 30).clamp(0.04, 1.0);
    // 홈 카드와 같은 모양 (대표님 11-24): 왼쪽 작은 노선 알약 · 가운데 막대 · 오른쪽 도착 시간 알약
    final col = busTypeColor(a.type);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
        child: Row(children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            // 12-15 대표님: 홈과 같은 버스 모양, 번호 길이와 상관없이 크기 같게 (긴 번호는 글자가 줄어듦)
            BusNoBadge(a.routeNo, col, scale: 1.3),
            const SizedBox(height: 3),
            Text(routeTypeShort(a.type) + (a.lowFloor ? '·저상' : ''), style: const TextStyle(fontSize: 10.5, color: kSub)),
          ]),
          const SizedBox(width: 12),
          Expanded(child: _Track(p: prog, label: n == null ? a.leftText : '${a.leftText} · 다음 ${(n.secs / 60).ceil()}분')),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            decoration: BoxDecoration(color: const Color(0xFFF1FCF6), borderRadius: BorderRadius.circular(7)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.directions_bus_rounded, size: 15, color: Color(0xFF45815E)),
              const SizedBox(width: 5),
              Text(soon ? '곧 도착' : '$mins분', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: kBlue)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, size: 20, color: kSub),
        ]),
      ),
    );
  }
}


class _Track extends StatelessWidget {
  final double p;
  final String label;
  const _Track({required this.p, required this.label});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final x = (w * p - 12).clamp(0.0, w - 24);
        return SizedBox(
          height: 40,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 0,
              right: 0,
              top: 18,
              child: Container(height: 6, decoration: BoxDecoration(color: const Color(0xFFE1F6EA), borderRadius: BorderRadius.circular(3))),
            ),
            Positioned(
              left: 0,
              top: 18,
              child: Container(width: (w * p).clamp(8.0, w), height: 6, decoration: BoxDecoration(color: const Color(0xFF6BDB9A), borderRadius: BorderRadius.circular(3))),
            ),
            Positioned(left: x, top: 0, child: const Icon(Icons.directions_bus_filled_rounded, size: 18, color: kBlue)),
            Positioned(left: 0, right: 0, top: 26, child: Text(label, textAlign: TextAlign.center, style: T.tiny)),
          ]),
        );
      });
}

// ---------------- 노선 화면 (route_page.dart) ----------------
// 12-17 19시 대표님 「도착 줄을 눌러 나오는 노선 지도(2D)를 3D 지도로」: 송도 정류장이면 노선 화면을 깔아 두고 그 위에 3D 버스 지도를 바로 엶
//   (3D 지도에서 ‹ 를 누르면 밑에 깔린 노선 화면 — 도착알림·즐겨찾기 — 으로 돌아옴). 지도는 그 정류장 둘레, 오는 버스 위주
bool busSongdo3d(LatLng p) => p.latitude > 37.35 && p.latitude < 37.43 && p.longitude > 126.60 && p.longitude < 126.70;
// 12-18 대표님 「부산쪽은 버스 3D」: 3D로 여는 도시를 앱에 박지 않고 니즈콕 서버 목록으로 — {"cities":[21, …]} (TAGO 도시 코드)
Set<int> _bus3dCities = {};
Future<void>? _bus3dLoad;
DateTime _bus3dAt = DateTime(2000);
// 12-19 안정화: 앱을 켜 둔 채로 새 도시가 켜져도 반영되게 — 30분마다 다시 받음 (휴대폰 보관도 1시간)
Future<void> loadBus3dCities() {
  if (_bus3dLoad != null && DateTime.now().difference(_bus3dAt) < const Duration(minutes: 30)) return _bus3dLoad!;
  _bus3dAt = DateTime.now();
  return _bus3dLoad = getJsonKept('${dataBase}bus/3d.json', const Duration(hours: 1)).then((j) {
    final l = j is Map ? j['cities'] : null;
    if (l is List) _bus3dCities = {for (final x in l) if (x is num) x.toInt()};
  }).catchError((_) {});
}
bool bus3dOk(LatLng p, {int city = 0}) {
  loadBus3dCities();
  return busSongdo3d(p) || (city > 0 && _bus3dCities.contains(city));
}
void openBus3dRoute(Stop s, String routeNo, {bool follow = true}) => openUrl(
    'https://needzkok.com/bus3d.html?lat=${s.pos.latitude.toStringAsFixed(5)}&lng=${s.pos.longitude.toStringAsFixed(5)}'
    '&c=${s.city}&s=${Uri.encodeComponent(s.id)}&sy=${s.pos.latitude.toStringAsFixed(6)}&sx=${s.pos.longitude.toStringAsFixed(6)}&sn=${Uri.encodeComponent(s.name)}&r=${Uri.encodeComponent(routeNo)}${follow ? '&f=1' : ''}',
    inApp: true);
// 12-17 19:40 대표님 「곧 도착·4분 줄을 누르면 노선이 아니라 그 버스가 근처로 오는 게 바로 보여야」: 송도는 노선 화면 없이 3D 지도만 — 우리 정류장과 오는 버스를 따라가며 보여 줌
Future<void> openRoute(BuildContext context, Stop s, Arrival a) async {
  if (bus3dOk(s.pos, city: s.city)) {
    openBus3dRoute(s, a.routeNo);
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BusRoutePage(stop: s, arrival: a)));
}

// 다른 기능 화면에서 이 정류장 상세를 바로 열 때
void openBusStop(BuildContext context, Complex c, Stop s) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BusPage(complex: c, startStop: s.id)));
