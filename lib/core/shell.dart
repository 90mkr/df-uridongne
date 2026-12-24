// 화면 틀 (본부 방만 고침): 하단 메뉴 다섯 칸 — 단지 홈 · 전화번호부 · 지도 · 생활 도구 · 내 정보
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:quick_actions/quick_actions.dart';

import '../features/registry.dart';
import '../features/bus/go_page.dart' show GoPage;
import '../features/parking/car.dart' show parkHere, loadCar;
import '../features/parking/data.dart' show lotsNear;
import '../features/subway/ride_ctl.dart' show rideRefresh;
import '../features/subway/ride_page.dart' show RidePage, RideMiniBar;
import 'complex_pick.dart';
import 'data.dart';
import 'fb.dart';
import 'feature.dart';
import 'home.dart';
import 'home_widget.dart';
import 'kk.dart' show fixComplexArea;
import 'loc_ask.dart';
import 'here.dart';
import 'home_layout.dart';
import 'back_nav.dart';
import 'map_tab.dart';
import 'me.dart';
import 'theme.dart';
import 'tools_tab.dart';
import 'guide.dart';
import 'home_fit.dart';
import 'home_smart.dart' show countUse;
import 'installstat.dart' show logUse;
import 'push.dart';
import 'remote.dart';
import 'settings_sync.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  int _before = 0; // 지도 열기 전 칸 (뒤로 가면 돌아감)
  bool booting = true;

  @override
  void initState() {
    super.initState();
    _boot();
    mapAsk.addListener(_toMap);
    homeEditAsk.addListener(_toHome);
    homeToolsAsk.addListener(_toTools);
    // 「‹ 이전」 단추·휴대폰 뒤로: 하단바 다른 칸(전화번호부 등)에서는 홈으로 (12-10 대표님)
    goHomeTab = _backTab;
  }

  void _backTab() {
    if (mounted) setState(() => tab = tab == 5 ? _before : 0);
  }

  // 홈 아이콘 줄 끝 「전체 보기」 → 생활 도구 탭
  void _toTools() {
    if (mounted) setState(() => tab = 3);
  }

  // 내 정보의 「홈 편집」 → 홈 탭으로 (홈이 편집 모드로 바뀜)
  void _toHome() {
    if (mounted) setState(() => tab = 0);
  }

  // 다른 화면의 「지도로 보기」 → 지도 탭으로
  void _toMap() {
    if (mapAsk.value != null && mounted) setState(() {
      if (tab != 5) _before = tab;
      tab = 5; // 지도는 하단바에서 빠지고 숨은 칸으로 (대표님 11-28)
    });
  }

  Future<void> _boot() async {
    fbReady();
    // 바탕화면 위젯을 눌러 켠 경우: 시작 화면 움직임을 건너뛰고 그 화면으로 바로 (대표님 12-05)
    final fromWidget = await takeWidgetLaunch();
    // 스크린샷 촬영(SHOT)에서는 처음 안내·위치 안내를 건너뛰고 샘플 단지(송도 더샵센트럴파크1차)로 시작
    if (const bool.fromEnvironment('SHOT')) {
      await prefSet('intro.seen', '1');
      await prefSet('loc.asked', '1');
      await prefSet('home.fitAsked', '1'); // 12-19 처음 질문 세 개도 건너뜀
      await setComplex(Complex(id: '11361943', name: '더샵센트럴파크1차아파트', addr: '인천 연수구 센트럴로 232', areaId: 'songdo', lat: 37.396735, lng: 126.637689));
    }
    await Future.wait([loadAreas(), loadSavedComplex(), Future.delayed(Duration(milliseconds: fromWidget != null ? 0 : 1900))]);
    myLocation(ask: false);
    startSettingsSync();
    startHereWatch(); // 앱 전체 「우리 집 | 지금 여기」 기준 (11-28)
    // 로그인해 있으면 설정(우리 단지·홈 배치) 서버 백업·되살리기
    if (!mounted) return;
    setState(() => booting = false);
    _shortcuts();
    onWidgetOpen(_openFromWidget);
    rideRefresh(); // 켜 둔 지하철 안내가 있으면 이어 보여 줌 (12-24)
    if (fromWidget != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openFromWidget(fromWidget));
    // 앱스토어 스크린샷 자동 촬영용 (ios-shots 제작에서만 SHOT=true, 12-06): 켤 때마다 SHOTS 의 다음 화면을 바로 열기
    if (const bool.fromEnvironment('SHOT')) {
      final list = const String.fromEnvironment('SHOTS', defaultValue: 'home').split(',');
      final i = int.tryParse(await prefGet('shot.i') ?? '') ?? 0;
      await prefSet('shot.i', '${i + 1}');
      final id = list[i % list.length].trim();
      if (id != 'home') WidgetsBinding.instance.addPostFrameCallback((_) => _openFromWidget(id));
    }
    // 게시판 알림 주제: 앱 켤 때와 단지를 바꿀 때 다시 맞추기
    final c0 = complex.value;
    if (c0 != null) syncPush(c0);
    fixComplexArea(); // 12-17 대표님: 동래구 단지가 연제구로 붙어 있던 것 바로잡기
    complex.addListener(() {
      final c = complex.value;
      if (c != null) syncPush(c);
      fixComplexArea();
    });
    // 로그인·로그아웃하면 다시 맞추기 (관리자 의견 알림 포함, 11-28)
    authTick.addListener(() {
      final c = complex.value;
      if (c != null) syncPush(c);
    });
    // 처음 설치하고 켜면 1·2·3단계 안내 → 그다음 우리 단지 고르기 (대표님 11-27)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await showIntroIfNew(context);
      if (mounted && complex.value == null) await pickComplex(context, first: true);
      // 12-19 대표님: 단지를 고른 뒤 질문 세 개로 홈을 내게 맞게 (건너뛸 수 있음, 처음 한 번)
      if (mounted) await showHomeFitIfNew(context);
      // 위치는 처음 한 번 이유를 보여 주고 바로 허용 창 (대표님 12-05: 허용하라는데 설명도 방법도 없음)
      if (mounted) await askLocationOnce(context);
    });
  }

  // 바탕화면 위젯에서 연 화면 (bus · subway · go)
  void _openFromWidget(String id) {
    final c = complex.value;
    if (c == null || !mounted) return;
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    if (id == 'ride') {
      nav.push(MaterialPageRoute(builder: (_) => const RidePage())); // 지하철 안내 알림을 눌렀을 때 (12-24)
      return;
    }
    if (id == 'go') {
      nav.push(MaterialPageRoute(builder: (_) => GoPage(c: c)));
      return;
    }
    // 바로가기 위젯 「내 차」 → 앱 「여기 세웠어요」 창 바로 (대표님 12-05)
    // 12-09 대표님: 이미 세워 둔 차가 있으면 다시 「여기 세웠어요」가 아니라 세운 곳(찾아가기) 화면을 보여 줌
    if (id == 'car') {
      loadCar().then((saved) {
        if (!mounted) return;
        final mc = featureById('mycar');
        if (saved != null && mc != null) {
          nav.push(MaterialPageRoute(builder: (ctx) => featurePage(ctx, mc.id, c, mc.page)));
          return;
        }
        lotsNear(c.pos, km: 2).then((lots) {
          if (mounted) parkHere(context, lots);
        });
      });
      return;
    }
    final f = featureById(id);
    if (f == null) return;
    nav.push(MaterialPageRoute(builder: (ctx) => featurePage(ctx, f.id, c, f.page)));
  }

  // 앱 아이콘을 길게 누르면 나오는 바로가기
  // 11-25: 급할 때 화장실 하나 → 12-09 대표님: 바탕화면 바로가기 위젯과 같은 넷으로 바꿈 (화장실은 어쩌다 급할 때만이라 뺌)
  void _shortcuts() {
    if (kIsWeb) return;
    try {
      const qa = QuickActions();
      qa.initialize((type) {
        if (!mounted) return;
        _openFromWidget(type);
      });
      qa.setShortcutItems(const [
        ShortcutItem(type: 'go', localizedTitle: '어디 가세요? 길찾기'),
        ShortcutItem(type: 'bus', localizedTitle: '단지 앞 버스'),
        ShortcutItem(type: 'subway', localizedTitle: '지하철 도착'),
        ShortcutItem(type: 'car', localizedTitle: '내 차'),
        ShortcutItem(type: 'toilet', localizedTitle: '공중화장실 찾기'), // 12-09 대표님: 자료가 채워지니 다시 넣음
      ]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (booting) return const _Splash();
    return ValueListenableBuilder(
      valueListenable: complex,
      builder: (context, c, _) {
        final pages = <Widget>[
          const HomeTab(),
          c == null
              ? const _NoComplex()
              : (featureById('phonebook') == null ? const SizedBox() : featurePage(context, 'phonebook', c, featureById('phonebook')!.page)),
          // 하단바 3번째: 동네 이야기 (대표님 11-28, 지도 자리)
          c == null || featureById('board') == null ? const _NoComplex() : KeyedSubtree(key: ValueKey('board${c.id}'), child: featureById('board')!.page(context, c)),
          const ToolsTab(),
          const MeTab(),
          const MapTab(), // 5: 「지도로 보기」로만 여는 지도
        ];
        return Scaffold(
          body: PopScope(
            // 홈 칸에서만 앱을 닫고, 다른 칸(전화번호부·생활 도구 등)에서는 홈으로 (12-10 대표님)
            canPop: tab == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _backTab();
            },
            child: Builder(builder: (_) {
              if (shellTab.value != tab) WidgetsBinding.instance.addPostFrameCallback((_) => shellTab.value = tab);
              return IndexedStack(index: tab, children: pages);
            }),
          ),
          // 12-24 대표님: 지하철 안내 중이면 하단 메뉴 위에 한 줄
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [const RideMiniBar(), _nav()]),
        );
      },
    );
  }

  // 하단 메뉴: 떠 있는 흰 둥근 띠 + 색 아이콘, 고른 칸은 파란 알약 (시안 11-23)
  // 하단 메뉴 (대표님 11-24): 둥근 띄움 없이 화면 끝까지 평평하게 · 새 아이콘 · 아이콘은 늘 원래 색, 고른 칸은 옅은 파랑 바탕·파랑 글자·위 파랑 줄
  Widget _nav() {
    // 12-07 대표님: 생활 도구 ↔ 동네 이야기 자리 바꿈 (세 번째 값 = 실제 화면 번호, 화면 번호는 그대로)
    const items = [('home', '홈', 0), ('list', '동네 가게', 1), ('grid', '생활 도구', 3), ('talk', '동네 이야기', 2), ('me', '내 정보', 4)];
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5EEE9))),
        boxShadow: [BoxShadow(color: Color(0x0F17472B), blurRadius: 10)],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => tab = items[i].$3);
                    // 12-10 사용 순위: 하단 칸 전화번호부·동네 이야기도 세어 봄
                    if (items[i].$3 == 1) logUse('phonebook');
                    if (items[i].$3 == 2) logUse('board');
                    if (items[i].$3 == 1) countUse('phonebook'); // 12-19 홈 맞춤: 이 휴대폰에서 많이 쓴 칸 위로
                    if (items[i].$3 == 2) countUse('board');
                  },
                  // 고른 칸 (대표님 11-24 「이전 방식이 더 좋음」): 원래 색 아이콘 + 옅은 파랑 바탕 + 파랑 글자 + 위 파랑 줄
                  child: Stack(children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 0,
                          height: 3,
                          decoration: const BoxDecoration(color: kBlue, borderRadius: BorderRadius.vertical(bottom: Radius.circular(2))),
                        ),
                      ),
                    ),
                    Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        AnimatedScale(
                          scale: tab == items[i].$3 ? 1.04 : 1.0,
                          duration: const Duration(milliseconds: 160),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                            decoration: BoxDecoration(color: tab == items[i].$3 ? const Color(0xFFE7FBEF) : Colors.transparent, borderRadius: BorderRadius.circular(7)),
                            // 12-12 대표님 A안: 입체 그림 → 가는 선 아이콘 (위 칸 입체 아이콘과 구분), 고른 칸은 녹색으로 채움
                            child: CustomPaint(size: const Size(26, 26), painter: _NavGlyph(items[i].$1, tab == items[i].$3)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(items[i].$2,
                            maxLines: 1,
                            style: TextStyle(fontSize: 11, fontWeight: tab == items[i].$3 ? FontWeight.w800 : FontWeight.w500, color: tab == items[i].$3 ? kBlue : const Color(0xFF6B7380), letterSpacing: -0.3)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}


// 첫 화면 (대표님 11-24 니즈콕 · 11-28 「콕」 고리 · 12-01 녹색 입체 동네 섬)
// 12-03 대표님: 그림만 깔려 있던 것을 움직이게 — 섬이 아래에서 떠오르고, 둘레 소품(해·구름·종·택배·발바닥)이 하나씩 튀어나와 둥실,
// 가운데 핀 빛이 숨 쉬듯 번지고, 글자는 차례로 떠오름. 소품은 섬 그림에서 오려 따로 둔 그림(assets/art/sp_*.png, 자리는 원본 1080×1910 기준).
const _kSplashPieces = <(String, double, double, double, double)>[
  // 이름, 왼쪽, 위, 너비, 높이 (원본 그림 기준)
  ('sp_sun', 65, 854, 134, 100),
  ('sp_bell', 903, 890, 104, 87),
  ('sp_box', 43, 1563, 103, 97),
  ('sp_paw', 931, 1580, 100, 91),
];

class _Splash extends StatefulWidget {
  const _Splash();
  static const bg = Color(0xFF027A4E); // 12-01 대표님 새 녹색 첫 화면 그림 위쪽 색
  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> with TickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();
  late final AnimationController loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat();

  @override
  void dispose() {
    a.dispose();
    loop.dispose();
    super.dispose();
  }

  double _p(double s, double e, [Curve c = Curves.easeOutCubic]) => c.transform(((a.value - s) / (e - s)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    const bg = _Splash.bg;
    return Scaffold(
      backgroundColor: bg,
      body: LayoutBuilder(builder: (ctx, box) {
        // 그림은 잘리지 않게: 가로를 꽉 채우되 화면 높이를 넘으면 높이에 맞춤, 아래쪽에 붙임
        const ratio = 1910 / 1080;
        final w = box.maxWidth * ratio <= box.maxHeight ? box.maxWidth : box.maxHeight / ratio;
        final k = w / 1080; // 원본 → 화면 배율
        final left0 = (box.maxWidth - w) / 2;
        final top0 = box.maxHeight - w * ratio;
        return AnimatedBuilder(
          animation: Listenable.merge([a, loop]),
          builder: (context, _) {
            final t = loop.value * 2 * math.pi;
            final island = _p(0.0, 0.5, Curves.easeOutBack);
            final bob = math.sin(t) * 4 * k / 0.5; // 섬 둥실 (화면 크기에 맞춰)
            final rise = (1 - island) * 70;
            final sub = _p(0.1, 0.4);
            final name = _p(0.2, 0.55);
            final glow = _p(0.45, 0.8) * (0.55 + 0.45 * math.sin(t * 2));
            return Stack(children: [
              // 섬 (아래에서 떠올라 살짝 둥실)
              Positioned(
                left: left0,
                top: top0 + rise + bob,
                width: w,
                height: w * ratio,
                child: Opacity(opacity: _p(0.0, 0.3), child: artImage('assets/art/splash_bg.jpg', width: w, height: w * ratio, fit: BoxFit.fill)),
              ),
              // 가운데 핀 뒤에서 숨 쉬는 빛
              Positioned(
                left: left0 + 550 * k - 150 * k,
                top: top0 + 1085 * k - 150 * k + rise + bob,
                width: 300 * k,
                height: 300 * k,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: glow.clamp(0.0, 1.0) * 0.55,
                    child: const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xCCB9FFD9), Color(0x00B9FFD9)]))),
                  ),
                ),
              ),
              // 그림 위 끝이 바탕색과 이음매 없이 녹아들게 (섬이 떠오르는 동안에도)
              Positioned(
                left: 0,
                right: 0,
                top: top0 + rise + bob - 1,
                height: w * ratio * 0.18,
                child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [bg, Color(0x00027A4E)])))),
              ),
              Positioned(left: 0, right: 0, top: 0, height: (top0 + rise + bob).clamp(0.0, box.maxHeight), child: const ColoredBox(color: bg)),
              // 둘레 소품: 하나씩 튀어나와 저마다 다른 박자로 둥실
              for (final (i, pc) in _kSplashPieces.indexed)
                Builder(builder: (context) {
                  final p = _p(0.35 + i * 0.08, 0.7 + i * 0.08, Curves.easeOutBack);
                  final fy = math.sin(t + i * 1.7) * 7 * k / 0.5;
                  return Positioned(
                    left: left0 + pc.$2 * k,
                    top: top0 + pc.$3 * k + fy + (1 - p.clamp(0.0, 1.0)) * 24,
                    width: pc.$4 * k,
                    height: pc.$5 * k,
                    child: Opacity(
                      opacity: p.clamp(0.0, 1.0),
                      child: Transform.scale(scale: 0.3 + 0.7 * p, child: Transform.rotate(angle: math.sin(t + i) * 0.06, child: Image.asset('assets/art/${pc.$1}.png', fit: BoxFit.contain))),
                    ),
                  );
                }),
              // 글자: 한 줄 소개 → 앱 이름 차례로
              Positioned(
                left: 0,
                right: 0,
                top: box.maxHeight * 0.17,
                child: Column(children: [
                  Opacity(
                    opacity: sub,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - sub)),
                      child: const Text('우리 동네, 필요한 것만 콕', style: TextStyle(fontSize: 15, color: Color(0xD9FFFFFF), fontWeight: FontWeight.w500, letterSpacing: -0.3)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Opacity(
                    opacity: name,
                    child: Transform.translate(
                      offset: Offset(0, 16 * (1 - name)),
                      child: Transform.scale(
                        scale: 0.92 + 0.08 * name,
                        child: const Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '니즈', style: TextStyle(fontWeight: FontWeight.w300)),
                            TextSpan(text: '콕', style: TextStyle(fontWeight: FontWeight.w800)),
                          ]),
                          style: TextStyle(fontSize: 46, color: Colors.white, letterSpacing: -1.5, height: 1.1),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Opacity(opacity: name, child: const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xB3FFFFFF)))),
                ]),
              ),
            ]);
          },
        );
      }),
    );
  }
}

