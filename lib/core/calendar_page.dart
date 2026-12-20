// 달력 (본부, 대표님 12-03 · 12-04 수정): 홈 머리의 작은 파란 달력 단추 → 한 달 달력에
// 「내 기념일」(금색 점)과 「일정 관리」에서 등록한 일정(파란 점)을 보여 줌. 행사는 달력에 넣지 않음.
// 날을 누르면 그날 목록이 아래에.
import 'package:flutter/material.dart';

import '../features/anniv/data.dart';
import '../features/schedule/data.dart';
import '../features/schedule/feature.dart' show editSched;
import 'data.dart';
import 'kdays.dart';
import 'theme.dart';
import 'ui.dart';

const _annivColor = Color(0xFFE0A21A); // 기념일 점 (금색)
const _sunColor = Color(0xFFE5484D);
const _satColor = Color(0xFF3F7BD9);
const _annivSoft = Color(0xFFFFF1D2);
// 12-20 대표님: 명절·공휴일(빨강) · 주요 이벤트 날(회색) 이름표
const _redSoft = Color(0xFFFDECEC);
const _evSoft = Color(0xFFF1F3F5);

/// 홈 머리에 두는 작은 녹색 달력 단추
class CalBtn extends StatelessWidget {
  final Complex c;
  final bool plain; // 12-12 대표님: 테두리·바탕 없이 달력 아이콘만 (깔끔하게)
  final bool dark; // 밤하늘 위 → 흰 아이콘
  const CalBtn({super.key, required this.c, this.plain = false, this.dark = false});

  @override
  Widget build(BuildContext context) => plain
      ? Tooltip(
          message: '달력',
          child: InkResponse(
            radius: 22,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(c: c))),
            child: Padding(padding: const EdgeInsets.all(7), child: Icon(Icons.calendar_month_rounded, size: 25, color: dark ? Colors.white : kBlue)),
          ),
        )
      : Tooltip(
        message: '달력',
        child: InkResponse(
          radius: 24,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(c: c))),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(kBlue, Colors.white, 0.25)!, kBlue]),
                boxShadow: [BoxShadow(color: kBlue.withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 3))],
              ),
              child: const Icon(Icons.calendar_month_rounded, size: 18, color: Colors.white),
            ),
          ),
        ),
      );
}

class CalendarPage extends StatefulWidget {
  final Complex c;
  const CalendarPage({super.key, required this.c});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime sel = _today();
  bool lunar = false; // 12-20 대표님: 음력도 표시 (켜 두면 이 휴대폰에 기억)

  void _refresh() {
    if (mounted) setState(() {});
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    annivs.addListener(_refresh);
    schedules.addListener(_refresh);
    loadAnnivs().whenComplete(_refresh);
    loadScheds().whenComplete(_refresh);
    prefGet('cal.lunar').then((v) {
      if (mounted && v == '1') setState(() => lunar = true);
    });
  }

  @override
  void dispose() {
    annivs.removeListener(_refresh);
    schedules.removeListener(_refresh);
    super.dispose();
  }

  void _move(int delta) => setState(() {
        month = DateTime(month.year, month.month + delta);
        final t = _today();
        sel = (t.year == month.year && t.month == month.month) ? t : DateTime(month.year, month.month, 1);
      });

  List<Anniv> _annivOn(DateTime d) => [
        for (final a in annivs.value)
          if (_same(a.solarOf(d.year), d)) a,
      ];

