// 우리 동네 육아 — 테마 첫 화면 (반려동물 방처럼: 위에 탭을 늘어놓지 않고 안에 칸 목록)
// 맨 위: 「밤에 아이가 아프면」 (이 칸의 대표 기능) · 그 아래: 칸 8개 · 우리 아이 줄 · 자료 안내
// 12-09 소아과·밤 진료·놀이터 자료 연결 (나머지 칸은 준비 화면)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/places.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../registry.dart' show featureById;
import 'data.dart';
import 'places.dart';

// 밤(저녁 6시~아침 9시)·주말이면 「지금」 기준으로 말한다
bool babyNightNow(DateTime t) => t.hour >= 18 || t.hour < 9 || t.weekday >= 6;

class BabyHub extends StatelessWidget {
  final Complex complex;
  const BabyHub({super.key, required this.complex});

  void _open(BuildContext context, BabyTile t) {
    final c = complex;
    final Widget page = switch (t.id) {
      'peds' => PlacesPage(title: '가까운 소아과', icon: t.icon, at: c.pos, atName: c.name, load: pedsNear, top: pedsTop(false), chips: const ['야간 진료', '오늘 휴일 진료'], empty: '5km 안에서 소아청소년과를 찾지 못했어요'),
      'moon' => PlacesPage(title: '밤·휴일 소아 진료', icon: t.icon, at: c.pos, atName: c.name, load: nightPeds, top: pedsTop(true), empty: '오늘 밤·휴일에 진료하는 소아과를 5km 안에서 찾지 못했어요.\n급하면 119(응급의료 상담)에 전화하세요.'),
      'play' => PlacesPage(title: '놀이터', icon: t.icon, at: c.pos, atName: c.name, load: playNear, chips: const ['실내', '실외', '공원', '아파트', '키즈카페'], note: '행정안전부 어린이놀이시설 정보 (운영 중인 곳). 아파트 놀이터는 입주민 전용일 수 있어요.'),
      _ => BabySoonPage(tile: t, complex: c),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final c = complex;
    return DetailPage(
      title: '우리 동네 육아',
      icon: 'baby',
      white: false,
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 30), children: [
        // 12-11 대표님(밤): 박스를 없앤 뒤 칸들이 떠 보이던 것 — 칸 사이는 화면 끝까지 닿는 옅은 띠로 나누고,
        // 글자는 모두 화면 여백 선에 맞춤 (안쪽 들여쓰기 없앰)
        _NightCard(onOpen: (id) => _open(context, kBabyTiles.firstWhere((t) => t.id == id))),
        const _Band(),
        const MixTitle('육아', '생활', size: 16),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (ctx, box) {
          final tiles = kBabyTiles.where((t) => t.ready).toList(); // 12-09 대표님: 자료 없는 빈 칸은 붙일 때까지 숨김
          final max = box.maxWidth > 520 ? 8 : 4;
          final per = tiles.length < max ? tiles.length.clamp(1, max) : max; // 칸이 적으면 한 줄을 고르게 나눠 오른쪽이 비지 않게
          final w = box.maxWidth / per;
          return Wrap(children: [
            for (final t in tiles)
              SizedBox(
                width: w,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _open(context, t),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                    child: Column(children: [
                      SizedBox(width: 58, height: 58, child: Center(child: LineIcon(t.icon, size: 54))),
                      const SizedBox(height: 6),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(t.name, maxLines: 1, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: kInk))),
                      const SizedBox(height: 1),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(t.sub, maxLines: 1, style: T.tiny)),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
        const _Band(),
        const _KidRow(),
        const SizedBox(height: 22),
        Text('${c.name} 둘레 기준 · 공공 자료는 늦을 수 있어요. 병원은 방문 전 전화로 확인하세요.', style: T.tiny),
      ]),
    );
  }
}

// 칸 나눔 띠 — 박스 대신 화면 끝까지 닿는 옅은 회색 띠 (12-11 대표님 밤: 박스 뺀 자리 보완)
class _Band extends StatelessWidget {
  const _Band();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Transform.scale(scaleX: 1 + 2 * kPad / (MediaQuery.sizeOf(context).width - 2 * kPad).clamp(1.0, 9999.0), child: Container(height: 8, color: const Color(0xFFF3F5F7))),
      );
}

// 「밤에 아이가 아프면」 — 열이 나는 밤에 이 앱을 여는 이유가 되도록 맨 위에 크게
class _NightCard extends StatelessWidget {
  final void Function(String id) onOpen;
  const _NightCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final night = babyNightNow(DateTime.now());
    final rows = <(String, String, String, String)>[
      // 칸 id, 아이콘, 이름, 설명
      ('moon', 'night', night ? '지금 문 연 달빛어린이병원' : '달빛어린이병원', '밤·휴일 소아 진료'),
      ('peds', 'hosp', night ? '지금 진료 중인 소아과' : '가까운 소아과', '토요일·야간 진료 표시'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          const LineIcon('night', size: 52),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const MixTitle('밤에 아이가', '아프면', size: 19),
              const SizedBox(height: 3),
              Text(night ? '응급실까지 가지 않아도 되는 곳부터 찾아 드려요' : '열이 나는 밤을 위해 미리 알아 두세요', style: T.small),
            ]),
          ),
          if (night) const Pill('지금 밤·휴일', color: kBlue, bg: kSoft),
        ]),
        const SizedBox(height: 14),
        for (final r in rows)
          InkWell(
            onTap: () => onOpen(r.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
              child: Row(children: [
                LineIcon(r.$2, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.$3, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                    const SizedBox(height: 1),
                    Text(r.$4, style: T.tiny),
                  ]),
                ),
                const Icon(Icons.chevron_right, size: 18, color: kSub),
              ]),
            ),
          ),
        Container(height: 1, color: kLine),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Btn('119 전화', icon: 'phone', h: 44, onTap: () => callTel('119'))),
          const SizedBox(width: 10),
          Expanded(child: Btn('소아과 찾기', icon: 'hosp', h: 44, primary: true, onTap: () => onOpen('peds'))),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1, right: 5), child: Icon(Icons.error_outline_rounded, size: 14, color: Color(0xFFE0603A))),
          Expanded(child: Text('숨쉬기 힘들어하거나, 축 처지거나, 경련이 있으면 바로 119에 전화하세요.', style: T.tiny.copyWith(color: const Color(0xFF8A5040)))),
        ]),
      ]);
  }
}

