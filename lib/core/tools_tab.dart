// 생활 도구 탭 (본부 방만 고침): 등록된 모든 기능을 칸으로
// 대표님 시안(11-24) 참고: 위 하늘색 띠 + 그림, 흰 칸 안 아이콘 뒤에 옅은 색 빛, 한 줄에 4개
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../features/registry.dart';
import 'feature.dart';
import 'icons.dart';
import 'theme.dart';
import 'remote.dart';
import 'data.dart';
import 'complex_pick.dart';
import 'guide.dart';
import 'home.dart';
import 'ui.dart';
import '../features/board/noti.dart';
import 'back_nav.dart';
import 'here.dart';
import 'installstat.dart' show logUse;
import 'find.dart' show FindBar;
import '../features/subway/lines_page.dart';
import '../features/bus/go_page.dart' show GoPage;

// 아이콘 뒤 옅은 빛 (칸마다 조금씩 다른 색)
// 칸이 좁아 이름은 짧게 (낱말 중간에서 줄 바뀜 없게)
const _short = {'weather': '날씨·미세먼지', 'board': '단지 이야기', 'events': '행사·축제', 'trash': '분리수거', 'pharmacy': '문 연 약국', 'postcode': '택배·우편', 'deals': '최근 거래', 'bus': '단지 앞 버스', 'roulette': '오늘 뭐 먹지?', 'school': '학교 생활', 'parking': '주차 어디?', 'mycar': '내 차 어디?', 'toilet': '공중화장실', 'culture': '우리동네 문화', 'medical': '의료·안전', 'baby': '육아', 'pet': '반려동물', 'subwaymap': '지하철 노선도', 'goroute': '길찾기', 'timer': '타이머', 'sound': '소음 측정', 'calc': '계산기'};

// 테마 방 안으로 들어간 기능 — 생활 도구 칸에는 안 보임 (홈 카드·지도는 그대로). 12-09 행사·축제 → 우리동네 문화
const _inTheme = {'events'};

// 생활 도구 묶음 (12-09 대표님: 「교통정보·자동차생활처럼 제목 적고 한 줄로 아이콘」)
// 12-10 대표님: 「메뉴가 많으니 그룹과 분류도 잘 나눠야」 — 쓰는 때(급할 때·매일·가끔·놀 때) 기준으로 다시 묶음.
// 묶음 순서 = 자주·급하게 찾는 순, 묶음 안 순서도 자주 쓰는 순. 한 묶음은 4~6칸 (휴대폰 4칸 기준 1~2줄)
const _groups = <(String, String, List<String>)>[
  ('교통', '정보', ['goroute', 'bus', 'subway', 'subwaymap', 'traffic']), // 12-13 대표님: 길찾기(버스·지하철 통합)를 밖으로 빼서 맨 앞 // 12-12 대표님: 지하철 노선도도 교통 정보에 (길면 2줄)
  ('의료', '긴급', ['medical', 'pharmacy']), // 급할 때 — 문 연 약국은 중요해서 의료·안전 안 약국 탭과 겹쳐도 따로 칸 (12-10 대표님)
  ('날씨', '일정', ['weather', 'schedule', 'anniv', 'alarm']), // 매일
  ('동네', '생활', ['phonebook', 'trash', 'toilet', 'postcode', 'benefit', 'deals', 'board', 'pet']), // 12-11 대표님: 공중화장실은 의료·긴급 → 동네 생활로 · 12-14 반려동물은 「가족 생활」에서 여기로
  ('자동차', '생활', ['gas', 'charger', 'parking', 'mycar']),
  ('아이', '학교', ['school', 'baby']), // 12-14 대표님: 「가족 생활」 → 「아이·학교」 (육아·학교 묶음, 매일 보는 학교 생활이 앞)
  ('편의', '도구', ['calc', 'timer', 'unit', 'checklist', 'ruler', 'level', 'sound']), // 12-12 대표님: 작은 편의 도구를 하나씩 한 페이지로 (1번 단위 변환, 2번 체크리스트)
  ('문화', '여가', ['culture', 'roulette', 'lotto', 'fun']), // 행사·공연 + 재미
];

const _glow = [Color(0xFFFFE7B8), Color(0xFFD6F8E4), Color(0xFFE2FAEC), Color(0xFFFFD9DF), Color(0xFFD5F3DE), Color(0xFFFFE2CC)];

