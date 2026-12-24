// 우리 단지 홈 (본부 방만 고침): 등록된 기능들의 카드를 자리(slot) 순서대로 모아 그린다.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../features/registry.dart';
import '../features/board/news.dart' show NewsLine;
import '../features/weather/band.dart' show bandSky;
import 'calendar_page.dart';
import 'complex_info.dart';
import 'home_layout.dart';
import 'complex_pick.dart';
import 'data.dart';
import 'feature.dart';
import 'find.dart';
import 'home_fit.dart';
import 'home_smart.dart';
import 'icons.dart';
import 'banners.dart';
import 'review_ask.dart';
import 'update_ask.dart';
import 'theme.dart';
import 'here.dart';
import 'ui.dart';
import 'remote.dart';

// 내 정보 탭 등 홈 밖에서 「홈 편집」 열기: 홈 탭으로 넘어가 그 자리에서 편집 모드
void openHomeEditFor(BuildContext context, Complex c) => homeEditAsk.value++;

// 단지 홈을 아래로 당겨 새로고침하면 1씩 늘어난다. 기능 카드가 자료를 다시 받으려면 이 값을 들으면 된다.
final homeRefresh = ValueNotifier<int>(0);

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  int gen = 0; // 새로고침마다 카드들을 새로 만든다
  bool editing = false; // 「홈 편집」: 카드들을 작은 막대로 줄여 끌어 옮기기 · 끄기 · 켜기

  List<HomeBlock> _base = const []; // 12-20 카드 ⋮ 메뉴가 쓰는 지금 홈 칸들
  List<String> _bigNow = const []; // 지금 보이는 큰 카드 순서
  bool _noLift = false; // 12-20: 직접 「맨 위로」 올렸으면 이번엔 시간대 맞춤이 그 위로 끼어들지 않게

  bool _smartRan = false; // 12-19 홈 맞춤: 앱을 켠 뒤 한 번 (일주일 위로 올리기·추천 알림)
  bool _busFirst = true; // 출퇴근 때 버스·지하철 중 이 휴대폰에서 더 쓴 쪽

  Timer? _when; // 12-15: 저녁 6시가 되면 문 연 약국 카드가 앱을 다시 안 열어도 나타나게 (1분마다 확인)
  String _showSig = '';

  String _sig() {
    final now = DateTime.now();
    return [for (final f in features) if (!f.showOnHome(now)) f.id].join(',');
  }

  @override
  void initState() {
    super.initState();
    homeEditAsk.addListener(_askEdit);
    loadHomeSmart();
    Future.wait([usedCount('bus', days: 28), usedCount('subway', days: 28)]).then((n) {
      if (mounted && (n[1] > n[0]) == _busFirst) setState(() => _busFirst = n[1] <= n[0]);
    });
    _showSig = _sig();
    _when = Timer.periodic(const Duration(minutes: 1), (_) {
      final s = _sig();
      if (s != _showSig && mounted) setState(() => _showSig = s);
    });
  }

  @override
  void dispose() {
    _when?.cancel();
    homeEditAsk.removeListener(_askEdit);
    super.dispose();
  }

  void _askEdit() {
    if (mounted) setState(() => editing = true);
  }

  Future<void> _refresh() async {
    setState(() => gen++);
    homeRefresh.value++;
    await Future.delayed(const Duration(milliseconds: 700));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: complex,
      builder: (context, c, _) => Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          child: c == null
              ? Column(children: [_Header(c: c), Expanded(child: _empty(context))])
              : _body(context, c),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const LineIcon('apt', size: 54),
            const SizedBox(height: 14),
            const MixTitle('사는 곳을', '골라 주세요', size: 18),
            const SizedBox(height: 6),
            const Text('아파트·빌라·주택 어디든, 고르면 생활정보가 한 화면에 모여요', style: T.small),
            const SizedBox(height: 18),
            SizedBox(width: 200, child: Btn('사는 곳 고르기', primary: true, onTap: () => pickComplex(context))),
          ]),
        ),
      );

  Widget _body(BuildContext context, Complex c) => ValueListenableBuilder<int>(
        valueListenable: homeLayoutTick,
        // 「우리 집 | 지금 여기」가 바뀌거나 많이 움직이면 카드들을 그 기준으로 다시 (대표님 11-28)
        builder: (context, _, __) => ValueListenableBuilder<int>(valueListenable: baseTick, builder: (context, _, __) => _bodyIn(context, c)),
      );

  Widget _bodyIn(BuildContext context, Complex c) {
    Widget card(Feature f) {
      final fc = baseFor(c, f.id);
      return KeyedSubtree(key: ValueKey('${f.id}${fc.id}$gen'), child: f.homeCard(context, fc) ?? const SizedBox());
    }
    final tc = baseFor(c, 'weather');
    // 홈 칸들: 기본 순서 → 사용자가 「홈 편집」에서 바꾼 순서·끈 칸 적용
    final base = defaultBlocks(context, c, today: () => TodayHero(key: ValueKey('today${tc.id}$gen'), c: tc), card: card);
    // 12-01 대표님: 「지금 우리 단지」는 상자 없이 맨 위 고정 (홈 편집에서 빼고 옮기지 않음)
    final top = TodayHero(key: ValueKey('today${tc.id}$gen'), c: tc, bare: true);
    base.removeWhere((b) => b.id == 'today');
    // 12-06 대표님: 맨 위 고정 칸 = 날씨 하늘 띠. 머리 줄은 흰 바탕에 단추만, 단지 이름은 띠 안으로. 「오늘 날씨」 카드는 뺌
    // 12-15 대표님: 날씨 하늘 띠는 늘 맨 위 고정 — 켜고 끄기·「오늘 날씨」 카드·아이콘 모두 홈 편집에서 뺌
    //   (아래 단지 그림 칸은 서버에서 날씨 기능을 급히 껐을 때만 쓰임)
    final band = featureById('weather')?.homeTop(context, tc, place: const SizedBox.shrink(), message: const SizedBox.shrink());
    if (band != null) base.removeWhere((b) => b.fid == 'weather');
    // 12-15 대표님: 문 연 약국은 홈 편집에 안 보임 — 저녁·주말에 저절로 나옴
    final editBase = [for (final b in base) if (!kAutoHome.contains(b.id)) b];
    if (editing) return Column(children: [_Header(c: c), Expanded(child: _editor(context, editBase))]);
    final all = arrange(base);
    // 11-26 홈 두 단계: 위 큰 카드(크게 보기) · 아래 아이콘 한 줄
    // 12-15 대표님: 때에 따라 의미 없는 카드(낮의 문 연 약국)는 그때만 자리 없이 빠짐 — 설정으로 껐다 켤 필요 없게
    final now = DateTime.now();
    final blocks = all.where((b) => isBig(b.id) && (featureById(b.fid)?.showOnHome(now) ?? true)).toList();
    // 12-19 ② 시간·상황 맞춤: 출퇴근엔 버스·지하철, 점심엔 뭐 먹지, 밤엔 약국, 주말엔 행사를 잠깐 맨 위로 (저장된 순서는 그대로)
    _base = base;
    final lift = homeSmartOn.value && !_noLift ? situationalLift(now, [for (final b in blocks) b.id], busFirst: _busFirst) : null;
    if (lift != null) {
      final i = blocks.indexWhere((b) => b.id == lift.id);
      if (i > 0) blocks.insert(0, blocks.removeAt(i));
    }
    // 12-20: 「이미 맨 위」는 화면에 보이는 순서로 판단 (저녁에 약국이 잠깐 위로 올라와 있으면 버스도 맨 위로 올릴 수 있게)
    _bigNow = [for (final b in blocks) b.id];
    // 12-19 ③④: 앱을 켠 뒤 한 번 — 일주일에 한 번 많이 쓴 칸 위로 · 이번 주 추천 알림 맞추기
    if (!_smartRan) {
      _smartRan = true;
      final onHome = {for (final b in blocks) b.fid};
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await weeklyPromote(base);
        scheduleTipNote(await tipOfWeek(onHome));
      });
    }
    final seen = <String>{};
    final icons = [for (final b in all) if (!isBig(b.id) && seen.add(b.fid) && featureById(b.fid) != null) b];
    // 12-20 대표님: 큰 카드마다 오른쪽 위 연한 ⋮ + 꾹 누르기 — 같은 메뉴(맨 위로 올리기 · 아이콘으로 줄이기 · 홈에서 숨기기)
    Widget hold(HomeBlock b, Widget child) => GestureDetector(
          onLongPress: () => _cardMenu(context, b),
          child: _CardMenuWrap(onMenu: () => _cardMenu(context, b), child: child),
        );
    final kids = <Widget>[
      // 12-19 ⑤ 말하듯 찾기 — 「밤에 여는 약국」처럼 적으면 그 기능으로 바로
      // 12-20 대표님: 맨 아래까지 안 내려가도 바로 「홈 편집」 — 찾기 칸 오른쪽에 작은 단추
      Row(children: [
        const Expanded(child: FindBar()),
        const SizedBox(width: 8),
        _TopEditBtn(onTap: () => setState(() => editing = true)),
      ]),
      const SizedBox(height: 12),
      // 12-19 ③ 「자주 쓰시는 ○○을 위로 올렸어요」 한 줄 (되돌리기)
      const _SmartNotice(),
    ];
    var tipAdded = false;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      // 12-19 ④ 이번 주 추천 기능: 큰 카드 두 개 뒤에 한 장
      if (i >= 2 && !tipAdded) {
        tipAdded = true;
        kids.add(_TipCard(key: ValueKey('tip$gen'), onHome: {for (final x in blocks) x.fid}));
      }
      if (lift != null && i == 0 && b.id == lift.id) {
        kids.add(Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Row(children: [
            const Icon(Icons.schedule_rounded, size: 13, color: kBlue),
            const SizedBox(width: 4),
            Expanded(child: Text(lift.why, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kBlue, fontWeight: FontWeight.w700))),
          ]),
        ));
      }
      // 반쪽 카드 둘이 이어지면 나란히, 하나면 가로 한 줄 전체
      if (b.half && i + 1 < blocks.length && blocks[i + 1].half) {
        final b2 = blocks[i + 1];
        kids.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: hold(b, b.build(context))),
            const SizedBox(width: 10),
            Expanded(child: hold(b2, b2.build(context))),
          ]),
        ));
        i++;
      } else {
        kids.add(hold(b, KeyedSubtree(key: ValueKey('b${b.id}$gen'), child: b.build(context))));
      }
      kids.add(const SizedBox(height: 12));
    }
    if (!tipAdded) kids.add(_TipCard(key: ValueKey('tip$gen'), onHome: {for (final x in blocks) x.fid}));
    if (icons.isNotEmpty) {
      kids.add(const SizedBox(height: 6));
      kids.add(_IconRow(items: icons, onHold: (b) => _sizeMenu(context, b, big: false)));
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      color: kBlue,
      backgroundColor: Colors.white,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus}),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: double.infinity),
            child: ListView(
              key: ValueKey('home$gen'),
              // 카드를 화면 밖으로 나가도 버리지 않음 — 위로 올릴 때 다시 만들며 높이가 0→커져 제자리처럼 걸리던 것 (대표님 11-28)
              cacheExtent: 100000,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 28),
              children: [
                // 12-06 대표님: 머리 줄(우리 단지 이름 · 집/현위치 · 종) → 날씨 하늘 띠 → 「지금 우리 단지」 알림판(크게) 그대로
                if (band != null) ...[
                  // 12-12 대표님: 하늘을 머리 줄까지 이어서 경계 없앰 — 밤엔 흰 글씨, 낮엔 지금처럼
                  ValueListenableBuilder<(Color, bool)?>(
                    valueListenable: bandSky,
                    builder: (_, sky, __) => _Header(c: c, slim: true, bg: sky?.$1, dark: sky != null && !sky.$2),
                  ),
                  const UpdateBar(), // 12-11 대표님: 새 버전이 있을 때만 머리 줄 아래 조그만 한 줄 (업데이트한 사람에겐 안 뜸)
                  KeyedSubtree(key: ValueKey('band${tc.id}$gen'), child: band),
                  // 12-20 대표님: 처음 온 분께 한 번만 — 날씨 띠 바로 아래 오른쪽 빈자리에 작은 말풍선 (닫거나 ⋮ 를 한 번 쓰면 끝)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Stack(clipBehavior: Clip.none, children: [
                        TodayHero(key: ValueKey('today${tc.id}$gen'), c: tc, bare: true, tight: true, noWeather: true),
                        const Positioned(right: kPad - 4, top: 2, child: _MoreTip()),
                      ]),
                    ),
                  ),
                ] else ...[_TopBand(c: c, child: top), const UpdateBar()],
                Center(
                  child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: kPad),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 6),
                ...kids,
                const SizedBox(height: 18),
                // 12-05 대표님: 홈 편집 단추가 잘 안 보임 → 색을 살리고 은은하게 숨 쉬는 움직임
                Center(child: _EditBtn(onTap: () => setState(() => editing = true))),
                const SizedBox(height: 16), // 12-05 대표님: 단추와 안내 글이 너무 붙음
                const Text('공공데이터·카카오 장소 정보 기준이에요.\n방문 전 전화로 한 번 확인해 주세요.', textAlign: TextAlign.center, style: T.tiny), // 어중간하게 꺾이지 않게 아예 두 줄
                const SizedBox(height: 22),
                const NewsLine(), // 12-10 대표님: 니즈콕 소식(업데이트 공지) 맨 위 글 한 줄 — 소식이 없으면 안 보임
                const SizedBox(height: 10),
                const RateLine(), // 12-09 대표님: 늘 보이는 리뷰 한 줄 (앱에서만)
                const SizedBox(height: 26), // 광고 배너와는 떨어뜨림
                const HomeBanners(), // 맨 아래 배너 (디자인필 · 콕플)
                const SizedBox(height: 16),
                const WebInstallBar(), // 12-09 대표님: 웹브라우저(needzkok.com)로 열었을 때만 맨 아래 「앱 설치」 바로가기 — 앱 안에선 안 보임
                  ]),
                ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 12-20 대표님: 큰 카드 ⋮ / 꾹 누르기 메뉴 — 딱 3가지. 바꾼 순서·숨김은 홈 편집과 같은 값에 저장
  Future<void> _cardMenu(BuildContext context, HomeBlock b) async {
    final auto = kAutoHome.contains(b.id); // 문 연 약국: 저녁·주말에 저절로 나오는 칸
    final first = _bigNow.isNotEmpty && _bigNow.first == b.id;
    final canIcon = !auto && featureById(b.fid) != null; // 「어디로 가세요?」처럼 아이콘이 없는 칸은 줄일 수 없음
    final act = await showGripSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              LineIcon(b.icon, size: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
            ]),
            const SizedBox(height: 14),
            _MenuRow(
              icon: Icons.vertical_align_top_rounded,
              text: '맨 위로 올리기',
              sub: first ? '이미 맨 위에 있어요' : '큰 카드 중 첫 번째 자리로',
              enabled: !first,
              onTap: () => Navigator.pop(ctx, 'top'),
            ),
            _MenuRow(
              icon: Icons.south_rounded,
              text: '아이콘으로 줄이기',
              sub: canIcon ? '아래 「생활 바로가기」 줄로 — 홈이 짧아져요' : (auto ? '저녁·주말에만 저절로 나오는 카드예요' : '이 칸은 아이콘이 없어 줄일 수 없어요'),
              enabled: canIcon,
              onTap: () => Navigator.pop(ctx, 'icon'),
            ),
            _MenuRow(
              icon: Icons.visibility_off_outlined,
              text: '홈에서 숨기기',
              sub: auto ? '저녁·주말에만 저절로 나오는 카드예요' : '생활 도구 탭에는 그대로 있어요',
              enabled: !auto,
              onTap: () => Navigator.pop(ctx, 'hide'),
            ),
          ]),
        ),
      ),
    );
    if (act == null || !mounted) return;
    _MoreTip.done(); // ⋮ 를 한 번 써 봤으면 위쪽 안내 한 줄은 그만
    final before = jsonDecode(jsonEncode(homeLayoutJson())) as Map<String, dynamic>;
    final base = _base.isNotEmpty ? _base : defaultBlocks(context, complex.value!, today: () => const SizedBox(), card: (_) => const SizedBox());
    String msg;
    switch (act) {
      case 'top':
        _noLift = true;
        await moveBlockUp(b.id, base, at: 0);
        msg = '「${b.name}」 맨 위로 올렸어요';
      case 'icon':
        await setHomeSize(b.id, false);
        msg = '「${b.name}」 생활 바로가기로 옮겼어요';
      default:
        final every = arrange(base, withHidden: true);
        hideBlock(b.id, every.where((x) => !isHidden(x.id)).toList(), every.where((x) => isHidden(x.id)).toList());
        msg = '「${b.name}」 숨겼어요';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 13.5)),
        duration: const Duration(seconds: 3),
        persist: false, // 되돌리기 단추가 있어도 3초 뒤 저절로 사라지게
        action: SnackBarAction(label: '되돌리기', textColor: const Color(0xFF7FE0A8), onPressed: () => applyHomeLayout(before, sync: true)),
      ));
  }

  // 첫 화면에서 꾹 누르기 → 크게 보기로 올리기 / 아이콘으로 내리기 (11-26)
  Future<void> _sizeMenu(BuildContext context, HomeBlock b, {required bool big}) async {
    final f = featureById(b.fid);
    final name = big ? b.name : (kHomeShort[b.fid] ?? f?.name ?? b.name);
    final up = !big && canBeBig(b.id);
    await showGripSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              LineIcon(b.icon, size: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
            ]),
            const SizedBox(height: 14),
            if (big)
              _MenuRow(icon: Icons.south_rounded, text: '아이콘으로 내리기', sub: '아래 아이콘 줄로 — 홈이 짧아져요', onTap: () {
                Navigator.pop(ctx);
                setHomeSize(b.id, false);
              })
            else if (up)
              _MenuRow(icon: Icons.north_rounded, text: '크게 보기로 올리기', sub: '위 큰 카드로 — 정보가 바로 보여요', onTap: () {
                Navigator.pop(ctx);
                setHomeSize(b.id, true);
              })
            else
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('이 기능은 큰 카드가 없어 아이콘으로만 보여요', style: T.small)),
            _MenuRow(icon: Icons.visibility_off_outlined, text: '홈에서 빼기', sub: '생활 도구 탭에는 그대로 있어요', onTap: () {
              Navigator.pop(ctx);
              final every = arrange(defaultBlocks(context, complex.value!, today: () => const SizedBox(), card: (_) => const SizedBox()), withHidden: true);
              hideBlock(b.id, every.where((x) => !isHidden(x.id)).toList(), every.where((x) => isHidden(x.id)).toList());
            }),
            _MenuRow(icon: Icons.dashboard_customize_outlined, text: '홈 편집 열기', sub: '순서 바꾸기·켜고 끄기', onTap: () {
              Navigator.pop(ctx);
              setState(() => editing = true);
            }),
          ]),
        ),
      ),
    );
  }

  // 홈 편집 (11-26 두 묶음): 「크게 보기」 / 「아이콘으로」 — 화살표 한 번으로 묶음 사이 이동, 꾹 눌러 묶음 안 순서, ⊖ 끄기 · 아래 ⊕ 켜기
  Widget _editor(BuildContext context, List<HomeBlock> base) {
    final all = arrange(base, withHidden: true);
    final visible = all.where((b) => !isHidden(b.id)).toList();
    final hidden = all.where((b) => isHidden(b.id)).toList();
    final big = visible.where((b) => isBig(b.id)).toList();
    final small = visible.where((b) => !isBig(b.id)).toList();
    void save(List<HomeBlock> bg, List<HomeBlock> sm) => setHomeOrder([...bg, ...sm], hidden);
    Widget group(List<HomeBlock> list, bool isBigGroup) => ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: list.length,
          onReorder: (a, b) {
            if (b > a) b--;
            final v = [...list];
            v.insert(b, v.removeAt(a));
            isBigGroup ? save(v, small) : save(big, v);
          },
          proxyDecorator: (child, _, __) => Material(color: Colors.transparent, elevation: 8, shadowColor: const Color(0x33000000), borderRadius: BorderRadius.circular(7), child: child),
          itemBuilder: (_, i) {
            final b = list[i];
            final canMove = isBigGroup || canBeBig(b.id);
            return ReorderableDelayedDragStartListener(
              key: ValueKey('e${b.id}'),
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _EditBar(
                  b: b,
                  on: true,
                  label: isBigGroup ? null : kHomeShort[b.fid],
                  onToggle: () => hideBlock(b.id, visible, hidden),
                  move: canMove
                      ? IconButton(
                          tooltip: isBigGroup ? '아이콘으로' : '크게 보기로',
                          onPressed: () => setHomeSize(b.id, !isBigGroup),
                          icon: Icon(isBigGroup ? Icons.south_rounded : Icons.north_rounded, color: kBlue, size: 22),
                        )
                      : null,
                  handle: ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.drag_indicator_rounded, color: kSub))),
                ),
              ),
            );
          },
        );
    Widget head(String a, String b, String sub) => Padding(
          padding: const EdgeInsets.only(left: 2, top: 6, bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MixTitle(a, b, size: 15),
            const SizedBox(width: 8),
            Expanded(child: Text(sub, style: T.tiny, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 8, 12, 4),
            child: Row(children: [
              const Expanded(child: MixTitle('홈', '편집', size: 17)),
              TextButton(onPressed: resetHomeLayout, child: const Text('처음대로', style: TextStyle(color: kSub, fontSize: 13))),
              const SizedBox(width: 4),
              SizedBox(width: 72, child: Btn('완료', primary: true, h: 36, onTap: () => setState(() => editing = false))),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(kPad, 0, kPad, 6),
            child: Align(alignment: Alignment.centerLeft, child: Text('↑↓ 로 크게 보기·아이콘 사이를 옮기고, 꾹 눌러 순서를 바꿔요. 이 휴대폰에만 저장돼요.', style: T.tiny)),
          ),
          // 12-19 대표님: 하나씩 켜고 끄기 어려운 분 — 질문 세 개로 통째로 다시 꾸미기 · 시간대 맞춤 켜고 끄기
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 6),
            child: Column(children: [
              InkWell(
                borderRadius: BorderRadius.circular(kRadius),
                onTap: () async {
                  await openHomeFit(context);
                  if (mounted) setState(() => editing = false);
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                  decoration: BoxDecoration(color: kSoftGreen, borderRadius: BorderRadius.circular(kRadius)),
                  child: const Row(children: [
                    Icon(Icons.auto_awesome_rounded, color: kBlue, size: 20),
                    SizedBox(width: 9),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('내게 맞게 다시 꾸미기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kBlue)),
                        SizedBox(height: 1),
                        Text('질문 세 개에 답하면 홈을 통째로 맞춰 드려요', style: TextStyle(fontSize: 11, color: kSub)),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, color: kBlue),
                  ]),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: homeSmartOn,
                builder: (_, on, __) => Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('시간대 맞춤', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                        Text('출퇴근엔 버스·지하철, 밤엔 약국을 잠깐 맨 위로', style: T.tiny),
                      ]),
                    ),
                    Switch(value: on, activeTrackColor: kBlue, onChanged: setHomeSmart),
                  ]),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 28), children: [
              head('크게', '보기', '위에 큰 카드로 — 오늘 바뀌는 정보'),
              if (big.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('큰 카드가 없어요', style: T.small, textAlign: TextAlign.center)),
              group(big, true),
              const SizedBox(height: 10),
              head('아이콘', '으로', '아래 한 줄 — 눌러서 바로 열기'),
              if (small.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('아이콘이 없어요', style: T.small, textAlign: TextAlign.center)),
              group(small, false),
              const SizedBox(height: 14),
              head('꺼 둔', '칸', ''),
              if (hidden.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('꺼 둔 칸이 없어요', style: T.small, textAlign: TextAlign.center)),
              for (final b in hidden)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _EditBar(b: b, on: false, onToggle: () => showBlock(b.id, visible, hidden)),
                ),
              const SizedBox(height: 6),
              const Text('꺼 둔 기능도 아래 「생활 도구」 탭에는 언제나 있어요.', style: T.tiny),
            ]),
          ),
        ]),
      ),
    );
  }
}

