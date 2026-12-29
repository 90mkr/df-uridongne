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
import 'station_info.dart';
import '../../core/remote.dart';
import '../../core/back_nav.dart';
import '../../core/collapse_head.dart';

const _ink = Color(0xFF3F93B8); // 12-14: 지하철 화면 글자 색도 지하철 파랑 쪽으로 (조금 진하게)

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
  String get version => '0.10.1';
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
      // 수도권 실시간 도착은 몇 분 앞만 오므로 1분마다 다시 받음 (12-03)
      if (++n % 60 == 0 && (near ?? const []).any((s) => s.id == 'sw')) _load();
      setState(() {}); // 12-14 대표님: 시간표 기준이라도 1초마다 실시간으로 줄어들게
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
      final key = widget.c.id;
      // 12-14 대표님 「위젯 사라짐」: 한 번 실패한 빈 목록으로 위젯을 숨기지 않음 — 마지막 목록을 쓰며 몇 초 뒤 다시 (data.dart NearKeeper)
      final l = nearKeeper.take(key, await nearStations(widget.c));
      final a = await stationsOf(widget.c.areaId);
      if (!mounted) return;
      if (nearKeeper.retry(key)) Future.delayed(Duration(seconds: 4 * nearKeeper.empties(key)), () => mounted ? _load() : null);
      setState(() {
        near = l;
        all = a;
        at = DateTime.now();
        // 넘겨 보던 역은 새 자료로 바꿔 둠
        final p = pick;
        if (p != null) pick = _find(p.name, p.line);
      });
      // 넘겨 본 옆 역이 실시간 역이면 그 역 도착도 새로 받음 (12-14)
      final q = pick;
      if (q != null && q.id == 'sw' && _extra.containsKey('${q.name}|${q.line}')) {
        final f = await stationNamed(q.name, q.line, q.pos);
        if (f != null && mounted) setState(() => pick = _extra['${q.name}|${q.line}'] = f);
      }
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
    Station? got;
    for (final x in [..._extra.values, ...all, ...(near ?? const <Station>[])]) {
      if (x.name == name && x.line == line && (got == null || (!got.hasTable && x.hasTable))) got = x;
    }
    return got;
  }

  // 옆 역으로 (left: 앞 역 쪽). 동네 자료에 없는 역이면 그대로
  // 12-14: 2km 둘레 목록에 없거나 시간표를 아직 안 채운 옆 역은 그 자리에서 찾아 채움 (서울 등 실시간 역)
  final Map<String, Station> _extra = {};
  Future<void> _go(bool left) async {
    final s = _shown;
    if (s == null) return;
    final name = left ? s.prev : s.next2;
    var t = _find(name, s.line);
    if (t == null || !t.hasTable) {
      final k = '$name|${s.line}';
      t = _extra[k] ?? await stationNamed(name, s.line, s.pos);
      if (t == null || !mounted) return;
      _extra[k] = t;
    }
    final b = _base;
    final to = t;
    setState(() => pick = (b != null && to.name == b.name && to.line == b.line) ? null : to);
  }

  // 바탕화면 위젯 「버스·지하철 도착」에 넘길 오늘 남은 열차 (12-05)
  Future<void> _plan(List<Station> l) async {
    if (l.isEmpty) {
      await setWidgetPlan('sub', null);
      return;
    }
    final s = l.firstWhere((x) => x.hasTable, orElse: () => l.first);
    final now = DateTime.now();
    // 12-16: 새벽 0~3시는 전날 시간표의 연장 (「2401」 열차를 위젯이 알아보게 「0001」로 바꿔 넘김) + 오늘 아침 첫차를 뒤에
    final night = now.hour < 4;
    final day = Station.dayCode(night ? now.subtract(const Duration(hours: 4)) : now);
    final hm = now.hour * 100 + now.minute + (night ? 2400 : 0);
    final live = s.id == 'sw';
    List<List<String>> rows(String ud) => [
          for (final t in s.day(day, ud)) // 12-15: 토요일 표 없는 노선은 휴일 표로 (위젯이 토요일에 비던 것)
            if ((int.tryParse(t.$1.substring(0, 4)) ?? 0) >= hm - 1)
              [night ? ((int.parse(t.$1.substring(0, 4)) - 2400).toString().padLeft(4, '0')) : t.$1.substring(0, 4), t.$2],
          if (night)
            for (final t in s.day(Station.dayCode(now), ud))
              if ((int.tryParse(t.$1.substring(0, 4)) ?? 0) >= hm - 2400 && (int.tryParse(t.$1.substring(0, 4)) ?? 0) < 2400) [t.$1.substring(0, 4), t.$2],
        ];
    await setWidgetPlan('sub', {
      'n': s.name,
      'l': s.line,
      'live': live,
      'sn': live ? await seoulStationName(s.name) : '',
      'skip': live ? swOtherLines(s.line) : const <String>[],
      'day': '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}',
      'tt': {
        for (final ud in ['U', 'D']) ud: rows(ud).take(30).toList(),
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
    if (nearKeeper.hide(widget.c.id, l)) return const SizedBox.shrink(); // 세 번 물어도 2km 안에 역이 없으면 카드 없음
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
                onPrev: s.prev.isEmpty ? null : () => _go(true),
                onNext: s.next2.isEmpty ? null : () => _go(false),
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
      // 12-16 대표님: 머리줄 「시간표」 단추를 「3D로 보기」 바로가기로 (그 역이 골라진 채 열림) — 처음엔 인천1호선만, 같은 날 모든 호선으로
      actionWidget: s != null ? _ThreeDBtn(s: s) : null,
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
                            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: lineColor(s.line), width: 1.4)),
                            child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: lineColor(s.line))),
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
        // 12-11 대표님: 홈 첫 화면에서 바깥 지도 앱으로 날려 보내지 않기 — 실시간 역도 앱 안(전체 시간표·역 자세히)으로
        if (s != null) _NaverLink(s: s, at: s.id == 'sw' ? at : null, busy: busy, onRefresh: s.id == 'sw' ? _load : null, onOpen: () => openFeature(context, widget.f)),
        const SizedBox(height: 2),
      ]),
    );
  }
}