  static bool _same(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  static const _wk = ['일', '월', '화', '수', '목', '금', '토'];

  // 다가오는 것 (30일 안): 일정 + 기념일을 날짜순으로
  List<(DateTime, String, bool, String)> _upcoming() {
    final t = _today();
    final out = <(DateTime, String, bool, String)>[];
    for (final e in upcomingScheds(t)) {
      if (e.date.difference(t).inDays > 30) break;
      out.add((e.date, e.title, false, e.time));
    }
    for (final a in annivs.value) {
      for (final y in [t.year, t.year + 1]) {
        final d = a.solarOf(y);
        if (d != null && !d.isBefore(t) && d.difference(t).inDays <= 30) out.add((DateTime(d.year, d.month, d.day), a.title, true, a.kind));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final lead = first.weekday % 7; // 일요일 = 0
    final days = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((lead + days) / 7).ceil();
    final today = _today();
    final dayAnn = _annivOn(sel);
    final daySched = schedOn(sel);
    var nSched = 0, nAnn = 0;
    for (var d = 1; d <= days; d++) {
      final dt = DateTime(month.year, month.month, d);
      nSched += schedOn(dt).length;
      nAnn += _annivOn(dt).length;
    }
    final isThisMonth = today.year == month.year && today.month == month.month;
    final up = _upcoming();
    return DetailPage(
      title: '달력',
      icon: null,
      // 12-12 대표님: 달력 = 일정 관리 하나로 — 아래 등록 단추
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 40), children: [
        // ── 머리 (12-04 대표님: 오른쪽이 비어 보임 → 입체 그림 묶음, 넘김 단추는 달 옆으로)
        SizedBox(
          height: 118,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(right: -6, top: -10, child: _HeadArt(month.month)),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
              Text('${month.year}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kMute, letterSpacing: 0.4)),
              Row(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${month.month}', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -1.6, height: 1.05)),
                  const TextSpan(text: '월', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, color: kInk)),
                ])),
                const SizedBox(width: 10),
                _arrow(Icons.chevron_left_rounded, () => _move(-1)),
                const SizedBox(width: 4),
                _arrow(Icons.chevron_right_rounded, () => _move(1)),
                if (!isThisMonth) ...[
                  const SizedBox(width: 6),
                  _pill('오늘', () => setState(() {
                        month = DateTime(today.year, today.month);
                        sel = today;
                      })),
                ],
              ]),
              const SizedBox(height: 4),
              Text.rich(
                nSched + nAnn == 0
                    ? const TextSpan(text: '이번 달은 등록한 날이 없어요')
                    : TextSpan(children: [
                        const TextSpan(text: '일정 '),
                        TextSpan(text: '$nSched', style: const TextStyle(fontWeight: FontWeight.w800, color: kBlue)),
                        const TextSpan(text: '  ·  기념일 '),
                        TextSpan(text: '$nAnn', style: const TextStyle(fontWeight: FontWeight.w800, color: _annivColor)),
                      ]),
                style: const TextStyle(fontSize: 12.5, color: kSub, letterSpacing: -0.2),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        // 12-20 대표님: 음력 표시 켜고 끄기 (명절·공휴일·이벤트 날은 늘 표시)
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              setState(() => lunar = !lunar);
              prefSet('cal.lunar', lunar ? '1' : '0');
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(lunar ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 18, color: lunar ? kBlue : kMute),
                const SizedBox(width: 4),
                Text('음력 함께 보기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: lunar ? kBlue : kSub, letterSpacing: -0.3)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        // ── 달력 판
        Container(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: kCardLine, width: 1),
            boxShadow: kShadow,
          ),
          child: Column(children: [
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(_wk[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: i == 0 ? _sunColor : (i == 6 ? _satColor : kSub))),
                ),
            ]),
            const SizedBox(height: 8),
            Container(height: 1, color: kLine),
            const SizedBox(height: 4),
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 4), color: const Color(0xFFF1F3F2)),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var c = 0; c < 7; c++) Expanded(child: _cell(first.add(Duration(days: r * 7 + c - lead)), today)),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 22),
        // ── 고른 날: 왼쪽 큰 날짜, 오른쪽 목록
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 62,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${sel.day}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -1.2, height: 1)),
              const SizedBox(height: 4),
              Text(
                _same(today, sel) ? '오늘 · ${_wk[sel.weekday % 7]}' : '${sel.month}월 ${_wk[sel.weekday % 7]}요일',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _same(today, sel) ? kBlue : kSub),
              ),
              // 12-20 대표님: 고른 날의 음력은 늘 보여 줌
              if (lunarText(sel).isNotEmpty)
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('음력 ${lunarText(sel).replaceFirst('.', '월 ')}일', maxLines: 1, style: const TextStyle(fontSize: 10.5, color: kMute))),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // 12-20 대표님: 명절·공휴일·이벤트 날 이름
              if (kdayOf(sel) case final k?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, left: 2),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: k.holiday ? _redSoft : _evSoft, borderRadius: BorderRadius.circular(4)),
                      child: Text(k.name, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: k.holiday ? _sunColor : kSub, letterSpacing: -0.3)),
                    ),
                    if (k.holiday) ...[const SizedBox(width: 6), const Text('쉬는 날', style: TextStyle(fontSize: 11.5, color: kSub))],
                  ]),
                ),
              if (dayAnn.isEmpty && daySched.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
                  child: Row(children: [
                    Opacity(opacity: 0.55, child: Image.asset('assets/icons/schedule.png', width: 28, height: 28)),
                    const SizedBox(width: 10),
                    const Text('비어 있는 날이에요', style: TextStyle(fontSize: 13, color: kMute)),
                  ]),
                )
              else ...[
                for (final a in dayAnn) _item('anniv', a.title, '${a.kind} · ${a.dateText}', null),
                for (final e in daySched) _item('schedule', e.title, '일정', e.time.isEmpty ? null : e.time, onTap: () => editSched(context, s: e)),
              ],
              const SizedBox(height: 10),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => editSched(context, date: sel),
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: kBlue)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_rounded, size: 18, color: kBlue),
                      SizedBox(width: 4),
                      Text('이 날 일정 등록', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kBlue)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]),
        if (up.isNotEmpty) ...[
          const SizedBox(height: 30),
          const MixTitle('다가오는', '30일', size: 15),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
            child: Column(children: [for (var i = 0; i < up.length; i++) _upRow(up[i], today, last: i == up.length - 1)]),
          ),
        ],
      ]),
    );
  }

  Widget _arrow(IconData i, VoidCallback onTap) => Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: kCardLine)),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 36, height: 36, child: Icon(i, size: 22, color: kInk))),
      );

  Widget _pill(String t, VoidCallback onTap) => Material(
        color: kSoftGreen,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue))),
        ),
      );

  static Color _labelBg(int k) => switch (k) { 1 => _annivSoft, 2 => _redSoft, 3 => _evSoft, _ => kSoftGreen };
  static Color _labelInk(int k) => switch (k) { 1 => const Color(0xFFA9740A), 2 => _sunColor, 3 => kSub, _ => kBlue };

  // 칸: 숫자 + 그날 이름표(일정 초록·기념일 금색, 한 개 + 「+n」) — 점만 찍던 것 대신 달력답게
  Widget _cell(DateTime d, DateTime today) {
    final inMonth = d.month == month.month;
    final isToday = _same(today, d);
    final isSel = _same(sel, d);
    final ann = inMonth ? _annivOn(d) : const <Anniv>[];
    final ev = inMonth ? schedOn(d) : const [];
    // 12-20 대표님: 명절·공휴일·이벤트 날 기본 표시 — 이름표 종류 0 일정 · 1 기념일 · 2 공휴일 · 3 이벤트
    final kd = inMonth ? kdayOf(d) : null;
    final labels = <(String, int)>[
      if (kd != null && kd.holiday) (kd.short, 2),
      for (final a in ann) (a.title, 1),
      for (final e in ev) (e.title, 0),
      if (kd != null && !kd.holiday) (kd.short, 3),
    ];
    final wd = d.weekday % 7;
    final red = isRedDay(d);
    final numColor = isSel
        ? Colors.white
        : !inMonth
            ? const Color(0xFFD5DAD7)
            : isToday
                ? kBlue
                : (wd == 0 || red ? _sunColor : (wd == 6 ? _satColor : kInk));
    final lt = lunar ? lunarText(d) : '';
    final lunarFirst = lunar && (lunarOf(d)?.$2 == 1);
    return GestureDetector(
      // 12-12 대표님: 고른 날을 한 번 더 누르면 바로 그 날 일정 등록
      onTap: () {
        if (_same(sel, d)) {
          editSched(context, date: d);
          return;
        }
        setState(() {
          if (!inMonth) month = DateTime(d.year, d.month);
          sel = d;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: lunar ? 74 : 62,
        child: Column(children: [
          const SizedBox(height: 5),
          // 12-07 대표님: 기념일은 날짜 뒤에 그림(케이크·반지 등)을 크게 — 달력 보는 재미
          SizedBox(
            width: 40,
            height: 30,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              if (ann.isNotEmpty && !isSel)
                Positioned(left: -2, right: -2, top: -7, bottom: -7, child: Image.asset(annivArt(ann.first.kind), fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSel ? kBlue : (isToday && ann.isEmpty ? kSoftGreen : null),
                  boxShadow: isSel ? [BoxShadow(color: kBlue.withValues(alpha: 0.28), blurRadius: 8)] : null,
                ),
                child: Text('${d.day}',
                    style: TextStyle(
                      fontSize: ann.isNotEmpty && !isSel ? 15 : 14,
                      fontWeight: isSel || isToday || ann.isNotEmpty ? FontWeight.w800 : FontWeight.w500,
                      color: numColor,
                      letterSpacing: -0.3,
                      // 그림 위에서도 숫자가 읽히게 흰 테두리
                      shadows: ann.isNotEmpty && !isSel ? const [Shadow(color: Colors.white, blurRadius: 3), Shadow(color: Colors.white, blurRadius: 6)] : null,
                    )),
              ),
              // 고른 날이면 그림을 오른쪽 위 작은 표시로
              if (ann.isNotEmpty && isSel) Positioned(right: -4, top: -6, child: Image.asset(annivArt(ann.first.kind), width: 18, height: 18)),
            ]),
          ),
          // 12-20 대표님: 음력 (초하루는 「11.1」처럼 진하게 — 달이 바뀌는 날이 보이게)
          if (lunar)
            Text(lt,
                maxLines: 1,
                style: TextStyle(fontSize: 9, height: 1.25, letterSpacing: -0.3, fontWeight: lunarFirst ? FontWeight.w700 : FontWeight.w400, color: inMonth ? (lunarFirst ? kSub : kMute) : const Color(0xFFE0E4E2))),
          const SizedBox(height: 3),
          if (labels.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
              decoration: BoxDecoration(color: _labelBg(labels.first.$2), borderRadius: BorderRadius.circular(3)),
              child: Text(
                labels.length > 1 ? '${labels.first.$1} +${labels.length - 1}' : labels.first.$1,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: TextStyle(fontSize: 9.5, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: _labelInk(labels.first.$2)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _item(String icon, String title, String sub, String? time, {VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadius),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
              // 12-04: 바탕색을 안 넣어 그림자가 비쳐 「때 탄 듯」 보였음 → 흰 바탕 + 왼쪽 색 띠
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(kRadius),
                border: Border(
                  left: BorderSide(color: icon == 'anniv' ? _annivColor : kBlue, width: 3),
                  top: const BorderSide(color: kCardLine),
                  right: const BorderSide(color: kCardLine),
                  bottom: const BorderSide(color: kCardLine),
                ),
                boxShadow: kShadow,
              ),
              child: Row(children: [
                Image.asset('assets/icons/$icon.png', width: 34, height: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.3)),
                    const SizedBox(height: 1),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kSub)),
                  ]),
                ),
                if (time != null) Text(time, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.3)),
              ]),
            ),
          ),
        ),
      );

  Widget _upRow((DateTime, String, bool, String) u, DateTime today, {bool last = false}) {
    final n = dday(u.$1, today);
    return InkWell(
      onTap: () => setState(() {
        month = DateTime(u.$1.year, u.$1.month);
        sel = u.$1;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFF1F3F2)))),
        child: Row(children: [
          SizedBox(
            width: 58,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: n == 0 ? kBlue : (u.$3 ? _annivSoft : kSoftGreen), borderRadius: BorderRadius.circular(4)),
                child: Text(ddayText(n), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: n == 0 ? Colors.white : (u.$3 ? const Color(0xFFA9740A) : kBlue))),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: Text(u.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kInk))),
          Text('${u.$1.month}.${u.$1.day} ${_wk[u.$1.weekday % 7]}', style: const TextStyle(fontSize: 12, color: kMute)),
        ]),
      ),
    );
  }
}


// 머리 오른쪽 달별 계절 그림 (12-05 대표님: 평면 일러스트 12장, assets/art/cal_01~12) — 둥실둥실, 달 넘기면 바뀜
class _HeadArt extends StatefulWidget {
  final int m;
  const _HeadArt(this.m);
  @override
  State<_HeadArt> createState() => _HeadArtState();
}

class _HeadArtState extends State<_HeadArt> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) _a.repeat(reverse: true);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, -4 * Curves.easeInOut.transform(_a.value)),
          child: Transform.rotate(angle: 0.03 - 0.06 * Curves.easeInOut.transform(_a.value), child: child),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          transitionBuilder: (w, an) => FadeTransition(opacity: an, child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(an), child: w)),
          child: Image.asset(
            'assets/art/cal_${widget.m.toString().padLeft(2, '0')}.png',
            key: ValueKey(widget.m),
            width: 132,
            height: 132,
            filterQuality: FilterQuality.medium,
          ),
        ),
      );
}