// 꾹 누르기 메뉴 한 줄
class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String text, sub;
  final VoidCallback onTap;
  final bool enabled;
  const _MenuRow({required this.icon, required this.text, required this.sub, required this.onTap, this.enabled = true});
  @override
  Widget build(BuildContext context) => Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(children: [
            Icon(icon, size: 22, color: kBlue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                Text(sub, style: T.tiny),
              ]),
            ),
          ]),
        ),
      ));
}

// 아이콘 한 줄 (11-26): 3D 아이콘 + 짧은 이름, 가로로 넘김. 휴대폰에선 4개 반이 보여 마지막이 잘려 보임 → 옆에 더 있다는 신호
class _IconRow extends StatelessWidget {
  final List<HomeBlock> items;
  final void Function(HomeBlock b) onHold;
  const _IconRow({required this.items, required this.onHold});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth / 4.5).clamp(64.0, 96.0);
      return Container(
        decoration: homeCardBox(),
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(left: 16, bottom: 10),
            child: PillTitle('생활', '바로가기'), // 12-01: 아이콘판 카드 제목은 땅콩
          ),
          SizedBox(
            height: w * 0.62 + 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              children: [
                for (final b in items)
                  // 12-12 대표님: 행사·축제는 이제 「동네 문화」 안의 소메뉴 → 아이콘 줄엔 동네 문화로
                  _IconTile(
                    w: w,
                    icon: b.fid == 'events' && featureById('culture') != null ? featureById('culture')!.icon : b.icon,
                    label: b.fid == 'events' && featureById('culture') != null ? '동네 문화' : (kHomeShort[b.fid] ?? featureById(b.fid)?.name ?? b.name),
                    onTap: () {
                      final f = featureById(b.fid == 'events' && featureById('culture') != null ? 'culture' : b.fid);
                      if (f != null) openFeature(context, f);
                    },
                    onHold: () => onHold(b),
                  ),
                _IconTile(w: w, icon: '', label: '전체 보기', onTap: () => homeToolsAsk.value++, onHold: null),
              ],
            ),
          ),
        ]),
      );
    });
  }
}