// 호선 색 (네이버 지하철 노선도 색에 맞춤)
Color lineColor(String line) {
  // 12-01 대표님 둘째: 위 머리가 녹색 그림으로 바뀌어 파랑이 따로 놂 → 그림 나무 색에 맞춘 노란 기 도는 연두 (keep-color)
  // 12-14 대표님: 지하철은 버스(초록)와 구분되게 녹색 기가 도는 옅은 파랑으로 통일 (길찾기·노선 화면 모두 같은 색)
  if (line.contains('인천1')) return kSubwayCol; // keep-color
  if (line.contains('인천2')) return const Color(0xFFF5A251);
  if (line.contains('수인') || line.contains('분당')) return const Color(0xFFF5A200);
  return kSubwayCol; // keep-color
}

/// 지하철 기본 색 (12-14) — 길찾기 목록·상세와 같은 값
const kSubwayCol = Color(0xFF64AECF); // keep-color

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
              borderRadius: BorderRadius.horizontal(left: Radius.circular(left ? 15.5 : 0), right: Radius.circular(left ? 0 : 15.5)),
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
                  height: 38, // 누르는 칸은 띠 높이 전체 (12-14 대표님: 땅콩 높이 90%)
                  child: Padding(
                    padding: EdgeInsets.only(left: left ? 6 : 4, right: left ? 4 : 6),
                    child: Row(mainAxisAlignment: left ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
                      if (left) const Icon(Icons.chevron_left_rounded, size: 18, color: Colors.white),
                      // 12-19 수정 지시서 2-1: 「국제…」처럼 역 이름이 잘리지 않게 — 자리가 모자라면 글자를 줄여 다 보이게
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: Text(t, maxLines: 1, style: TextStyle(fontSize: narrow ? 11.5 : 12, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3)))),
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
                    // 12-16 대표님: 막차 무렵엔 열차마다 종점이 다름 → 줄마다 그 열차의 종착역 (중간에 끝나는 열차는 굵게)
                    // 「검단호수공원행」처럼 긴 이름은 자르지 않고 조금 줄여 다 보이게 (12-29)
                    Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(s.destOf(d, ud, now), maxLines: 1, style: TextStyle(fontSize: narrow ? 12 : 13, fontWeight: s.shortEnd(d, ud, now).isEmpty ? FontWeight.w400 : FontWeight.w700, color: s.shortEnd(d, ud, now).isEmpty ? const Color(0xFF3F4756) : kInk)))),
                    const SizedBox(width: 6),
                    SizedBox(width: narrow ? 64 : 72, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(d.mins <= 0 ? '곧 도착' : d.minsText, maxLines: 1, style: TextStyle(fontSize: narrow ? 13 : 14, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()], color: const Color(0xFFE5484D))))), // 12-05 대표님: 도착 시간 같은 폭
                  ]),
                ),
          ]),
        ),
      );
    }

    final col2 = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 38,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(height: 31, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [half(s.prev, true), half(s.next2, false)])),
          Row(children: [
            label(s.prev, true),
          // 가운데 이 역: 흰 알약 + 호선 색 테두리(1px) + 작은 호선 알약 (넘겨 본 역이면 누르면 가까운 역으로)
          GestureDetector(onTap: onCenter, child: Container(
            height: 38,
            padding: const EdgeInsets.fromLTRB(5, 0, 14, 0),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: col), boxShadow: const [BoxShadow(color: Color(0x1A124F2B), blurRadius: 8)]),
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
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64),
          child: Text(s.towards(ud, now), maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk, letterSpacing: -0.3, height: 1.2)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            n.isEmpty ? (s.id == 'sw' ? (now.hour >= 1 && now.hour < 5 ? '오늘 열차가 끝났어요' : '도착 정보를 다시 받고 있어요') : '오늘 열차가 끝났어요') : '${n.first.clock} 출발${s.shortEnd(n.first, ud, now).isEmpty ? '' : ' ${s.shortEnd(n.first, ud, now)}'}${n.length > 1 ? ' · 다음 ${n[1].minsText}' : ' · 막차'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.tiny,
          ),
        ),
        Text(n.isEmpty ? '-' : n.first.minsText, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: Color(0xFFE5332A))),
      ]),
    );
  }
}

