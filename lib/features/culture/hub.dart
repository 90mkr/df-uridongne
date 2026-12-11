// 우리동네 문화 — 테마 첫 화면 (육아·반려동물 방처럼: 위에 탭을 늘어놓지 않고 안에 칸 목록)
// 맨 위: 문화가 있는 날(매주 수요일) 한 줄 · 우리 동네 행사·축제(사진 가로 넘김) · 칸 8개 · 자료 안내
// 행사는 이미 돌아가는 주변 행사·축제(events) 자료를 그대로 씀 (행사 담당: 본부)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/here.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../events/data.dart';
import '../events/page.dart';
import '../../core/places.dart';
import 'data.dart';
import 'places.dart';

const _wk = ['', '월', '화', '수', '목', '금', '토', '일'];

class CultureHub extends StatelessWidget {
  final Complex complex;
  const CultureHub({super.key, required this.complex});

  void _openEvents(BuildContext context, [Ev? e]) {
    pushNearby(context, 'events', complex, (b) => EventsPage(c: b));
    if (e != null) Future.delayed(const Duration(milliseconds: 380), () => context.mounted ? showEvent(context, e, complex) : null);
  }

  void _open(BuildContext context, CultureTile t) {
    if (t.id == 'events') return _openEvents(context);
    final c = complex;
    final now = DateTime.now();
    final Widget page = switch (t.id) {
      'library' => PlacesPage(title: '도서관', icon: t.icon, at: c.pos, atName: c.name, load: libraryNear, chips: const ['공공', '작은'], note: '공공데이터포털 전국도서관표준데이터 기준이에요. 쉬는 날은 도서관 사정에 따라 바뀔 수 있어요.'),
      'exhibit' => PlacesPage(title: '전시 · 박물관·미술관', icon: t.icon, at: c.pos, atName: c.name, load: exhibitNear, chips: const ['전시', '박물관', '미술관', '무료'], line: showLine, note: '한국문화정보원 문화정보 · 전국박물관미술관정보표준데이터 기준이에요.'),
      'show' => PlacesPage(title: '공연', icon: t.icon, at: c.pos, atName: c.name, load: showNear, chips: const ['연극', '뮤지컬', '음악', '국악', '무용', '아동'], line: showLine, empty: '15km 안에서 두 달 안 공연을 찾지 못했어요', note: '한국문화정보원 한눈에보는문화정보 기준이에요. 예매는 공연장에서 확인하세요.'),
      'movie' => PlacesPage(title: '영화관', icon: t.icon, at: c.pos, atName: c.name, load: movieNear, top: wedTop(now), note: '행정안전부 영화상영관 인허가 정보(영업 중) 기준이에요.'),
      'class' => ClassPage(complex: c),
      _ => CultureSoonPage(tile: t, complex: c),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final c = complex;
    return DetailPage(
      title: '우리동네 문화',
      icon: 'culture',
      white: false,
      // 12-12 대표님 「어디가 어딘지 구분이」: 구간마다 회색 띠 + 같은 모양 제목
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 30), children: [
        const _CultureDay(),
        const SectionBand(),
        _EventsBlock(c: c, onOpen: (e) => _openEvents(context, e)),
        const SectionBand(),
        const MixTitle('문화', ' 생활 바로가기', size: 17),
        const SizedBox(height: 6),
        Container(
          decoration: cardBox(),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(builder: (ctx, box) {
            final per = box.maxWidth > 520 ? 8 : 4; // 칸 8개: 휴대폰 4칸씩 2줄, 넓은 화면 한 줄
            final w = box.maxWidth / per;
            return Wrap(children: [
              for (final t in kCultureTiles.where((t) => t.ready)) // 12-09 대표님: 자료 없는 빈 칸은 붙일 때까지 숨김
                SizedBox(
                  width: w,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => _open(context, t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                      child: Column(children: [
                        SizedBox(width: 40, height: 40, child: Center(child: LineIcon(t.icon, size: 32))) // 12-12 대표님: 생활 도구 첫 화면처럼 조금 작게,
                        const SizedBox(height: 6),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(t.name, maxLines: 1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(t.sub, maxLines: 1, style: T.tiny)),
                      ]),
                    ),
                  ),
                ),
            ]);
          }),
        ),
        const SectionBand(gap: 16),
        Text('${c.name} 둘레 기준 · 행사는 바뀔 수 있어요. 가기 전에 주최 측에 확인하세요.', style: T.tiny),
      ]),
    );
  }
}