class _IconTile extends StatelessWidget {
  final double w;
  final String icon, label;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  const _IconTile({required this.w, required this.icon, required this.label, required this.onTap, required this.onHold});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        onLongPress: onHold,
        child: SizedBox(
          width: w,
          child: Column(children: [
            SizedBox(
              height: w * 0.62,
              child: Center(
                child: icon.isEmpty
                    ? Container(
                        width: w * 0.5,
                        height: w * 0.5,
                        decoration: BoxDecoration(color: const Color(0xFFF3FCF7), borderRadius: BorderRadius.circular(w * 0.25)),
                        child: const Icon(Icons.grid_view_rounded, color: kBlue, size: 22),
                      )
                    : LineIcon(icon, size: w * 0.56),
              ),
            ),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: kInk)),
          ]),
        ),
      );
}

// 편집 막대: ⊖/⊕ · 아이콘 · 이름 · (손잡이)
class _EditBar extends StatelessWidget {
  final HomeBlock b;
  final bool on;
  final VoidCallback onToggle;
  final Widget? handle;
  final Widget? move; // ↑ 크게 보기로 / ↓ 아이콘으로
  final String? label;
  const _EditBar({required this.b, required this.on, required this.onToggle, this.handle, this.move, this.label});
  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        decoration: homeCardBox(),
        padding: const EdgeInsets.only(left: 4, right: 2),
        child: Row(children: [
          IconButton(
            onPressed: onToggle,
            tooltip: on ? '끄기' : '켜기',
            icon: Icon(on ? Icons.remove_circle_rounded : Icons.add_circle_rounded, color: on ? const Color(0xFFE5484D) : kBlue, size: 24),
          ),
          Opacity(opacity: on ? 1 : 0.55, child: LineIcon(b.icon, size: 28)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label ?? b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: on ? kInk : kSub)),
          ),
          if (move != null) move!,
          if (handle != null) handle! else const SizedBox(width: 12),
        ]),
      );
}