class ToolsTab extends StatelessWidget {
  const ToolsTab({super.key});
  @override
  Widget build(BuildContext context) {
    // 12-07 대표님: 가나다순 (보이는 이름 기준) — 예전 「화장실 맨 앞」은 이 순서로 바뀜
    String label(f) => _short[f.id] ?? f.name;
    final list = [...features.where((f) => !_inTheme.contains(f.id)), if (featureById('subway') != null) _LinesTool(), if (featureById('bus') != null) _GoTool()];
    // 묶음 (12-09 대표님) — 묶음에 없는 새 기능은 맨 아래 「그 밖의 도구」에 가나다순
    final groups = <(String, String, List<Feature>)>[];
    final used = <String>{};
    for (final g in _groups) {
      final l = [for (final id in g.$3) ...list.where((f) => f.id == id)];
      used.addAll(g.$3);
      if (l.isNotEmpty) groups.add((g.$1, g.$2, l));
    }
    final rest = list.where((f) => !used.contains(f.id)).toList()..sort((a, b) => label(a).compareTo(label(b)));
    if (rest.isNotEmpty) groups.add(('그 밖의', '도구', rest));
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(children: [
        // 12-01 대표님: 위 배경 그림 빼기 (유치함) — 흰 바탕에 제목·아이콘만
        ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: 76 + top, // 제목과 칸 사이 반으로 (대표님 11-28) · 12-01 배경 뺀 만큼 줄임
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Stack(children: [
            Positioned(
              left: kPad,
              top: 22,
              child: const PillHead('생활 도구', inset: kPad),
            ),
          ]),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // 12-19 대표님: 기능이 많아 찾기 어려움 → 맨 위에 말하듯 찾기 칸
              const FindBar(),
              const SizedBox(height: 22),
              // 12-09 대표님: 항목이 많아 묶음으로 — 묶음 제목 + 아이콘 한 줄 (넘치면 옆으로 밀기)
              LayoutBuilder(builder: (context, c) {
                // 12-09 대표님: 옆으로 밀지 말고 길면 2줄로 — 휴대폰 4칸, 넓은 화면 6칸씩 줄바꿈
                final cols = c.maxWidth > 560 ? 6 : 4;
                const gap = 9.0;
                final w = (c.maxWidth - gap * (cols - 1)) / cols;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (gn, g) in groups.indexed) ...[
                    MixTitle(g.$1, g.$2, size: 16),
                    const SizedBox(height: 10),
                    Wrap(spacing: gap, runSpacing: gap, children: [
                      for (final (k, f) in g.$3.indexed) _ToolTile(f: f, w: w, glow: _glow[(gn * 2 + k) % _glow.length]),
                    ]),
                    const SizedBox(height: 24),
                  ],
                ]);
              }),
              const SizedBox(height: 26),
              const _AppSettings(),
              ]),
            ),
          ),
        ),
      ]),
      ]),
    );
  }
}

// 생활 도구 맨 아래 「앱 설정」 (대표님 11-27): 사용 방법 띠 + 자주 바꾸는 설정 네 칸
class _AppSettings extends StatelessWidget {
  const _AppSettings();
  @override
  Widget build(BuildContext context) {
    final c = complex.value;
    final items = <(String, String, VoidCallback?)>[
      (_flatHome, '홈 꾸미기', c == null ? null : () => openHomeEditFor(context, c)),
      (c?.isHome == true ? _flatHome : _flatApt, c?.mine ?? '사는 곳', () => pickComplex(context)),
      (_flatBell, '알림 설정', c == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoardNotiPage(c: c)))),
      (_flatGuide, '사용 방법', () => openGuide(context)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const MixTitle('앱', '설정', size: 17),
      const SizedBox(height: 10),
      // 사용 방법 띠
      shadowWrap(Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: () => openGuide(context),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            decoration: cardBox(shadow: false),
            child: Row(children: [
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '처음이세요? ', style: TextStyle(fontWeight: FontWeight.w300)),
                    TextSpan(text: '$kAppName 사용 방법', style: TextStyle(fontWeight: FontWeight.w800)),
                  ]), style: TextStyle(fontSize: 15, letterSpacing: -0.4)),
                  SizedBox(height: 3),
                  Text('사는 곳 고르기부터 홈 꾸미기까지, 그림으로 쉽게', style: TextStyle(fontSize: 12, color: kSub)),
                ]),
              ),
              SvgPicture.string(_flatGuide, width: 40, height: 40), // 12-01 대표님: 사용 방법은 입체 말고 평면
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: kMute),
            ]),
          ),
        ),
      )),
      const SizedBox(height: 9),
      Row(children: [
        for (final (k, it) in items.indexed) ...[
          if (k > 0) const SizedBox(width: 9),
          Expanded(
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(kRadius),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRadius),
                onTap: it.$3,
                child: Ink(
                  height: 78,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: const Color(0xFFDCE6E0))),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Opacity(opacity: it.$3 == null ? 0.4 : 1, child: SvgPicture.string(it.$1, width: 30, height: 30)),
                    const SizedBox(height: 6),
                    Text(it.$2, maxLines: 1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
    ]);
  }
}


