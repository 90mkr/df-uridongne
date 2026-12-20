// 「어디로 가세요?」 대중교통 길찾기 (대표님 11-26) — 이 폴더는 단지 앞 버스 담당 방만 고침
// (12-13) 도착지를 고르면 먼저 앱 안 경로(route_find.dart: 카카오 경로 + 실시간 도착), 거기서 「지도 앱에서 보기」로 카카오맵·네이버 지도의 대중교통 길찾기를 출발(우리 단지 또는 지금 내 위치)·도착이 채워진 채로 연다.
// 자주 가는 곳은 이 휴대폰에 저장 (장소 이름·좌표 몇 개 — 사용자가 직접 고른 즐겨찾기).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data.dart';
import '../../core/kk.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/icons.dart';
import '../../core/back_nav.dart';
import '../../core/nav.dart';
import 'route_find.dart';

class GoPlace {
  final String name, addr, pid;
  final double lat, lng;
  const GoPlace(this.name, this.addr, this.lat, this.lng, {this.pid = ''});
  Map toJson() => {'n': name, 'a': addr, 'y': lat, 'x': lng, 'p': pid};
  static GoPlace? from(dynamic m) {
    if (m is! Map) return null;
    final y = (m['y'] as num?)?.toDouble(), x = (m['x'] as num?)?.toDouble();
    if (y == null || x == null) return null;
    return GoPlace('${m['n'] ?? ''}', '${m['a'] ?? ''}', y, x, pid: '${m['p'] ?? ''}');
  }
}

const _favKey = 'bus.goPlaces';
const _appKey = 'bus.goApp';

Future<List<GoPlace>> loadGoPlaces() async {
  try {
    final j = jsonDecode(await prefGet(_favKey) ?? '[]');
    return [for (final m in (j as List)) if (GoPlace.from(m) case final p?) p];
  } catch (_) {
    return [];
  }
}

Future<void> _saveGoPlaces(List<GoPlace> l) => prefSet(_favKey, jsonEncode([for (final p in l) p.toJson()]));