class _Header extends StatelessWidget {
  final Complex? c;
  final bool clear; // 그림 띠 위: 바탕 없음
  final bool slim; // 12-06: 단지 이름 없이 단추만 (이름은 날씨 띠 안에)
  final Color? bg; // 12-12: 하늘 띠 맨 위 색 (밤엔 짙은 하늘)
  final bool dark; // 12-12: 짙은 하늘 위 → 흰 글씨
  const _Header({required this.c, this.clear = false, this.slim = false, this.bg, this.dark = false});
  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : kInk;
    return Container(
      color: bg ?? (clear ? Colors.transparent : kBg),
      padding: const EdgeInsets.fromLTRB(kPad, 12, 12, 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(
          child: InkWell(
            onTap: () => openComplexInfo(context),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder<int>(
                valueListenable: baseTick,
                builder: (context, _, __) {
                  final here = c != null && useHereFor(c!);
                  final ht = here ? hereComplex(myPos.value!, c!).town : '';
                  final town = here ? (ht.isNotEmpty ? ht : (areaAt(myPos.value!)?.name ?? '')) : '';
                  // 12-05 대표님: 집 쪽도 글로 「기준으로 보는 중」을 보여 줘 단추를 못 읽어도 알게
                  // 12-06 대표님: 위 줄은 회색 「우리 단지」 한마디만
                  if (slim) return Text(here ? (town.isEmpty ? '현재 위치' : '지금 ${town.split('/').first}') : (c?.isHome == true ? '우리 집' : '우리 단지'), style: TextStyle(fontSize: 12.5, color: dark ? Colors.white70 : kSub, height: 1.3));
                  return Text(here ? '지금 ${town.isEmpty ? '현재 위치' : town} 기준으로 보는 중' : (c?.isHome == true ? '우리 집 기준으로 보는 중' : '우리 단지 기준으로 보는 중'),
                      style: T.tiny.copyWith(color: kBlue, fontWeight: FontWeight.w700));
                },
              ),
              const SizedBox(height: 1),
              Row(children: [
                Flexible(
                  child: c == null
                      ? const Text('사는 곳 고르기', style: T.h1)
                      : Text.rich(
                          TextSpan(children: [
                            // 12-19 수정 지시서 2-1: 이름에 이미 동네 이름이 있으면(「송도 힐스테이트송도…」) 앞 동네 이름을 빼 단지 이름이 더 보이게
                            if (c!.town.isNotEmpty && !c!.name.replaceAll(' ', '').contains(c!.town.replaceAll(' ', ''))) TextSpan(text: '${c!.town} ', style: const TextStyle(fontWeight: FontWeight.w800)),
                            TextSpan(text: c!.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: slim ? 17 : 14, letterSpacing: -0.5, height: 1.25, color: ink), // 작게 해서 이름이 더 보이게 (대표님 11-28: 16 → 14) · 12-06 머리 줄은 크게
                        ),
                ),
                SizedBox(width: slim ? 6 : 0),
                Icon(Icons.chevron_right_rounded, size: slim ? 22 : 20, color: ink),
              ]),
            ]),
          ),
        ),
        // 날씨 자리에 「우리 집 | 현재 위치」 (대표님 11-28: 날씨는 덜 중요 — 생활 도구·지금 우리 단지 카드에서 봄)
        if (c != null) Padding(padding: const EdgeInsets.only(left: 8), child: BaseSwitch(home: c!, compact: true, dark: dark)), // 12-07 대표님: 녹색 알약(solid) 말고 12-05 방식(옅은 회색 + 고른 쪽만 녹색)
        // 12-03 대표님: 작은 녹색 달력 → 내 기념일 · 행사·일정을 한 달 달력에 (12-07 대표님: 머리 줄에 늘 있어야 함 — 다시 넣음)
        if (c != null) Padding(padding: const EdgeInsets.only(left: 2), child: CalBtn(c: c!, plain: true, dark: dark)), // 12-12 대표님: 테두리 없이 아이콘만
        // 12-12 대표님: 맨 위 오른쪽 노란 알림 종 뺌 (알림 설정은 동네 이야기·내 정보에서)
      ]),
      ]),
    );
  }
}