// 우리 아이 줄 — 아이를 등록하면 개월 수에 맞는 접종·어린이집 알림 (다음 단계, 로그인한 집만 백업)
class _KidRow extends StatelessWidget {
  const _KidRow();
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.zero,
        child: Row(children: [
          const LineIcon('baby', size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('우리 아이 등록', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              const SizedBox(height: 1),
              Text('생일만 넣으면 다음 예방접종·검진 날을 챙겨 드려요', style: T.tiny),
            ]),
          ),
          const ComingSoon('곧 열려요'),
        ]),
      );
}

// 칸 준비 화면 — 이 칸에 무엇이 나올지와 붙일 자료를 보여 준다 (자료를 붙이면 전문 화면으로 바꿈)
class BabySoonPage extends StatelessWidget {
  final BabyTile tile;
  final Complex complex;
  const BabySoonPage({super.key, required this.tile, required this.complex});

  @override
  Widget build(BuildContext context) {
    final t = tile;
    final benefit = t.id == 'money' ? featureById('benefit') : null;
    return DetailPage(
      title: t.name,
      icon: t.icon,
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 22, kPad, 30), children: [
        Center(child: LineIcon(t.icon, size: 64)),
        const SizedBox(height: 14),
        Center(child: Text(t.intro, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.4))),
        const SizedBox(height: 6),
        const Center(child: ComingSoon('지금 자료를 연결하고 있어요')),
        const SizedBox(height: 22),
        Container(
          decoration: cardBox(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('이 칸에서 보여 드릴 것', style: T.title),
            const SizedBox(height: 8),
            for (final s in t.shows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 7, right: 8), child: SizedBox(width: 4, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: kSub, shape: BoxShape.circle)))),
                  Expanded(child: Text(s, style: T.body)),
                ]),
              ),
          ]),
        ),
        if (t.id == 'nursing' && featureById('toilet') != null) ...[
          const SizedBox(height: 14),
          Btn('지금은 기저귀 교환대 있는 공중화장실로 찾기', icon: 'toilet', primary: true, onTap: () => openFeature(context, featureById('toilet')!)),
        ],
        if (benefit != null) ...[
          const SizedBox(height: 14),
          Btn('지금은 「지원금·혜택」에서 보기', icon: 'benefit', primary: true, onTap: () => openFeature(context, benefit)),
        ],
        const SizedBox(height: 18),
        Text('자료: ${t.src.join(' · ')}', style: T.tiny),
      ]),
    );
  }
}
