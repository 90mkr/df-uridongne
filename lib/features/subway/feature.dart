// 지하철 (지하철 담당: 본부, 대표님 요청 11-24)
// 단지 홈 맨 아래 큰 카드: 가까운 역 · 방향별 다음 열차 (시간표 기준) · 네이버 지도 실시간 바로가기
// 상세 화면: 둘레 역들 · 방향별 다음 열차 3대 · 막차 · 「전체 시간표」 창(12-07)
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/here.dart';
import '../../core/home_widget.dart';
import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../bus/go_page.dart' show GoBar; // 길찾기 칸은 버스 방 것을 같이 씀
import 'data.dart';
import 'lines_page.dart';
import 'timetable_sheet.dart';
import '../../core/remote.dart';

const _ink = Color(0xFF32AB64);

class SubwayFeature extends Feature {
  @override
  String get id => 'subway';
  @override
  String get name => '지하철';
  @override
  String get icon => 'subway';
  @override
  Slot get slot => Slot.tail;
  @override
  int get order => 20;
  @override
  String get version => '0.7.6';
  @override
  bool get ready => true;

  @override
  Widget? homeCard(BuildContext context, Complex c) => _HomeCard(f: this, c: c);

  // 홈 위젯 「우리 역 노선도」 (대표님 11-26) — 홈 편집에서 빼고 넣기
  @override
  Widget? mainCard(BuildContext context, Complex c) => LineHomeWidget(c: c);

  @override
  Widget page(BuildContext context, Complex c) => _Page(c: c);
}

class _HomeCard extends StatefulWidget {
  final Feature f;
  final Complex c;
  const _HomeCard({required this.f, required this.c});
  @override
  State<_HomeCard> createState() => _HomeCardState();
}

class _HomeCardState extends State<_HomeCard> {
  List<Station>? near;
  List<Station> all = const []; // 동네 역 전부 — 옆 역 넘겨 보기용 (12-06)
  Station? pick; // 「‹ 앞 역」「뒤 역 ›」으로 넘겨 본 역 (없으면 가장 가까운 역)
  DateTime? at; // 실시간 도착을 받은 시각
  bool busy = false;
  Timer? tick;
  int n = 0;