// 맨 위 그림 띠 (12-01 대표님): 단지 이름·집/현위치 줄과 「지금 우리 단지」를 상자 없이 한 바탕으로.
// 그림은 화면 양 끝까지, 왼쪽(글자 쪽)은 하얗게 풀고 아래는 흰 바탕에 이음매 없이 녹아듦.
class _TopBand extends StatelessWidget {
  final Complex c;
  final Widget child;
  const _TopBand({required this.c, required this.child});
  @override
  // 12-01 대표님: 그림이 글 뒤까지 깔리니 녹색 글이 녹색 나무에 묻힘 → 그림은 오른쪽 위에 작게만,
  // 큰 글(날씨 한마디·제목) 자리는 흰 바탕으로 비워 둠. 왼쪽·아래 끝은 흰색으로 스며들게.
  // 12-01 대표님 둘째: 사진 같은 배경 대신 인트로처럼 입체 애니메이션풍 아파트 단지 그림.
  // 그림은 단지 이름 줄 바로 아래 오른쪽에 크게, 글(배출 안내·제목)은 그림 아래 흰 바탕으로 — 띠가 좀 높아져도 됨.
  // 왼쪽·아래는 그림 자체가 흰색으로 풀려 이음매 없음. 아주 천천히 숨 쉬듯 커졌다 작아짐 (움직임 최소)
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : 400.0;
        // 12-07 대표님: 그림이 너무 높음 → 높이 절반쯤인 넓은 판(1100×398)을 화면 폭 가득, 사람은 제자리에서만 움직임
        final iw = (w * 0.9).clamp(270.0, 684.0); // 12-08 대표님: 그림 90% 크기로
        final ih = iw * 426 / 1100; // 12-07: 그림 둘레 흰 여백을 잘라 내 화면 폭 가득 (오른쪽 쏠림 없앰)
        const top = 66.0; // 단지 이름·집/현위치 단추 줄은 흰 바탕 그대로, 그림은 그 아래부터
        final gap = (top + ih * 0.9 - 64).clamp(40.0, 400.0); // 머리 줄(약 64) 아래 ~ 배출 안내 줄 위
        return Stack(children: [
          Positioned(
            top: top,
            left: (w - iw) / 2,
            width: iw,
            height: ih,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              // 위·아래 끝을 흰 바탕에 스며들게 (머리 줄 아래 경계선 없게, 12-07)
              shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, 0.06, 0.88, 1]).createShader(r),
              child: const _LiveHero(),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_Header(c: c, clear: true), SizedBox(height: gap), child]),
            ),
          ),
        ]);
      });
}