class _NaverLink extends StatelessWidget {
  final Station s;
  final DateTime? at; // 실시간이면 받은 시각 (12-06 대표님: 네이버처럼 「오후 6:20 ⟳」)
  final bool busy;
  final VoidCallback? onRefresh;
  final VoidCallback? onOpen; // 홈 카드: 있으면 바깥 지도 앱 대신 앱 안 지하철 화면으로
  const _NaverLink({required this.s, this.at, this.busy = false, this.onRefresh, this.onOpen});
  @override
  Widget build(BuildContext context) {
    final a = at;
    // 12-07 대표님: 시간표 역은 이 줄을 「전체 시간표」로 — 홈에서 바로 막차까지 보게 (실시간 역은 그대로 지도 앱으로)
    final table = s.hasFull; // 하루 시간표가 있는 역 (수도권은 subway_sw.py 자료가 있는 역)
    final inApp = !table && onOpen != null; // 시간표 없는 실시간 역 (홈) → 앱 안 역 화면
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
              onTap: () => table ? openTimetable(context, s) : (inApp ? onOpen!() : openNaverStation(s)),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // 12-01 대표님: 테두리 빼서 카드 바깥 선과 붙어 보이지 않게
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, size: 15, color: kSub),
                  const SizedBox(width: 6),
                  Expanded(child: Text(a != null ? '실시간 · ${hm(a)} 기준' : '시간표 기준이에요. 늦어질 수 있어요.', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny)),
                  Text(table ? '전체 시간표' : (inApp ? '역 자세히 보기' : '지도 앱에서 실시간'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kBlue)),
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
class _Page extends StatefulWidget {
  final Complex c;
  const _Page({required this.c});
  @override
  State<_Page> createState() => _PageState();
}

// 12-11 대표님: 위 그림은 고정하지 않고 스크롤하면 같이 위로 사라짐 (버스 화면과 같은 ArtScrollPage)
class _PageState extends State<_Page> {
  late final Future<List<Station>> _f = nearStations(widget.c, km: 3);
  Complex get c => widget.c;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // 12-14 대표님: 시간표 기준이니 남은 시간이 1초마다 줄어들게
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    Widget mapBtn() => HeadBtn('노선도 보기', icon: Icons.route_rounded, onTap: () => pushNearby(context, 'subway', c, (b) => LinesPage(c: b))); // 12-11 대표님: 머리 단추 통일
    final header =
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
                const PillHead('가까운 역 지하철'),
                // 12-12 대표님 「위 노선 2개 겹침」: 「노선도 보기」는 늘 떠 있는 위 제목 줄(slimBar)에만 둠 — 그림 머리에도 있으면 두 개가 어긋나 겹쳐 보임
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
        );
    return Scaffold(
      backgroundColor: kBg,
      body: FutureBuilder<List<Station>>(
        future: _f,
        builder: (context, snap) {
          final l = (snap.data ?? const <Station>[]).take(5).toList();
          final now = DateTime.now();
          final List<Widget> kids;
          if (snap.connectionState != ConnectionState.done) {
            kids = const [Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator(color: kBlue)))];
          } else if (l.isEmpty) {
            kids = const [Padding(padding: EdgeInsets.only(top: 60), child: Center(child: Text('단지 3km 안에 지하철역이 없어요', style: T.small)))];
          } else {
            kids = [
              // 「어디로 가세요?」 길찾기 — 버스 화면과 같은 칸 (대표님 11-26: 버스에 있으면 지하철에도)
              GoBar(c: c),
              const SizedBox(height: 14),
              // 12-16 대표님: 3D 줄 — 처음엔 인천1호선 근처에서만, 같은 날 「호선 모두 확산」으로 가장 가까운 역의 노선 3D
              _ThreeD(s: l.first),
              const SizedBox(height: 14),
                    for (final (si, s) in l.indexed) ...[
                      if (si > 0) const SectionBand(gap: 14), // 12-14: 역과 역 사이도 다른 화면과 같은 종이 그림자 띠
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          // 12-14 대표님: 역 이름 줄을 누르면 「역 정보」 창 (빠른 하차·갈아타기 칸·화장실·엘리베이터·수유실 등)
                          InkWell(
                           onTap: () => openStationInfo(context, s),
                           child: Container(
                            padding: const EdgeInsets.fromLTRB(2, 2, 4, 10),
                            // 12-01 대표님: 색 띠가 층층이 겹쳐 혼잡 → 역 이름 줄은 흰 바탕 + 아래 옅은 줄 (색은 아래 역 띠에만)
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE8EDEA)))),
                            child: Row(children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                // 12-14: 길찾기 목록과 같은 노선 표시 — 흰 동그라미 + 노선 색 테두리 + 노선 색 번호
                                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: lineColor(s.line), width: 1.4)),
                                child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: lineColor(s.line))),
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
                              const SizedBox(width: 10),
                              const Text('역 정보', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kBlue)),
                              const Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
                            ]),
                          ),
                          ),
                          if (!s.hasTable)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('시간표를 준비하고 있어요', style: T.small)))
                          else if (s.prev.isNotEmpty || s.next2.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            StationPeanut(s: s, now: now),
                            Padding(
                              padding: const EdgeInsets.only(top: 2, bottom: 2),
                              child: Text([for (final ud in s.dirs) '${s.lastDest(ud, now)} 막차 ${s.last(ud, now)}'].join('  ·  '), textAlign: TextAlign.center, style: T.tiny),
                            ),
                          ] else
                            for (final ud in s.dirs)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Row(children: [
                                  Container(
                                    constraints: const BoxConstraints(minWidth: 72),
                                    child: Text(s.towards(ud, now), maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    // 12-11 대표님: 시간 알약 바탕도 빼고 글자만 (첫 열차만 녹색)
                                    child: Wrap(spacing: 14, runSpacing: 4, children: [
                                      for (final (i, d) in s.next(ud, now, n: 3).indexed)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 4),
                                          child: Text('${d.clock} · ${d.minsText}${s.shortEnd(d, ud, now).isEmpty ? '' : ' · ${s.shortEnd(d, ud, now)}'}', style: TextStyle(fontSize: 13, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500, letterSpacing: -0.3, color: i == 0 ? const Color(0xFFE5332A) : kInk)),
                                        ),
                                      if (s.next(ud, now).isEmpty) const Text('오늘 열차 끝', style: T.small),
                                    ]),
                                  ),
                                  Text('막차 ${s.last(ud, now)}', style: T.tiny),
                                ]),
                              ),
                          _NaverLink(s: s),
                        ]),
                      ),
                    ],
            ];
          }
          return ArtScrollPage(
            fullH: top + 136,
            header: header,
            slimBar: SlimBar(title: '가까운 역 지하철', actions: [mapBtn(), const SizedBox(width: kPad - 8)]),
            maxWidth: 720,
            padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 28),
            children: kids,
          );
        },
      ),
    );
  }
}