class _NoComplex extends StatelessWidget {
  const _NoComplex();
  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(onPressed: () => pickComplex(context), child: const Text('먼저 우리 단지를 골라 주세요')),
      );
}


// 하단 메뉴 선 아이콘 (12-12 대표님 A안) — 24칸 기준, 선 1.6. 고른 칸은 녹색으로 채우고 속 줄만 흰색.
class _NavGlyph extends CustomPainter {
  const _NavGlyph(this.kind, this.on);
  final String kind;
  final bool on;

  @override
  void paint(Canvas c, Size size) {
    final k = size.width / 24;
    c.scale(k);
    const off = Color(0xFF6B7380);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = on ? kBlue : off;
    final fill = Paint()..color = kBlue;
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = on ? Colors.white : off;
    void shape(Path p) {
      if (on) c.drawPath(p, fill);
      c.drawPath(p, line);
    }

    switch (kind) {
      case 'home':
        shape(Path()
          ..moveTo(3.5, 10.5)
          ..lineTo(12, 3.8)
          ..lineTo(20.5, 10.5)
          ..lineTo(20.5, 19)
          ..quadraticBezierTo(20.5, 20.5, 19, 20.5)
          ..lineTo(5, 20.5)
          ..quadraticBezierTo(3.5, 20.5, 3.5, 19)
          ..close());
        c.drawPath(Path()
          ..moveTo(9.5, 20.5)
          ..lineTo(9.5, 15)
          ..lineTo(14.5, 15)
          ..lineTo(14.5, 20.5), inner);
      case 'list': // 동네 가게: 차양 달린 가게
        shape(Path()
          ..moveTo(4.5, 10.5)
          ..lineTo(4.5, 20.5)
          ..lineTo(19.5, 20.5)
          ..lineTo(19.5, 10.5));
        shape(Path()
          ..moveTo(5.2, 3.8)
          ..lineTo(18.8, 3.8)
          ..lineTo(21, 9)
          ..quadraticBezierTo(21, 11, 18.8, 11)
          ..quadraticBezierTo(16.5, 11, 16.5, 9)
          ..quadraticBezierTo(16.5, 11, 14.2, 11)
          ..quadraticBezierTo(12, 11, 12, 9)
          ..quadraticBezierTo(12, 11, 9.8, 11)
          ..quadraticBezierTo(7.5, 11, 7.5, 9)
          ..quadraticBezierTo(7.5, 11, 5.2, 11)
          ..quadraticBezierTo(3, 11, 3, 9)
          ..close());
        c.drawPath(Path()
          ..moveTo(10, 20.5)
          ..lineTo(10, 15.5)
          ..lineTo(14, 15.5)
          ..lineTo(14, 20.5), inner);
      case 'grid':
        for (final o in const [Offset(3.5, 3.5), Offset(13.5, 3.5), Offset(3.5, 13.5), Offset(13.5, 13.5)]) {
          shape(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx, o.dy, 7, 7), const Radius.circular(2))));
        }
      case 'talk':
        shape(Path()
          ..moveTo(12, 4)
          ..cubicTo(17, 4, 20.5, 7, 20.5, 11)
          ..cubicTo(20.5, 15, 17, 18, 12, 18)
          ..cubicTo(11, 18, 10, 17.9, 9.2, 17.6)
          ..lineTo(5, 20)
          ..lineTo(5.8, 15.6)
          ..cubicTo(4.3, 14.3, 3.5, 12.7, 3.5, 11)
          ..cubicTo(3.5, 7, 7, 4, 12, 4)
          ..close());
        final dot = Paint()..color = on ? Colors.white : off;
        for (final x in const [8.5, 12.0, 15.5]) {
          c.drawCircle(Offset(x, 11), 1.05, dot);
        }
      default: // me
        shape(Path()..addOval(Rect.fromCircle(center: const Offset(12, 8.2), radius: 4)));
        shape(Path()
          ..moveTo(4.5, 20.5)
          ..cubicTo(4.5, 16.2, 7.8, 13.8, 12, 13.8)
          ..cubicTo(16.2, 13.8, 19.5, 16.2, 19.5, 20.5)
          ..close());
    }
  }

  @override
  bool shouldRepaint(_NavGlyph o) => o.kind != kind || o.on != on;
}