// 12-01 대표님: 단지 그림 속 사람·강아지가 살짝 걷고 나무가 흔들림 (힉스필드로 만든 움직이는 그림, 끝과 처음이 같아 이음매 없이 돌아감)
// 움직이는 그림이 준비되기 전엔 정지 그림을 그대로 보여 줘 빈 화면이 없음
class _LiveHero extends StatelessWidget {
  const _LiveHero();
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        artImage('assets/art/hero.jpg', fit: BoxFit.cover, alignment: Alignment.bottomRight, filterQuality: FilterQuality.medium),
        Image.asset(
          'assets/art/hero_live.webp',
          fit: BoxFit.cover,
          alignment: Alignment.bottomRight,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          frameBuilder: (_, child, frame, sync) => frame == null && !sync ? const SizedBox.shrink() : child,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ]);
}

class _Breathe extends StatefulWidget {
  final Widget child;
  const _Breathe({required this.child});
  @override
  State<_Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<_Breathe> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat(reverse: true);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (_, child) => Transform.scale(scale: 1 + 0.025 * Curves.easeInOut.transform(a.value), alignment: Alignment.bottomCenter, child: child),
        child: widget.child,
      );
}

// ---------------- 지금 우리 단지 (맨 위 상황 맞춤 카드) ----------------
class TodayHero extends StatefulWidget {
  final Complex c;
  final bool bare; // 12-01: 상자·그림 없이 글만 (그림은 위 _TopBand 가 깔아 줌)
  final bool pill; // 12-06: 날씨 띠 안 한 줄 (글자 색·크기는 띠가 정함)
  final bool tight; // 12-06: 날씨 띠 바로 아래 — 위 여백 줄임
  final bool noWeather; // 12-06: 날씨 한마디는 위 날씨 띠에 나오니 여기선 뺌
  const TodayHero({super.key, required this.c, this.bare = false, this.pill = false, this.tight = false, this.noWeather = false});
  @override
  State<TodayHero> createState() => _TodayHeroState();
}

class _TodayHeroState extends State<TodayHero> {
  List<(Feature, Brief)> items = [];
  bool loading = true;
  int page = 0;
  Timer? auto;

  @override
  void initState() {
    super.initState();
    _load();
    auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || items.length < 2) return;
      setState(() => page = (page + 1) % items.length); // 서서히 바뀜 (페이드)
    });
  }

  @override
  void dispose() {
    auto?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final got = await Future.wait([
      for (final f in features.where((f) => f.ready && !(widget.noWeather && f.id == 'weather')))
        f.brief(widget.c, now).timeout(const Duration(seconds: 8), onTimeout: () => null).catchError((_) => null).then((b) => b == null ? null : (f, b)),
    ]);
    final list = got.whereType<(Feature, Brief)>().toList()..sort((a, b) => b.$2.score.compareTo(a.$2.score));
    if (!mounted) return;
    setState(() {
      items = list.take(5).toList();
      loading = false;
    });
  }

  Widget _slide(int i) {
    final (f, b) = items[i];
    return GestureDetector(
      key: ValueKey('slide$i${b.kicker}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => openFeature(context, f),
      child: Padding(
        // 12-01 대표님: 위 줄(버스 정보)은 글자 높이만큼 내리고 큰 글은 올려서 둘 사이를 붙임, 아래 빈 곳도 줄임
        padding: widget.tight ? const EdgeInsets.fromLTRB(20, 8, 16, 0) : widget.bare ? const EdgeInsets.fromLTRB(20, 30, 16, 0) : const EdgeInsets.fromLTRB(20, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: kLine)),
              child: LineIcon(b.icon, size: 20),
            ),
            const SizedBox(width: 7),
            Flexible(child: Text(b.kicker, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w700))),
            const SizedBox(width: 60), // 오른쪽 위 점 자리
          ]),
          // 12-11 대표님: 날씨 띠 아래(tight) 알림판 — 윗줄(오늘 급식·학교)과 큰 글 사이를 지금의 약 2/3로 줄임
          if (widget.tight) const SizedBox(height: 10) else if (widget.bare) const SizedBox(height: 12) else const Spacer(),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: b.bold),
              if (b.hot.isNotEmpty) TextSpan(text: b.hot, style: const TextStyle(color: kBlue)),
              TextSpan(text: b.rest),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.7, height: 1.25),
          ),
          const SizedBox(height: 4),
          Text(b.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kSub)),
          if (!widget.bare) const SizedBox(height: 4),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final greet = h < 6 ? '늦은 밤이에요' : h < 11 ? '좋은 아침이에요' : h < 17 ? '좋은 오후예요' : '편안한 저녁이에요';
    final bare = widget.bare;
    if (widget.pill) {
      Widget line;
      if (loading || items.isEmpty) {
        line = Text(loading ? '오늘 소식을 모으고 있어요' : '$greet · 오늘도 좋은 하루 보내세요', key: ValueKey('pl$loading'), maxLines: 1, overflow: TextOverflow.ellipsis);
      } else {
        final i = page.clamp(0, items.length - 1);
        final (f, b) = items[i];
        line = GestureDetector(
          key: ValueKey('pp$i${b.kicker}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => openFeature(context, f),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: b.bold),
              if (b.hot.isNotEmpty) TextSpan(text: b.hot, style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: b.rest),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }
      return GestureDetector(
        onHorizontalDragEnd: (d) {
          if (items.length < 2) return;
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 100) return;
          setState(() => page = (page + (v < 0 ? 1 : -1) + items.length) % items.length);
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
          child: line,
        ),
      );
    }
    return Container(
      height: widget.tight ? 108 : bare ? 130 : 168, // 12-11 대표님: tight — 아래 칼로리 줄과 버스 카드 사이를 띄우려고 98→108 (위 간격은 줄임)
      // 12-05 대표님: 아래 카드와 간격이 두 배 → 줄임 / 바탕형(bare)은 아래 글과 상자가 붙어 10 늘림 (12-05 저녁)
      decoration: bare
          ? null
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kLine),
            ),
      clipBehavior: bare ? Clip.none : Clip.antiAlias,
      child: Stack(children: [
        if (!bare) ...[
        // 12-01 대표님 그림: 밝은 아파트·공원 그림을 그대로, 글자 쪽(왼편)만 하얗게 풀고 글자는 진하게
        Positioned.fill(child: Opacity(opacity: 0.55, child: artImage('assets/art/hero_photo.jpg', fit: BoxFit.cover, alignment: const Alignment(0.8, 0.4), filterQuality: FilterQuality.medium))), // 12-01 더 옅게, 파란 하늘 뺌
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xEBFFFFFF), Color(0xA6FFFFFF), Color(0x00FFFFFF)], stops: [0, 0.42, 0.72]),
            ),
          ),
        ),
        ],
        if (loading || items.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('지금 ${widget.c.mine} · $greet', style: const TextStyle(fontSize: 12, color: kSub)),
              const SizedBox(height: 6),
              Text(loading ? '오늘 소식을 모으고 있어요' : '오늘도 좋은 하루 보내세요',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.6)),
            ]),
          )
        else
          GestureDetector(
            // 손으로 옆으로 밀어도 넘어감
            onHorizontalDragEnd: (d) {
              if (items.length < 2) return;
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 100) return;
              setState(() => page = (page + (v < 0 ? 1 : -1) + items.length) % items.length);
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (cur, prev) => Stack(children: [...prev, if (cur != null) cur]),
              child: _slide(page.clamp(0, items.length - 1)),
            ),
          ),
        // 12-06 대표님: 알림판 오른쪽 위 넘김 점(알약) 없앰 — 자동으로 넘어가고 손으로 밀어도 넘어감
      ]),
    );
  }
}