  @override
  void initState() {
    super.initState();
    _load();
    // 12-06 대표님: 남은 시간이 1초 단위로 맞게 — 화면은 1초마다 다시 셈 (시간표는 매 분 0초에, 실시간은 초까지 따져 바뀜)
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final live = _shown?.id == 'sw';
      // 수도권 실시간 도착은 몇 분 앞만 오므로 1분마다 다시 받음 (12-03)
      if (++n % 60 == 0 && (near ?? const []).any((s) => s.id == 'sw')) _load();
      if (live || DateTime.now().second == 0) setState(() {});
    });
  }

  Station? get _base {
    final l = near;
    if (l == null || l.isEmpty) return null;
    return l.firstWhere((x) => x.hasTable, orElse: () => l.first);
  }

  Station? get _shown => pick ?? _base;

  Future<void> _load() async {
    if (busy) return;
    if (mounted) setState(() => busy = true);
    try {
      final l = await nearStations(widget.c);
      final a = await stationsOf(widget.c.areaId);
      if (!mounted) return;
      setState(() {
        near = l;
        all = a;
        at = DateTime.now();
        // 넘겨 보던 역은 새 자료로 바꿔 둠
        final p = pick;
        if (p != null) pick = _find(p.name, p.line);
      });
      _plan(l);
    } finally {
      if (mounted) {
        setState(() => busy = false);
      } else {
        busy = false;
      }
    }
  }

  Station? _find(String name, String line) {
    if (name.isEmpty) return null;
    for (final x in [...all, ...(near ?? const <Station>[])]) {
      if (x.name == name && x.line == line) return x;
    }
    return null;
  }

  // 옆 역으로 (left: 앞 역 쪽). 동네 자료에 없는 역이면 그대로
  void _go(bool left) {
    final s = _shown;
    if (s == null) return;
    final t = _find(left ? s.prev : s.next2, s.line);
    if (t == null) return;
    final b = _base;
    setState(() => pick = (b != null && t.name == b.name && t.line == b.line) ? null : t);
  }

  // 바탕화면 위젯 「버스·지하철 도착」에 넘길 오늘 남은 열차 (12-05)
  Future<void> _plan(List<Station> l) async {
    if (l.isEmpty) {
      await setWidgetPlan('sub', null);
      return;
    }
    final s = l.firstWhere((x) => x.hasTable, orElse: () => l.first);
    final now = DateTime.now();
    final day = Station.dayCode(now);
    final hm = now.hour * 100 + now.minute;
    final live = s.id == 'sw';
    await setWidgetPlan('sub', {
      'n': s.name,
      'l': s.line,
      'live': live,
      'sn': live ? await seoulStationName(s.name) : '',
      'skip': live ? swOtherLines(s.line) : const <String>[],
      'day': '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}',
      'tt': {
        for (final ud in ['U', 'D'])
          ud: [
            for (final t in s.tt['$day$ud'] ?? const <(String, String)>[])
              if ((int.tryParse(t.$1.substring(0, 4)) ?? 0) >= hm - 1) [t.$1.substring(0, 4), t.$2],
          ].take(30).toList(),
      },
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = near;
    if (l != null && l.isEmpty) return const SizedBox.shrink(); // 2km 안에 역이 없으면 카드 없음
    final s = _shown;
    final base = _base;
    final moved = pick != null;
    final now = DateTime.now();
    Widget body;
    if (s == null) {
      body = const SizedBox(height: 96);
    } else if (!s.hasTable) {
      body = const SizedBox(height: 70, child: Center(child: Text('시간표를 준비하고 있어요', style: T.small)));
    } else {
      body = s.prev.isNotEmpty || s.next2.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 10),
              child: StationPeanut(
                s: s,
                now: now,
                onPrev: _find(s.prev, s.line) == null ? null : () => _go(true),
                onNext: _find(s.next2, s.line) == null ? null : () => _go(false),
                onCenter: moved ? () => setState(() => pick = null) : null,
              ),
            )
          : Column(children: [
              for (var i = 0; i < s.dirs.length; i++) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: kLine),
                _Dir(s: s, ud: s.dirs[i], now: now),
              ],
            ]);
    }
    // 12-01 대표님 1안: 버스와 같은 틀 — 연한 머리 + 입체 전철이 카드 위로 톡, 진한 머리띠 걷음
    return TransitCard(
      icon: 'subway',
      tint: const Color(0xFFF3F7F9),
      bold: '가까운 역',
      thin: '지하철',
      sub: s == null ? '역을 찾고 있어요' : '${s.name}역 · ${s.line} · ${distText(meters(widget.c.pos, s.pos))}',
      action: '시간표',
      onTap: () => openFeature(context, widget.f),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 6),
                    if (s != null)
                      // 노선 띠: 동그라미 번호 + 노선 이름
                      Container(
                        padding: const EdgeInsets.fromLTRB(2, 4, 2, 9),
                        // 12-01 대표님: 머리·노선 띠·역 띠가 색으로 층층이 겹쳐 혼잡 → 노선 띠는 바탕 없이 흰색 + 아래 옅은 줄만
                        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE8EDEA)))),
                        child: Row(children: [
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: lineColor(s.line), shape: BoxShape.circle),
                            child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                          const SizedBox(width: 8),
                          Text(s.line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                          const Spacer(),
                          // 옆 역을 보고 있으면 「가까운 역으로」 돌아가기 (12-06)
                          if (moved && base != null)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => pick = null),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.undo_rounded, size: 14, color: _ink),
                                const SizedBox(width: 3),
                                Text('${base.name}역으로', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _ink)),
                              ]),
                            )
                          else
                            Text('${s.name}역', style: const TextStyle(fontSize: 12, color: kSub)),
                        ]),
                      ),
                    body,
        if (s != null) _NaverLink(s: s, at: s.id == 'sw' ? at : null, busy: busy, onRefresh: s.id == 'sw' ? _load : null),
        const SizedBox(height: 2),
      ]),
    );
  }
}

// 호선 색 (네이버 지하철 노선도 색에 맞춤)
Color lineColor(String line) {
  // 12-01 대표님 둘째: 위 머리가 녹색 그림으로 바뀌어 파랑이 따로 놂 → 그림 나무 색에 맞춘 노란 기 도는 연두 (keep-color)
  if (line.contains('인천1')) return const Color(0xFF84B848); // keep-color
  if (line.contains('인천2')) return const Color(0xFFF5A251);
  if (line.contains('수인') || line.contains('분당')) return const Color(0xFFF5A200);
  return const Color(0xFF84B848); // keep-color
}

String lineShort(String line) => line.replaceAll('호선', '').replaceAll('수인분당선', '수인분당').replaceAll('선', '');