double _km(double la1, double lo1, double la2, double lo2) {
  const r = 6371.0;
  final dLa = (la2 - la1) * math.pi / 180, dLo = (lo2 - lo1) * math.pi / 180;
  final a = math.pow(math.sin(dLa / 2), 2) + math.cos(la1 * math.pi / 180) * math.cos(la2 * math.pi / 180) * math.pow(math.sin(dLo / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

String _dist(double km) => km < 1 ? '${(km * 1000).round()}m' : '${km < 10 ? km.toStringAsFixed(1) : km.round()}km';

// 대중교통 길찾기 열기 — fromHere: 출발을 「지금 내 위치」로 (지도 앱이 위치를 잡음)
Future<void> openTransit(BuildContext context, Complex c, GoPlace to, {bool fromHere = false, bool reverse = false}) async {
  final saved = await prefGet(_appKey) ?? '';
  if (!context.mounted) return;
  if (saved.isNotEmpty && (saved != 'apple' || isIOS)) return _launchTransit(saved, c, to, fromHere: fromHere, reverse: reverse);
  var keep = true;
  await showSheet(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('어느 지도로 길찾기 할까요?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          const SizedBox(height: 3),
          Text('버스·지하철 길찾기 · 도착 ${reverse ? c.name : to.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kSub)),
          const SizedBox(height: 16),
          Row(children: [
            for (final (i, a) in [
              if (isIOS) ('apple', '지도', const Color(0xFF34AADC)),
              ('kakao', '카카오맵', const Color(0xFFFFCD00)),
              ('naver', '네이버 지도', const Color(0xFF03C75A)),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    if (keep) prefSet(_appKey, a.$1);
                    Navigator.pop(ctx);
                    _launchTransit(a.$1, c, to, fromHere: fromHere, reverse: reverse);
                  },
                  child: Container(
                    height: 64,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: kLine)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: a.$3, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Text(a.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => set(() => keep = !keep),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Icon(keep ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 19, color: keep ? kBlue : kMute),
                const SizedBox(width: 6),
                const Text('다음부터 이 지도로 바로 열기', style: TextStyle(fontSize: 13, color: kSub)),
              ]),
            ),
          ),
        ]),
      ),
    ),
  );
}

Future<void> _launchTransit(String app, Complex c, GoPlace to, {bool fromHere = false, bool reverse = false}) async {
  // reverse: 그곳 → 우리 단지 (집으로 돌아오기)
  // 12-13 대표님 화면: 「지금 내 위치」 출발이면 지도 앱이 자동차 길로 열림 — 내 위치 좌표를 알면 출발로 넣어 늘 대중교통으로
  final here = fromHere && !reverse ? myPos.value : null;
  final sName = here != null ? '내 위치' : (reverse ? to.name : c.name);
  final sLat = here?.latitude ?? (reverse ? to.lat : c.lat), sLng = here?.longitude ?? (reverse ? to.lng : c.lng);
  final dName = reverse ? c.name : to.name, dLat = reverse ? c.lat : to.lat, dLng = reverse ? c.lng : to.lng;
  final useStart = !fromHere || here != null;
  final sn = Uri.encodeComponent(sName), dn = Uri.encodeComponent(dName);
  final web = useStart
      ? 'https://map.kakao.com/link/by/traffic/$sn,$sLat,$sLng/$dn,$dLat,$dLng'
      : 'https://map.kakao.com/link/by/traffic/$dn,$dLat,$dLng'; // 출발을 모르면 도착만 — 그래도 대중교통으로
  if (kIsWeb) return openUrl(web);
  if (app == 'apple' &&
      await openAppleMaps(appleMapsRoute(dLat: dLat, dLng: dLng, dName: dName, sLat: useStart ? sLat : null, sLng: useStart ? sLng : null, mode: 'r'))) {
    return;
  }
  final scheme = app == 'naver'
      ? 'nmap://route/public?${useStart ? 'slat=$sLat&slng=$sLng&sname=$sn&' : ''}dlat=$dLat&dlng=$dLng&dname=$dn&appname=kr.designfeel.dongne'
      : 'kakaomap://route?${useStart ? 'sp=$sLat,$sLng&' : ''}ep=$dLat,$dLng&by=PUBLICTRANSIT';
  try {
    if (await launchUrl(Uri.parse(scheme), mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await openUrl(web);
}

// 장소 찾기가 안 될 때 지도 앱에서 그 이름으로 찾기 (12-13 대표님)
Future<void> _mapSearch(String q) async {
  if (q.isEmpty) return;
  final enc = Uri.encodeComponent(q);
  final web = 'https://map.kakao.com/link/search/$enc';
  if (kIsWeb) return openUrl(web);
  if ((await prefGet(_appKey) ?? (isIOS ? 'apple' : '')) == 'apple' && await openAppleMaps(appleMapsSearch(q))) return;
  try {
    if (await launchUrl(Uri.parse('kakaomap://search?q=$enc'), mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  try {
    if (await launchUrl(Uri.parse('nmap://search?query=$enc&appname=kr.designfeel.dongne'), mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await openUrl(web);
}

// ---------------- 버스 화면 위 「어디로 가세요?」 칸 ----------------
class GoBar extends StatefulWidget {
  final Complex c;
  const GoBar({super.key, required this.c});
  @override
  State<GoBar> createState() => _GoBarState();
}

class _GoBarState extends State<GoBar> {
  List<GoPlace> favs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await loadGoPlaces();
    if (mounted) setState(() => favs = l);
  }

  Future<void> _open() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GoPage(c: widget.c)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      // 대표님 11-26: 많이 쓸 기능인데 묻혀 보임 → 파란 테두리·조금 더 크게·오른쪽 「길찾기」 파란 단추로 눌러 보이게
      shadowWrap(Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: _open,
          child: Ink(
            height: 54,
            padding: const EdgeInsets.fromLTRB(16, 0, 7, 0),
            decoration: BoxDecoration(
              color: Colors.white, // 바탕은 흰색 그대로 (그림자가 안으로 비쳐 푸르게 보이지 않게)
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: kCardLine), // 12-01: 다른 카드와 같은 가운데 진하기
              boxShadow: kShadow,
            ),
            child: Row(children: [
              const LineIcon('search', size: 30), // 12-01 대표님: 돋보기도 입체로
              const SizedBox(width: 8),
              const Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('어디로 가세요?', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2, color: kInk)),
                  Text('버스·지하철 길찾기', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: kSub, height: 1.3)),
                ]),
              ),
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                // 12-01 대표님: 꽉 찬 녹색은 너무 튐 → 약국 전화 단추처럼 흰 바탕 + 옅은 테두리 (칸 전체가 눌리니 단추는 표시만)
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('길찾기', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.3)),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18, color: kBlue),
                ]),
              ),
              const HomeMore(), // 12-20 홈 카드 ⋮
            ]),
          ),
        ),
      )),
      if (favs.isNotEmpty) ...[
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: favs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) => _Chip(favs[i].name, onTap: () => findRoute(context, widget.c, favs[i])),
          ),
        ),
      ],
    ]);
  }
}