// 홈 카드 머리줄 「3D로 보기」 단추 — 기본 「시간표」 단추와 같은 모양, 누르면 그 역이 골라진 3D 지도 (12-16)
// 3D 지도 주소 — 노선·역·역 자리(부산 1호선과 수도권 1호선을 가르려고)를 넘김. 화면은 웹이라 앱 업데이트 없이 고칠 수 있음
String threeDUrl(Station s) => 'https://needzkok.com/ic1-3d.html?${Uri(queryParameters: {
      'st': s.name,
      'l': s.line,
      'y': s.pos.latitude.toStringAsFixed(5),
      'x': s.pos.longitude.toStringAsFixed(5),
    }).query}';

class _ThreeDBtn extends StatelessWidget {
  final Station s;
  const _ThreeDBtn({required this.s});
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openUrl(threeDUrl(s), inApp: true),
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 6, 5, 6),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Text('3D로 보기', style: TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w800)),
            Icon(Icons.chevron_right_rounded, color: kBlue, size: 18),
          ]),
        ),
      );
}

// 「○호선 3D」 줄 — 가장 가까운 역의 노선 3D 지도를 앱 안 창으로 (12-16 대표님: 인천1호선 → 모든 호선)
class _ThreeD extends StatelessWidget {
  final Station s;
  const _ThreeD({required this.s});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openUrl(threeDUrl(s), inApp: true),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(color: const Color(0xFF0F1A33), borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Color.lerp(lineColor(s.line), Colors.white, .25)!, width: 1.4)),
              child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color.lerp(lineColor(s.line), Colors.white, .45))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${s.line} 열차 ', style: const TextStyle(fontWeight: FontWeight.w400)),
                  const TextSpan(text: '지금 어디?', style: TextStyle(fontWeight: FontWeight.w800)),
                ]), style: const TextStyle(fontSize: 14, color: Colors.white, letterSpacing: -0.4)),
                const SizedBox(height: 1),
                const Text('우리 동네 3D 지도 위 열차 위치', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Color(0xFF93A3C4))),
              ]),
            ),
            const Text('3D로 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF7FE0AA))),
            const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF7FE0AA)),
          ]),
        ),
      );
}