// 문화가 있는 날 — 2026년 4월부터 매주 수요일 (영화 할인은 둘째·마지막 수요일 오후 5~9시)
class _CultureDay extends StatelessWidget {
  const _CultureDay();
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final wed = nextWednesday(now);
    final today = wed.day == now.day && wed.month == now.month;
    final movie = movieWednesday(wed);
    return Container(
      decoration: cardBox(),
      padding: EdgeInsets.zero,
      child: Row(children: [
        const LineIcon('culture', size: 44),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(
                  today ? '오늘은 문화가 있는 날' : '다음 문화가 있는 날 · ${wed.month}월 ${wed.day}일(${_wk[wed.weekday]})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                ),
              ),
              if (today) ...[const SizedBox(width: 6), const Pill('오늘', color: kBlue, bg: kSoft)],
            ]),
            const SizedBox(height: 2),
            Text('매주 수요일 · 박물관·미술관 무료·연장 개방, 공연 할인, 도서관 두 배 대출', style: T.tiny),
            if (movie) Text('이날은 영화 할인도 (오후 5~9시)', style: T.tiny.copyWith(color: kBlue, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}

// 우리 동네 행사·축제 — 진행 중·사진 있는 것 먼저, 사진 가로 넘김
class _EventsBlock extends StatefulWidget {
  final Complex c;
  final void Function(Ev? e) onOpen;
  const _EventsBlock({required this.c, required this.onOpen});
  @override
  State<_EventsBlock> createState() => _EventsBlockState();
}

class _EventsBlockState extends State<_EventsBlock> {
  List<Ev>? l;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = widget.c;
    List<Ev> v;
    try {
      final a = await autoEvents(c.areaId);
      final b = await localEvents(c);
      v = [...b, ...a].where((e) => meters(c.pos, e.pos) <= 30000).toList();
    } catch (_) {
      v = [];
    }
    final now = DateTime.now();
    v.sort((a, b) {
      final la = a.liveAt(now) ? 0 : 1, lb = b.liveAt(now) ? 0 : 1;
      if (la != lb) return la - lb;
      if (a.hasPhoto != b.hasPhoto) return a.hasPhoto ? -1 : 1;
      return a.start.compareTo(b.start);
    });
    if (mounted) setState(() => l = v);
  }

  @override
  Widget build(BuildContext context) {
    final v = l;
    final now = DateTime.now();
    final wk = whenRange(EvWhen.weekend, now);
    final live = v?.where((e) => e.liveAt(now)).length ?? 0;
    final weekend = v?.where((e) => e.overlaps(wk.$1, wk.$2)).length ?? 0;
    return Container(
      decoration: cardBox(),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => widget.onOpen(null),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
            child: Row(children: [
              const LineIcon('event', size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const MixTitle('우리 동네', ' 행사·축제', size: 17),
                  const SizedBox(height: 2),
                  Text(
                    v == null
                        ? '불러오는 중…'
                        : v.isEmpty
                            ? '지금 30km 안에 알려진 행사가 없어요'
                            : '30km 안 ${v.length}곳${live > 0 ? ' · 진행 중 $live곳' : ''}${weekend > 0 ? ' · 이번 주말 $weekend곳' : ''}',
                    style: T.tiny,
                  ),
                ]),
              ),
              const Text('전체 보기', style: TextStyle(fontSize: 12, color: kSub, fontWeight: FontWeight.w600)),
              const Icon(Icons.chevron_right_rounded, color: kSub, size: 20),
            ]),
          ),
        ),
        if (v != null && v.isNotEmpty)
          SizedBox(
            height: 150,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              scrollDirection: Axis.horizontal,
              itemCount: v.length.clamp(0, 8),
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _EvTile(e: v[i], c: widget.c, onTap: () => widget.onOpen(v[i])),
            ),
          ),
      ]),
    );
  }
}

class _EvTile extends StatelessWidget {
  final Ev e;
  final Complex c;
  final VoidCallback onTap;
  const _EvTile({required this.e, required this.c, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final live = e.liveAt(DateTime.now());
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 190,
          child: Stack(fit: StackFit.expand, children: [
            evPhoto(e),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x00000000), Color(0xB0000000)], stops: [0, 0.45, 1]),
              ),
            ),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: live ? (kEvColor[e.kind] ?? kBlue) : const Color(0x99000000), borderRadius: BorderRadius.circular(10)),
                child: Text(live ? '진행 중' : e.kind, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 9,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                Text('${e.period} · ${distText(meters(c.pos, e.pos))}', style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 11)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// 칸 준비 화면 — 이 칸에 무엇이 나올지와 붙일 자료 (자료를 붙이면 전문 화면으로 바꿈)
class CultureSoonPage extends StatelessWidget {
  final CultureTile tile;
  final Complex complex;
  const CultureSoonPage({super.key, required this.tile, required this.complex});

  @override
  Widget build(BuildContext context) {
    final t = tile;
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
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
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
        const SizedBox(height: 18),
        Text('자료: ${t.src.join(' · ')}', style: T.tiny),
      ]),
    );
  }
}