// 「‹ 앞 역 · [호선] 이 역 · 뒤 역 ›」 땅콩 띠 + 그 아래 양쪽 방향 다음 열차 (대표님 11-25, 네이버 지하철 참고)
// 왼쪽 = 앞 역 쪽으로 가는 열차(U), 오른쪽 = 뒤 역 쪽(D). 끝역은 한쪽만
class StationPeanut extends StatelessWidget {
  final Station s;
  final DateTime now;
  // 12-06 대표님: 녹색 「‹ 앞 역」「뒤 역 ›」을 누르면(또는 옆으로 밀면) 그 역 도착 정보로 바로 넘겨 봄
  final VoidCallback? onPrev, onNext, onCenter;
  const StationPeanut({super.key, required this.s, required this.now, this.onPrev, this.onNext, this.onCenter});
  @override
  Widget build(BuildContext context) {
    final col = lineColor(s.line);
    final hasU = s.dirs.contains('U'), hasD = s.dirs.contains('D');
    final narrow = MediaQuery.of(context).size.width < 380;
    // 바탕 띠(양쪽 반쪽 색) 위에 글자 줄: 「앞 역 글자 | 가운데 알약 | 뒤 역 글자」 — 글자가 알약 밑으로 숨지 않게
    Widget half(String t, bool left) => Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: t.isEmpty ? const Color(0xFFF1F4EF) : col.withValues(alpha: 0.85),
              borderRadius: BorderRadius.horizontal(left: Radius.circular(left ? 17 : 0), right: Radius.circular(left ? 0 : 17)),
            ),
          ),
        );
    Widget label(String t, bool left) {
      final tap = left ? onPrev : onNext;
      return Expanded(
        child: t.isEmpty
            ? const SizedBox.shrink()
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: tap,
                child: SizedBox(
                  height: 42, // 누르는 칸은 띠 높이 전체
                  child: Padding(
                    padding: EdgeInsets.only(left: left ? 6 : 4, right: left ? 4 : 6),
                    child: Row(mainAxisAlignment: left ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
                      if (left) const Icon(Icons.chevron_left_rounded, size: 18, color: Colors.white),
                      Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: narrow ? 11.5 : 12, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3))),
                      if (!left) const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white),
                    ]),
                  ),
                ),
              ),
      );
    }

    Widget times(String ud, bool left) {
      final n = s.next(ud, now, n: 2);
      final dest = s.dest(ud, now);
      return Expanded(
        child: Padding(
          padding: EdgeInsets.fromLTRB(left ? 4 : 14, 10, left ? 14 : 4, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (n.isEmpty)
              Text('$dest · 오늘 열차 끝', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny)
            else
              for (final d in n)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(dest, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: narrow ? 12 : 13, color: const Color(0xFF3F4756)))),
                    const SizedBox(width: 6),
                    SizedBox(width: narrow ? 48 : 54, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(d.mins <= 0 ? '곧 도착' : d.minsText, maxLines: 1, style: TextStyle(fontSize: narrow ? 13 : 14, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()], color: const Color(0xFFE5484D))))), // 12-05 대표님: 도착 시간 같은 폭
                  ]),
                ),
          ]),
        ),
      );
    }

    final col2 = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 42,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(height: 34, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [half(s.prev, true), half(s.next2, false)])),
          Row(children: [
            label(s.prev, true),
          // 가운데 이 역: 흰 알약 + 호선 색 테두리(1px) + 작은 호선 알약 (넘겨 본 역이면 누르면 가까운 역으로)
          GestureDetector(onTap: onCenter, child: Container(
            height: 42,
            padding: const EdgeInsets.fromLTRB(5, 0, 14, 0),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(21), border: Border.all(color: col), boxShadow: const [BoxShadow(color: Color(0x1A124F2B), blurRadius: 8)]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.fromLTRB(9, 3, 9, 3),
                decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(20)), // 12-01: 바깥 땅콩과 같이 완전히 둥글게
                child: Text(lineShort(s.line), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(width: 7),
              Text(s.name, style: TextStyle(fontSize: s.name.length > 6 ? (narrow ? 13.5 : 14.5) : (narrow ? 14.5 : 16), fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5)),
            ]),
          )),
            label(s.next2, false),
          ]),
        ]),
      ),
      if (s.hasTable)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (hasU) times('U', true) else const Spacer(),
            Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 10), color: kLine),
            if (hasD) times('D', false) else const Spacer(),
          ]),
        ),
    ]);
    if (onPrev == null && onNext == null && onCenter == null) return col2;
    // 옆으로 밀어도 넘어감 + 바뀔 때 살짝 스르륵
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v > 250) onPrev?.call();
        if (v < -250) onNext?.call();
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: KeyedSubtree(key: ValueKey('${s.name}|${s.line}'), child: col2),
      ),
    );
  }
}

