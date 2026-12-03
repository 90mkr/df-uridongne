// 달력 (본부, 대표님 12-03 · 12-04 수정): 홈 머리의 작은 파란 달력 단추 → 한 달 달력에
// 「내 기념일」(금색 점)과 「일정 관리」에서 등록한 일정(파란 점)을 보여 줌. 행사는 달력에 넣지 않음.
// 날을 누르면 그날 목록이 아래에.
import 'package:flutter/material.dart';

import '../features/anniv/data.dart';
import '../features/schedule/data.dart';
import '../features/schedule/feature.dart' show editSched;
import 'data.dart';
import 'theme.dart';
import 'ui.dart';

const _annivColor = Color(0xFFE0A21A); // 기념일 점 (금색)
const _sunColor = Color(0xFFE5484D);

/// 홈 머리에 두는 작은 녹색 달력 단추
class CalBtn extends StatelessWidget {
  final Complex c;
  const CalBtn({super.key, required this.c});

  @override
  Widget build(BuildContext context) => Tooltip(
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
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 40), children: [
        // ── 머리: 큰 달 숫자 + 해 + 이번 달 요약 / 오른쪽 넘김 단추
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${month.year}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kMute, letterSpacing: 0.4)),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${month.month}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -1.6, height: 1.05)),
                const TextSpan(text: '월', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, color: kInk)),
              ])),
              const SizedBox(height: 4),
              Text(
                nSched + nAnn == 0 ? '이번 달은 등록한 날이 없어요' : '일정 $nSched · 기념일 $nAnn',
                style: const TextStyle(fontSize: 12.5, color: kSub, letterSpacing: -0.2),
              ),
            ]),
          ),
          if (!isThisMonth) ...[
            _pill('오늘', () => setState(() {
                  month = DateTime(today.year, today.month);
                  sel = today;
                })),
            const SizedBox(width: 6),
          ],
          _arrow(Icons.chevron_left_rounded, () => _move(-1)),
          const SizedBox(width: 6),
          _arrow(Icons.chevron_right_rounded, () => _move(1)),
        ]),
        const SizedBox(height: 16),
        // ── 달력 판
        Container(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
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
                  child: Text(_wk[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: i == 0 ? _sunColor : kMute)),
                ),
            ]),
            const SizedBox(height: 8),
            Container(height: 1, color: kLine),
            const SizedBox(height: 4),
            for (var r = 0; r < rows; r++)
              Row(children: [
                for (var c = 0; c < 7; c++) Expanded(child: _cell(first.add(Duration(days: r * 7 + c - lead)), today)),
              ]),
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
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (dayAnn.isEmpty && daySched.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine), bottom: BorderSide(color: kLine))),
                  child: const Text('비어 있는 날이에요', style: TextStyle(fontSize: 13, color: kMute)),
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
          for (final u in up) _upRow(u, today),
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

  Widget _cell(DateTime d, DateTime today) {
    final inMonth = d.month == month.month;
    final isToday = _same(today, d);
    final isSel = _same(sel, d);
    final hasAnn = _annivOn(d).isNotEmpty;
    final hasEv = schedOn(d).isNotEmpty;
    final isSun = d.weekday == DateTime.sunday;
    final numColor = isSel
        ? Colors.white
        : !inMonth
            ? kLine
            : isToday
                ? kBlue
                : (isSun ? _sunColor : kInk);
    return GestureDetector(
      onTap: () => setState(() {
        if (!inMonth) month = DateTime(d.year, d.month);
        sel = d;
      }),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 50,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSel ? kBlue : null,
              border: isToday && !isSel ? Border.all(color: kBlue) : null,
            ),
            child: Text('${d.day}', style: TextStyle(fontSize: 14, fontWeight: isSel || isToday ? FontWeight.w800 : FontWeight.w500, color: numColor)),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 5,
            child: inMonth
                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (hasAnn) _dot(_annivColor),
                    if (hasAnn && hasEv) const SizedBox(width: 3),
                    if (hasEv) _dot(kBlue),
                  ])
                : null,
          ),
        ]),
      ),
    );
  }

  Widget _dot(Color c) => Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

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
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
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

  Widget _upRow((DateTime, String, bool, String) u, DateTime today) {
    final n = dday(u.$1, today);
    return InkWell(
      onTap: () => setState(() {
        month = DateTime(u.$1.year, u.$1.month);
        sel = u.$1;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
        child: Row(children: [
          SizedBox(
            width: 58,
            child: Text(ddayText(n), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: n == 0 ? kBlue : kInk)),
          ),
          Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: u.$3 ? _annivColor : kBlue)),
          const SizedBox(width: 8),
          Expanded(child: Text(u.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kInk))),
          Text('${u.$1.month}.${u.$1.day} ${_wk[u.$1.weekday % 7]}', style: const TextStyle(fontSize: 12, color: kMute)),
        ]),
      ),
    );
  }
}