const _short = {'trash': '분리수거', 'lotto': '로또', 'weather': '날씨', 'bus': '버스', 'pharmacy': '약국', 'phonebook': '동네 가게', 'deals': '실거래가', 'subway': '지하철', 'school': '학교 생활', 'roulette': '뭐 먹지'};

// 생활 도구 작은 칸
class ToolTile extends StatelessWidget {
  final Feature f;
  const ToolTile({super.key, required this.f});
  @override
  Widget build(BuildContext context) => shadowWrap(Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () => openFeature(context, f),
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), border: Border.all(color: kCardLine)),
            child: Column(children: [
              LineIcon(f.icon, size: 34),
              const SizedBox(height: 6),
              Text(_short[f.id] ?? f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
            ]),
          ),
        ),
      ));
}


// 입체 종: 5초마다 한 번씩 「따르릉」 좌우로 떨림 (나머지 시간은 가만히)
// ignore: unused_element
class _RingBell extends StatefulWidget {
  final double size;
  const _RingBell({required this.size});
  @override
  State<_RingBell> createState() => _RingBellState();
}

class _RingBellState extends State<_RingBell> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5000))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (_, child) {
          final t = a.value * 5000; // ms
          var ang = 0.0;
          if (t < 900) {
            final k = t / 900; // 0→1 동안 점점 잦아드는 떨림
            ang = math.sin(k * math.pi * 9) * 0.38 * (1 - k);
          }
          return Transform.rotate(angle: ang, alignment: const Alignment(0, -0.85), child: child);
        },
        child: Image.asset('assets/art/tip_bell.png', width: widget.size, height: widget.size, filterQuality: FilterQuality.medium),
      );
}


// 홈 편집 단추 — 초록 테두리 알약 + 은은한 숨쉬기(테두리 빛이 천천히 커졌다 작아짐)
class _EditBtn extends StatefulWidget {
  final VoidCallback onTap;
  const _EditBtn({required this.onTap});
  @override
  State<_EditBtn> createState() => _EditBtnState();
}

class _EditBtnState extends State<_EditBtn> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  // 12-05 대표님: 80% 크기로 줄이고, 안쪽 색·번지는 빛은 없앰 → 흰 바탕 + 테두리만 천천히 진해졌다 옅어짐
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (_, child) {
          final t = Curves.easeInOut.transform(a.value);
          return Material(
            color: Colors.white,
            shape: StadiumBorder(side: BorderSide(color: kBlue.withValues(alpha: 0.35 + 0.45 * t))),
            child: child,
          );
        },
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: widget.onTap,
          // 12-06 대표님: 잘 안 보인다며 크게 — 글자·아이콘·여백 키움
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.tune_rounded, size: 20, color: kBlue),
              SizedBox(width: 7),
              Text('홈 편집', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.4)),
              SizedBox(width: 8),
              Text('카드 순서·켜고 끄기', style: TextStyle(fontSize: 12.5, color: kSub, letterSpacing: -0.3)),
            ]),
          ),
        ),
      );
}


// 12-19 ③ 「자주 쓰시는 ○○을 위로 올렸어요」 — 되돌리기 · 닫기
class _SmartNotice extends StatelessWidget {
  const _SmartNotice();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: smartNotice,
        builder: (context, n, _) {
          if (n == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              decoration: BoxDecoration(color: kSoftGreen, borderRadius: BorderRadius.circular(kRadius)),
              child: Row(children: [
                const Icon(Icons.north_rounded, size: 16, color: kBlue),
                const SizedBox(width: 6),
                Expanded(child: Text(n.text, maxLines: 2, style: const TextStyle(fontSize: 12.5, color: kInk, fontWeight: FontWeight.w700, height: 1.3))),
                TextButton(
                  onPressed: () {
                    applyHomeLayout(n.undo);
                    smartNotice.value = null;
                  },
                  child: const Text('되돌리기', style: TextStyle(fontSize: 12.5, color: kBlue, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: '닫기',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => smartNotice.value = null,
                  icon: const Icon(Icons.close_rounded, size: 17, color: kMute),
                ),
              ]),
            ),
          );
        },
      );
}

// 12-19 ④ 이번 주 추천 기능 — 아직 안 써 본 기능을 일주일에 하나씩 (써 보기 · 홈에 두기 · 이번 주 닫기)
class _TipCard extends StatefulWidget {
  final Set<String> onHome;
  const _TipCard({super.key, required this.onHome});
  @override
  State<_TipCard> createState() => _TipCardState();
}

class _TipCardState extends State<_TipCard> {
  String? fid;
  bool closed = false;

  @override
  void initState() {
    super.initState();
    tipOfWeek(widget.onHome).then((v) {
      if (mounted) setState(() => fid = v);
    });
  }