// 방향 한 줄: 「계양 방면」 · 다음 열차 · 그다음
class _Dir extends StatelessWidget {
  final Station s;
  final String ud;
  final DateTime now;
  const _Dir({required this.s, required this.ud, required this.now});
  @override
  Widget build(BuildContext context) {
    final n = s.next(ud, now, n: 2);
    return SizedBox(
      height: 48,
      child: Row(children: [
        Container(
          constraints: const BoxConstraints(minWidth: 74),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: const Color(0x1432C670), borderRadius: BorderRadius.circular(4)),
          child: Text(s.towards(ud, now), maxLines: 1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _ink, letterSpacing: -0.3, height: 1.2)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            n.isEmpty ? (s.id == 'sw' ? (now.hour >= 1 && now.hour < 5 ? '오늘 열차가 끝났어요' : '도착 정보를 다시 받고 있어요') : '오늘 열차가 끝났어요') : (n.length > 1 ? '${n.first.clock} 출발 · 다음 ${n[1].minsText}' : '${n.first.clock} 출발 · 막차'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.tiny,
          ),
        ),
        Text(n.isEmpty ? '-' : n.first.minsText, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: kInk)),
      ]),
    );
  }
}

class _TableLink extends StatelessWidget {
  final Station s;
  const _TableLink({required this.s});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: const Color(0xFFF5F9F7),
          borderRadius: BorderRadius.circular(5),
          child: InkWell(
            borderRadius: BorderRadius.circular(5),
            onTap: () => openTimetable(context, s),
            child: const SizedBox(
              height: 38,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.schedule_rounded, size: 15, color: kBlue),
                SizedBox(width: 6),
                Text('전체 시간표', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kInk)),
                Text('  첫차부터 막차까지', style: TextStyle(fontSize: 12, color: kSub)),
                Icon(Icons.chevron_right_rounded, size: 16, color: kSub),
              ]),
            ),
          ),
        ),
      );
}

class _NaverLink extends StatelessWidget {
  final Station s;
  final DateTime? at; // 실시간이면 받은 시각 (12-06 대표님: 네이버처럼 「오후 6:20 ⟳」)
  final bool busy;
  final VoidCallback? onRefresh;
  const _NaverLink({required this.s, this.at, this.busy = false, this.onRefresh});
  @override
  Widget build(BuildContext context) {
    final a = at;
    String hm(DateTime t) => '${t.hour < 12 ? '오전' : '오후'} ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Expanded(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => openNaverStation(s),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // 12-01 대표님: 테두리 빼서 카드 바깥 선과 붙어 보이지 않게
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, size: 15, color: kSub),
                  const SizedBox(width: 6),
                  Expanded(child: Text(a != null ? '실시간 · ${hm(a)} 기준' : '시간표 기준이에요. 늦어질 수 있어요.', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny)),
                  const Text('지도 앱에서 실시간', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kBlue)),
                  const Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
                ]),
              ),
            ),
          ),
        ),
        if (onRefresh != null)
          // 실시간 역만 새로고침 단추 (시간표 역은 앱이 시계로 바로 계산하니 필요 없음)
          InkWell(
            customBorder: const CircleBorder(),
            onTap: busy ? null : onRefresh,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kCardLine)),
              child: busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6, color: kSub))
                  : const Icon(Icons.refresh_rounded, size: 18, color: kSub),
            ),
          ),
      ]),
    );
  }
}