class _Chip extends StatelessWidget {
  final String t;
  final VoidCallback onTap;
  const _Chip(this.t, {required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kLine)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.star_rounded, size: 14, color: Color(0xFFF5B400)),
            const SizedBox(width: 4),
            Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

// ---------------- 찾기 화면 ----------------
class GoPage extends StatefulWidget {
  final Complex c;
  const GoPage({super.key, required this.c});
  @override
  State<GoPage> createState() => _GoPageState();
}

class _GoPageState extends State<GoPage> {
  final q = TextEditingController();
  Timer? _t;
  List<GoPlace> found = [];
  List<GoPlace> favs = [];
  bool busy = false, fromHere = false, searched = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    loadGoPlaces().then((l) => mounted ? setState(() => favs = l) : null);
  }

  @override
  void dispose() {
    _t?.cancel();
    q.dispose();
    super.dispose();
  }

  void _typed(String v) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 350), () => _search(v));
  }

  Future<void> _search(String v) async {
    final s = v.trim();
    final my = ++_seq;
    if (s.isEmpty) {
      setState(() {
        found = [];
        searched = false;
      });
      return;
    }
    setState(() => busy = true);
    final docs = await kkAll('keyword', {'query': s, 'x': '${widget.c.lng}', 'y': '${widget.c.lat}', 'sort': 'accuracy'}, pages: 1);
    if (!mounted || my != _seq) return;
    setState(() {
      busy = false;
      searched = true;
      found = [
        for (final d in docs)
          if (double.tryParse('${d['y']}') != null)
            GoPlace('${d['place_name'] ?? ''}', '${(d['road_address_name'] ?? '').toString().isNotEmpty ? d['road_address_name'] : d['address_name'] ?? ''}',
                double.parse('${d['y']}'), double.parse('${d['x']}'),
                pid: '${d['id'] ?? ''}')
      ];
    });
  }

  bool _isFav(GoPlace p) => favs.any((f) => (p.pid.isNotEmpty && f.pid == p.pid) || (f.name == p.name && (f.lat - p.lat).abs() < 1e-4));

  Future<void> _toggleFav(GoPlace p) async {
    final l = [...favs];
    if (_isFav(p)) {
      l.removeWhere((f) => (p.pid.isNotEmpty && f.pid == p.pid) || (f.name == p.name && (f.lat - p.lat).abs() < 1e-4));
    } else {
      l.insert(0, p);
      if (l.length > 12) l.removeLast();
    }
    await _saveGoPlaces(l);
    if (mounted) setState(() => favs = l);
  }

  static const _quick = [
    ('지하철역', 'subway'),
    ('버스터미널', 'terminal'),
    ('공항', 'airport'),
    ('대학병원', 'hospital'),
    ('시청', 'cityhall'),
    ('구청', 'office'),
    ('기차역', 'train'),
    ('대형마트', 'mart'),
  ];

  void _quickFind(String k) {
    q.text = k;
    setState(() {});
    _search(k);
  }

  @override
  Widget build(BuildContext context) {
    final typing = q.text.trim().isNotEmpty;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final imgH = w * 560 / 1344; // 12-01: 입체 애니메이션풍 교통 마을 그림
        final cardTop = math.max(top + 84, imgH * 0.86); // 그림(버스·터미널)이 카드에 가리지 않게 그 아래부터 // 12-01 대표님: 위로 쏠림 → 제목·카드 조금 내림
        return Stack(children: [
          // 하늘 그림 머리 (아래쪽은 흰색으로 이어져 경계 없음)
          Positioned(top: 0, left: 0, right: 0, child: Opacity(opacity: 0.85, child: Image.asset('assets/art/go_head.jpg', width: w, fit: BoxFit.fitWidth))),
          Positioned(
            top: top + 18,
            left: 4,
            right: 4,
            child: Row(children: [
              const PillHead('어디로 가세요?', inset: 4),
            ]),
          ),
          Positioned.fill(
            top: cardTop,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(children: [
                  Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: _routeCard()),
                  Expanded(child: typing ? _results() : _home()),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  // 「집으로」: 출발은 지금 내 위치, 도착은 우리 집(저장한 단지)
  Future<void> _goHome() async {
    final h = complex.value;
    if (h == null) return;
    setState(() => fromHere = true);
    final p = await myLocation() ?? myPos.value; // 내 위치를 아직 못 잡았으면 이때 잡음
    if (!mounted) return;
    if (p == null) {
      toast(context, '지금 내 위치를 찾지 못했어요. 휴대폰 위치 사용을 켜 주세요');
      return;
    }
    await findRoute(context, widget.c, GoPlace(h.name, h.addr, h.lat, h.lng), fromHere: true);
  }

  // 출발 · 도착 카드
  Widget _routeCard() => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: const Color(0xFFE6F2EB)),
          boxShadow: const [BoxShadow(color: Color(0x1A289857), blurRadius: 24)],
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              const Icon(Icons.location_on_rounded, size: 24, color: kBlue),
              const SizedBox(width: 6),
              const Text('출발', style: TextStyle(fontSize: 13, color: kSub)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(fromHere ? '지금 내 위치' : widget.c.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              ),
              const SizedBox(width: 8),
              // 잘 보이는 바꾸기 버튼 (대표님 11-26)
              Material(
                color: fromHere ? kBlue : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: BorderSide(color: kBlue.withValues(alpha: fromHere ? 1 : 0.7))),
                child: InkWell(
                  customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                  onTap: () => setState(() => fromHere = !fromHere),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(11, 7, 14, 7),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(fromHere ? Icons.apartment_rounded : Icons.near_me_rounded, size: 16, color: fromHere ? Colors.white : kBlue),
                      const SizedBox(width: 5),
                      Text(fromHere ? '우리 단지로' : '내 위치로 바꾸기',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: fromHere ? Colors.white : kBlue, letterSpacing: -0.2)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          Container(height: 1, color: const Color(0xFFEDF0F4), margin: const EdgeInsets.symmetric(horizontal: 14)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 6, 2),
            child: Row(children: [
              const Icon(Icons.location_on_rounded, size: 24, color: Color(0xFFEF4F4F)),
              const SizedBox(width: 6),
              const Text('도착', style: TextStyle(fontSize: 13, color: kSub)),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: q,
                  onChanged: (v) {
                    setState(() {});
                    _typed(v);
                  },
                  onSubmitted: _search,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    hintText: '역·병원·가게·주소 찾기',
                    hintStyle: TextStyle(fontSize: 15, color: kMute, fontWeight: FontWeight.w400),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (busy)
                const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6)))
              else if (q.text.isEmpty && complex.value != null)
                // 12-15 대표님: 어디 갔다가 집으로 갈 때 — 도착칸에 「집으로」 한 번에 (지금 내 위치 → 우리 집 단지)
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 4),
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: BorderSide(color: kBlue.withValues(alpha: 0.7))),
                    child: InkWell(
                      customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      onTap: _goHome,
                      child: const Padding(
                        padding: EdgeInsets.fromLTRB(11, 7, 14, 7),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.home_rounded, size: 16, color: kBlue),
                          SizedBox(width: 5),
                          Text('집으로', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.2)),
                        ]),
                      ),
                    ),
                  ),
                )
              else if (q.text.isNotEmpty)
                IconButton(
                  onPressed: () {
                    q.clear();
                    _search('');
                  },
                  icon: const Icon(Icons.close_rounded, size: 18, color: kMute),
                ),
            ]),
          ),
        ]),
      );

  // 찾기 전: 저장한 곳 · 자주 가는 곳(3D 아이콘) · 안내 띠
  Widget _home() => ListView(padding: const EdgeInsets.fromLTRB(kPad, 34, kPad, 40), children: [
        if (favs.isNotEmpty) ...[
          _title(Icons.star_rounded, '저장한 곳', const Color(0xFFF5B400)),
          const SizedBox(height: 4),
          for (final p in favs) _row(p),
          const SizedBox(height: 22),
        ],
        _title(Icons.location_on_rounded, '자주 가는 곳', kBlue),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, box) {
          final per = box.maxWidth >= 600 ? 8 : 4;
          const gap = 10.0;
          final tw = (box.maxWidth - gap * (per - 1)) / per;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final k in _quick) SizedBox(width: tw, child: _QuickTile(k.$1, 'assets/art/go_${k.$2}.png', onTap: () => _quickFind(k.$1))), // 12-01: 8개 모두 같은 입체 그림 한 벌(힉스필드)
          ]);
        }),
        const SizedBox(height: 34),
        _guide(),
      ]);

  Widget _title(IconData ic, String t, Color c) => Row(children: [
        Icon(ic, size: 24, color: c),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
      ]);

  Widget _guide() => LayoutBuilder(builder: (context, box) {
        final narrow = box.maxWidth < 520;
        const ink = Color(0xFF143723);
        final body = TextStyle(fontSize: narrow ? 12 : 12.5, color: kInk, height: 1.4);
        return Container(
          decoration: BoxDecoration(color: const Color(0xFFEAFAF1), borderRadius: BorderRadius.circular(kRadius)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            Positioned(right: 0, bottom: 0, child: Image.asset('assets/art/go_city.png', height: narrow ? 62 : 86, opacity: const AlwaysStoppedAnimation(0.55))),
            Padding(
              padding: EdgeInsets.fromLTRB(narrow ? 6 : 10, 24, 14, 24),
              child: Row(children: [
                Image.asset('assets/art/go_map.png', width: narrow ? 76 : 100),
                Container(width: 1, height: 64, color: const Color(0xFFCFE8D9), margin: EdgeInsets.symmetric(horizontal: narrow ? 10 : 14)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: narrow ? '가고 싶은 곳을 찾아\n' : '가고 싶은 곳을 찾아 '),
                        TextSpan(text: '‘길찾기’', style: TextStyle(color: kBlue, fontSize: narrow ? 16 : 17.5, fontWeight: FontWeight.w900)),
                        const TextSpan(text: '를 누르면'),
                      ]),
                      style: TextStyle(fontSize: narrow ? 14 : 15, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.3, color: ink),
                    ),
                    const SizedBox(height: 6),
                    Text(narrow ? '카카오맵·네이버 지도에서\n버스·지하철 길이 바로 열려요.' : '카카오맵·네이버 지도에서 버스·지하철 길이 바로 열려요.', style: body),
                    const SizedBox(height: 3),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.star_outline_rounded, size: 15, color: kBlue)),
                      const SizedBox(width: 3),
                      Expanded(child: Text(narrow ? '자주 가는 곳을 저장해\n더 빠르게 이용할 수 있어요.' : '자주 가는 곳을 저장해 더 빠르게 이용할 수 있어요.', style: body)),
                    ]),
                  ]),
                ),
              ]),
            ),
          ]),
        );
      });

  // 찾은 곳
  Widget _results() {
    if (found.isEmpty) {
      // 12-13 대표님: 오류(서버·한도)면 지도 앱으로 — 「지도 앱에서 찾기」 단추를 바로 보여 줌
      final err = searched && !busy && kkLastErr.isNotEmpty;
      return Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 30, kPad, 20),
        child: Column(children: [
          Text(
            searched && !busy ? (err ? '지금은 앱 안에서 장소를 찾을 수 없어요.\n지도 앱에서 바로 찾아 드릴게요.' : '찾는 곳이 없어요. 이름을 조금 다르게 써 보세요.') : '',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: kSub, height: 1.5),
          ),
          if (err) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _mapSearch(q.text.trim()),
              icon: const Icon(Icons.map_outlined, size: 17, color: kInk),
              label: Text('지도 앱에서 「${q.text.trim()}」 찾기', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
              style: OutlinedButton.styleFrom(side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
            ),
            const SizedBox(height: 8),
            Text('(오류: $kkLastErr)', style: const TextStyle(fontSize: 10.5, color: kMute)),
          ],
        ]),
      );
    }
    return ListView(padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 30), children: [
      _title(Icons.search_rounded, '찾은 곳', kBlue),
      const SizedBox(height: 4),
      for (final p in found) _row(p),
    ]);
  }

  Widget _row(GoPlace p) {
    final km = _km(widget.c.lat, widget.c.lng, p.lat, p.lng);
    final fav = _isFav(p);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEDF0F4)))),
      child: Row(children: [
        InkWell(
          onTap: () => _toggleFav(p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 10, 4),
            child: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: fav ? const Color(0xFFF5B400) : kMute),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: () => findRoute(context, widget.c, p, fromHere: fromHere),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              const SizedBox(height: 2),
              Text('${_dist(km)} · ${p.addr}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        // 집으로(그곳 → 우리 단지)
        if (fav && !fromHere)
          _MiniBtn('집으로', primary: false, onTap: () => findRoute(context, widget.c, p, reverse: true)),
        if (fav && !fromHere) const SizedBox(width: 6),
        _MiniBtn('길찾기', onTap: () => findRoute(context, widget.c, p, fromHere: fromHere)),
      ]),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final String t;
  final bool primary;
  final VoidCallback onTap;
  const _MiniBtn(this.t, {required this.onTap, this.primary = true});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? kBlue : Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: primary ? kBlue : kLine),
          ),
          child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: primary ? Colors.white : kInk)),
        ),
      );
}

// 자주 가는 곳 칸 (대표님 3D 아이콘)
class _QuickTile extends StatelessWidget {
  final String t, img;
  final VoidCallback onTap;
  const _QuickTile(this.t, this.img, {required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(0, 15, 0, 14), // 12-01: 칸을 조금 키워 아래 빈 곳 배분 (그림이 커진 만큼 여백 살짝 줄임)
            decoration: cardBox(),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset(img, width: 54, height: 54, filterQuality: FilterQuality.medium), // 12-01 대표님: 110% 크게
              const SizedBox(height: 8),
              FittedBox(fit: BoxFit.scaleDown, child: Text(t, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
            ]),
          ),
        ),
      );
}