  // 홈에 둘 수 있는 칸 (큰 카드가 있는 기능만)
  String? _blockId(BuildContext context) {
    final c = complex.value;
    final id = fid;
    if (c == null || id == null) return null;
    final base = defaultBlocks(context, c, today: () => const SizedBox(), card: (_) => const SizedBox());
    for (final p in ['f:', 'm:', 'r:', 'w:']) {
      final key = id == 'go' ? 'w:go' : '$p$id';
      if (base.any((b) => b.id == key)) return key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final id = fid;
    if (id == null || closed) return const SizedBox.shrink();
    final name = id == 'go' ? '어디로 가세요? 길찾기' : (featureById(id)?.name ?? '');
    final icon = id == 'go' ? 'goroute' : (featureById(id)?.icon ?? 'pin');
    final bid = _blockId(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
        decoration: homeCardBox(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('이번 주 추천 기능', style: TextStyle(fontSize: 11.5, color: kBlue, fontWeight: FontWeight.w800)),
            const Spacer(),
            InkWell(
              onTap: () {
                closeTipThisWeek();
                setState(() => closed = true);
              },
              child: const Padding(padding: EdgeInsets.fromLTRB(8, 2, 8, 2), child: Text('이번 주 닫기', style: TextStyle(fontSize: 11, color: kMute))),
            ),
          ]),
          const SizedBox(height: 8),
          InkWell(
            onTap: () async {
              await markSeen(id);
              if (context.mounted) await openFound(context, id);
              if (mounted) setState(() => closed = true);
            },
            child: Row(children: [
              LineIcon(icon, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                  const SizedBox(height: 2),
                  Text(kTipLines[id] ?? '', maxLines: 2, style: const TextStyle(fontSize: 12, color: kSub, height: 1.35)),
                ]),
              ),
              const SizedBox(width: 6),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 34,
                child: Btn('써 보기', primary: true, h: 34, onTap: () async {
                  await markSeen(id);
                  if (context.mounted) await openFound(context, id);
                  if (mounted) setState(() => closed = true);
                }),
              ),
            ),
            if (bid != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: Btn('홈에 두기', h: 34, onTap: () async {
                    final c = complex.value;
                    if (c == null) return;
                    await markSeen(id);
                    if (!context.mounted) return;
                    final base = defaultBlocks(context, c, today: () => const SizedBox(), card: (_) => const SizedBox());
                    await setHomeSize(bid, true);
                    await moveBlockUp(bid, base, at: 2);
                  }),
                ),
              ),
            ],
            const SizedBox(width: 8),
          ]),
        ]),
      ),
    );
  }
}

// 12-20 대표님: 큰 카드 감싸기 — 카드 안에 ⋮(HomeMore)가 없으면 오른쪽 위 모서리에 대신 띄움
class _CardMenuWrap extends StatefulWidget {
  final Widget child;
  final VoidCallback onMenu;
  const _CardMenuWrap({required this.child, required this.onMenu});
  @override
  State<_CardMenuWrap> createState() => _CardMenuWrapState();
}

class _CardMenuWrapState extends State<_CardMenuWrap> {
  // 카드 안 ⋮ 자리 (닫힐 때 늦게 비워질 수 있어 따로 버리지 않음)
  final anchor = ValueNotifier<HomeMoreAnchor?>(null);
  final _stack = GlobalKey();
  bool ready = false; // 카드가 처음 그려질 틈을 준 뒤에 「⋮ 자리가 없으면 모서리에」를 판단
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => ready = true);
    });
  }

  // ⋮ 자리의 세로 위치 (카드 맨 위에서) — 못 구하면 null
  double? _top(HomeMoreAnchor? a) {
    final st = _stack.currentContext?.findRenderObject();
    if (a == null || !a.box.attached || st is! RenderBox || !st.attached) return null;
    try {
      return a.box.localToGlobal(Offset.zero, ancestor: st).dy;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => HomeCardScope(
        onMenu: widget.onMenu,
        anchor: anchor,
        child: Stack(key: _stack, children: [
          widget.child,
          // 12-20 대표님: ⋮ 는 모든 카드에서 오른쪽 끝 같은 자리(「내 차」 카드 기준) — 세로는 그 카드 맨 위 줄 높이
          ValueListenableBuilder<HomeMoreAnchor?>(
            valueListenable: anchor,
            builder: (_, a, __) {
              final y = _top(a);
              if (y == null && !ready) return const SizedBox.shrink();
              return Positioned(
                top: y ?? 2,
                right: kMoreInset,
                child: HomeMoreDots(onTap: widget.onMenu, color: a?.color ?? const Color(0xFFB9C0C8)),
              );
            },
          ),
        ]),
      );
}

// 12-20 대표님: 홈 위쪽 「홈 편집」 단추 — 찾기 칸과 같은 높이·같은 테두리의 작은 칸
class _TopEditBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _TopEditBtn({required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '홈 편집',
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: homeCardBox(),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.tune_rounded, size: 17, color: kBlue),
              SizedBox(width: 4),
              Text('홈 편집', maxLines: 1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.4)),
            ]),
          ),
        ),
      );
}

// 12-20 대표님: 처음 온 분께 한 번만 보여 주는 작은 말풍선 「카드 오른쪽 위 ⋮ 로 필요한 것만 남기세요」
class _MoreTip extends StatefulWidget {
  const _MoreTip();
  static const _key = 'home.moreTipDone';
  static final hide = ValueNotifier<bool?>(null);
  static void done() {
    hide.value = true;
    prefSet(_key, '1');
  }

  @override
  State<_MoreTip> createState() => _MoreTipState();
}

class _MoreTipState extends State<_MoreTip> {
  @override
  void initState() {
    super.initState();
    if (_MoreTip.hide.value == null) {
      prefGet(_MoreTip._key).then((v) => _MoreTip.hide.value ??= v == '1');
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool?>(
        valueListenable: _MoreTip.hide,
        builder: (_, h, __) {
          if (h != false) return const SizedBox.shrink();
          // 작은 말풍선: 흰 바탕 · 옅은 선 · 옅은 그림자 · 아래 오른쪽 꼬리(카드 ⋮ 쪽) — 누르면 닫힘
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child)),
            child: GestureDetector(
              onTap: _MoreTip.done,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(11, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kCardLine),
                    boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10)],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '카드 오른쪽 위 '),
                        TextSpan(text: '⋮', style: TextStyle(fontWeight: FontWeight.w900, color: kBlue)),
                        TextSpan(text: ' 로\n'),
                        TextSpan(text: '필요한 것만 남기세요', style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                      ]),
                      style: TextStyle(fontSize: 12, height: 1.35, color: kSub, letterSpacing: -0.4),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.close_rounded, size: 14, color: kMute),
                  ]),
                ),
                Padding(padding: const EdgeInsets.only(right: 14), child: CustomPaint(size: const Size(12, 7), painter: _TailPainter())),
              ]),
            ),
          );
        },
      );
}

// 말풍선 아래 꼬리 (흰 삼각형 + 옅은 선)
class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(0, -1)
      ..lineTo(s.width / 2, s.height)
      ..lineTo(s.width, -1);
    c.drawPath(p, Paint()..color = Colors.white);
    c.drawPath(p, Paint()
      ..color = kCardLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