// 상세: 둘레 역들 — 홈 카드와 같은 사진 머리띠 · 노선 띠 · 시간 알약 (대표님 11-24)
class _Page extends StatelessWidget {
  final Complex c;
  const _Page({required this.c});
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        SizedBox(
          height: top + 136,
          child: Stack(children: [
            // 홈 카드와 같은 그림을 아주 옅게 (대표님 12-01)
            const Positioned.fill(child: ColoredBox(color: Colors.white)),
            Positioned.fill(child: Opacity(opacity: 0.78, child: artImage('assets/art/subway_bg.jpg', fit: BoxFit.cover, alignment: Alignment.bottomRight))), // 12-01: 입체 애니메이션풍 역 그림 (배경이라 살짝 옅게)
            const Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xF2FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)], stops: [0, 0.32, 0.55]))),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: top + 6,
              child: Row(children: [
                IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, size: 24, color: kInk)),
                const LineIcon('subway', size: 30),
                const SizedBox(width: 8),
                const Text('가까운 역 지하철', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: kInk)),
                const Spacer(),
                // 12-01 대표님: 「노선도 보기」는 제목 줄 오른쪽 위로 (「길찾기」 단추와 같은 모양)
                Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: const BorderSide(color: kCardLine)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => pushNearby(context, 'subway', c, (b) => LinesPage(c: b)),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(10, 8, 12, 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.route_rounded, size: 16, color: kBlue),
                        SizedBox(width: 4),
                        Text('노선도 보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: kBlue)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: kPad),
              ]),
            ),
            // 아래 줄: 안내 글 + 「노선도」 단추 (대표님 11-28: 위 오른쪽은 그림과 겹쳐 안 보임 → 그림 아래쪽, 살짝 색 넣어 또렷하게)
            Positioned(
              left: kPad,
              right: kPad,
              bottom: 12,
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const Expanded(
                  child: Text('시간표 기준이에요.\n실제 열차는 몇 분 늦어질 수 있어요.', maxLines: 2, style: TextStyle(fontSize: 12, height: 1.35, color: kSub)),
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: FutureBuilder<List<Station>>(
            future: nearStations(c, km: 3),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(color: kBlue));
              final l = (snap.data ?? const <Station>[]).take(5).toList();
              if (l.isEmpty) return const Center(child: Text('단지 3km 안에 지하철역이 없어요', style: T.small));
              final now = DateTime.now();
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 28), children: [
                    // 「어디로 가세요?」 길찾기 — 버스 화면과 같은 칸 (대표님 11-26: 버스에 있으면 지하철에도)
                    GoBar(c: c),
                    const SizedBox(height: 14),
                    for (final s in l) ...[
                      Container(
                        decoration: cardBox(),
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(2, 2, 4, 10),
                            // 12-01 대표님: 색 띠가 층층이 겹쳐 혼잡 → 역 이름 줄은 흰 바탕 + 아래 옅은 줄 (색은 아래 역 띠에만)
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE8EDEA)))),
                            child: Row(children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: lineColor(s.line), shape: BoxShape.circle), // 12-01 대표님: 형광 녹색이 튐 → 노선 색(인천1 하늘색)
                                child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: '${s.name}역 ', style: const TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                                    TextSpan(text: s.line, style: const TextStyle(fontWeight: FontWeight.w600, color: kSub, fontSize: 12.5)),
                                  ]),
                                  style: const TextStyle(fontSize: 15, letterSpacing: -0.4),
                                ),
                              ),
                              Text(distText(meters(c.pos, s.pos)), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kSub)),
                            ]),
                          ),
                          if (!s.hasTable)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('시간표를 준비하고 있어요', style: T.small)))
                          else if (s.prev.isNotEmpty || s.next2.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            StationPeanut(s: s, now: now),
                            Padding(
                              padding: const EdgeInsets.only(top: 2, bottom: 2),
                              child: Text([for (final ud in s.dirs) '${s.dest(ud, now)} 막차 ${s.last(ud, now)}'].join('  ·  '), textAlign: TextAlign.center, style: T.tiny),
                            ),
                          ] else
                            for (final ud in s.dirs)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Row(children: [
                                  Container(
                                    constraints: const BoxConstraints(minWidth: 84),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(color: const Color(0x1432C670), borderRadius: BorderRadius.circular(6)),
                                    child: Text(s.towards(ud, now), maxLines: 1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _ink)),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                                      for (final (i, d) in s.next(ud, now, n: 3).indexed)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(color: i == 0 ? const Color(0xFFF1FCF6) : const Color(0xFFF5F9F7), borderRadius: BorderRadius.circular(6)),
                                          child: Text('${d.clock} · ${d.minsText}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: i == 0 ? kBlue : kInk)),
                                        ),
                                      if (s.next(ud, now).isEmpty) const Text('오늘 열차 끝', style: T.small),
                                    ]),
                                  ),
                                  Text('막차 ${s.last(ud, now)}', style: T.tiny),
                                ]),
                              ),
                          // 12-07 대표님: 다음 열차 몇 대만 나와 막차까지 보고 싶음 → 「전체 시간표」 창
                          if (s.hasTable && s.id != 'sw') _TableLink(s: s),
                          _NaverLink(s: s),
                        ]),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