// 12-01 대표님: 앱 설정 칸 아이콘은 입체 말고 평면 — 가는 선 + 옅은 민트 면, 너무 꾸미지 않게
const _st = 'fill="none" stroke="#1F7A4A" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"';
const _flatHome = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<rect x="8" y="8" width="13" height="13" rx="3" fill="#DDF3E6"/><rect x="27" y="8" width="13" height="13" rx="3" fill="#DDF3E6"/><rect x="8" y="27" width="13" height="13" rx="3" fill="#DDF3E6"/>'
    '<rect x="8" y="8" width="13" height="13" rx="3" $_st/><rect x="27" y="8" width="13" height="13" rx="3" $_st/><rect x="8" y="27" width="13" height="13" rx="3" $_st/>'
    '<path d="M33.5 28v12M27.5 34h12" $_st/></svg>';
const _flatApt = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<rect x="10" y="9" width="17" height="31" rx="2.5" fill="#DDF3E6"/><rect x="27" y="19" width="12" height="21" rx="2.5" fill="#DDF3E6"/>'
    '<rect x="10" y="9" width="17" height="31" rx="2.5" $_st/><path d="M27 19h9.5a2.5 2.5 0 0 1 2.5 2.5V40H27" $_st/>'
    '<path d="M15 15h7M15 21h7M15 27h7M32 25h3M32 31h3M7 40h35" $_st/></svg>';
const _flatBell = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<path d="M14 32V22a10 10 0 0 1 20 0v10l3 4H11z" fill="#DDF3E6"/>'
    '<path d="M14 32V22a10 10 0 0 1 20 0v10l3 4H11z" $_st/><path d="M20 39.5a4.2 4.2 0 0 0 8 0M24 8.5v3.5" $_st/></svg>';
const _flatGuide = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<path d="M7 12c6-2 11-1.5 17 2v25c-6-3.5-11-4-17-2z" fill="#DDF3E6"/><path d="M41 12c-6-2-11-1.5-17 2v25c6-3.5 11-4 17-2z" fill="#F2FAF5"/>'
    '<path d="M7 12c6-2 11-1.5 17 2v25c-6-3.5-11-4-17-2zM41 12c-6-2-11-1.5-17 2v25c6-3.5 11-4 17-2z" $_st/>'
    '<path d="M29 20c3-1 5-1 8 0M29 26c3-1 5-1 8 0" $_st/></svg>';

// 생활 도구 칸 하나 (흰 상자 + 옅은 빛 + 입체 아이콘 + 이름)
class _ToolTile extends StatelessWidget {
  final Feature f;
  final double w;
  final Color glow;
  const _ToolTile({required this.f, required this.w, required this.glow});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: w,
        height: w * 1.12,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => f is _LinesTool ? _openLines(context) : (f is _GoTool ? _openGo(context) : openFeature(context, f)),
            child: Ink(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFE8F3ED)),
                boxShadow: const [BoxShadow(color: Color(0x1417472B), blurRadius: 10)],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stack(alignment: Alignment.center, children: [
                  Container(
                    width: w * 0.62,
                    height: w * 0.62,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [glow, glow.withValues(alpha: 0)])),
                  ),
                  LineIcon(f.icon, size: w * 0.44),
                ]),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_short[f.id] ?? f.name, maxLines: 1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.4)),
                  ),
                ),
                if (!f.ready)
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xFFEFF2F6), borderRadius: BorderRadius.circular(5)),
                    child: const Text('준비 중', style: TextStyle(fontSize: 9.5, color: kSub)),
                  ),
              ]),
            ),
          ),
        ),
      );
}

// 12-12 대표님: 생활 도구 「교통 정보」에 지하철 노선도 칸 — 등록부 기능이 아니라 이 탭에만 있는 칸 (지하철 기능의 노선도 화면을 바로 연다)
class _LinesTool extends Feature {
  @override
  String get id => 'subwaymap';
  @override
  String get name => '지하철 노선도';
  @override
  String get icon => 'subwaymap';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 99;
  @override
  String get version => '1';
  @override
  bool get ready => true;
  @override
  Widget page(BuildContext context, Complex c) => LinesPage(c: c);
}

void _openLines(BuildContext context) {
  final c = complex.value;
  if (c == null) return;
  logUse('subwaymap');
  pushNearby(context, 'subway', c, (b) => LinesPage(c: b));
}

// 12-13 대표님: 「어디로 가세요?」 길찾기를 버스·지하철 밖으로 빼서 생활 도구 「교통 정보」에 한 칸 — 버스·지하철을 함께 찾는 통합 길찾기
class _GoTool extends Feature {
  @override
  String get id => 'goroute';
  @override
  String get name => '길찾기';
  @override
  String get icon => 'goroute';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 98;
  @override
  String get version => '1';
  @override
  bool get ready => true;
  @override
  Widget page(BuildContext context, Complex c) => GoPage(c: c);
}

void _openGo(BuildContext context) {
  final c = complex.value;
  if (c == null) return;
  logUse('goroute');
  Navigator.push(context, MaterialPageRoute(builder: (_) => GoPage(c: c)));
}
