// 달력 (본부, 대표님 12-03): 홈 그림 띠의 작은 녹색 달력 단추 → 한 달 달력에
// 「내 기념일」(금색 점)과 「주변 행사·일정」(녹색 점)을 함께 보여 줌. 날을 누르면 그날 목록이 아래에.
import 'package:flutter/material.dart';

import '../features/anniv/data.dart';
import '../features/events/data.dart';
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
  List<Ev> evs = [];

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    loadAnnivs().whenComplete(() {
      if (mounted) setState(() {});
    });
    Future.wait<List<Ev>>([autoEvents(widget.c.areaId), localEvents(widget.c)]).then((r) {
      if (mounted) setState(() => evs = [...r[0], ...r[1]]);
    });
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

  List<Ev> _evOn(DateTime d) {
    final s = DateTime(d.year, d.month, d.day);
    final e = s.add(const Duration(days: 1)).subtract(const Duration(milliseconds: 1));
    return [for (final x in evs) if (x.overlaps(s, e)) x];
  }

  static bool _same(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final lead = first.weekday % 7; // 일요일 = 0
    final days = DateTime(month.year, month.month + 1, 0).day;
    final today = _today();
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var day = 1; day <= days; day++) _cell(DateTime(month.year, month.month, day), today),
    ];
    final dayAnn = _annivOn(sel);
    final dayEv = _evOn(sel);
    return DetailPage(
      title: '달력',
      icon: null,
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 30), children: [
        Row(children: [
          IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left_rounded, size: 26, color: kInk)),
          Expanded(
            child: Text('${month.year}년 ${month.month}월', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4)),
          ),
          IconButton(onPressed: () => _move(1), icon: const Icon(Icons.chevron_right_rounded, size: 26, color: kInk)),
        ]),
        Row(children: [
          for (final w in const ['일', '월', '화', '수', '목', '금', '토'])
            Expanded(
              child: Text(w, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: w == '일' ? _sunColor : kSub)),
            ),
        ]),
        const SizedBox(height: 6),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          childAspectRatio: 1,
          children: cells,
        ),
        const SizedBox(height: 10),
        Row(children: [
          _legend(_annivColor, '내 기념일'),
          const SizedBox(width: 14),
          _legend(kBlue, '행사·일정'),
        ]),
        const SizedBox(height: 18),
        Text('${sel.month}월 ${sel.day}일', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
        const SizedBox(height: 10),
        if (dayAnn.isEmpty && dayEv.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('이 날은 기념일·행사가 없어요', style: T.small))
        else ...[
          for (final a in dayAnn) _item(_annivColor, a.title, '${a.kind} · ${a.dateText}', null),
          for (final e in dayEv) _item(kBlue, e.title, e.place, e.time.isEmpty ? null : e.time),
        ],
      ]),
    );
  }

  Widget _cell(DateTime d, DateTime today) {
    final isToday = _same(today, d);
    final isSel = _same(sel, d);
    final hasAnn = _annivOn(d).isNotEmpty;
    final hasEv = _evOn(d).isNotEmpty;
    final isSun = d.weekday == DateTime.sunday;
    return GestureDetector(
      onTap: () => setState(() => sel = d),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          color: isSel ? kBlue.withValues(alpha: 0.10) : null,
          border: Border.all(color: isSel ? kBlue : Colors.transparent),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: isToday ? const BoxDecoration(shape: BoxShape.circle, color: kBlue) : null,
            child: Text('${d.day}', style: TextStyle(fontSize: 13, fontWeight: isToday || isSel ? FontWeight.w800 : FontWeight.w500, color: isToday ? Colors.white : (isSun ? _sunColor : kInk))),
          ),
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (hasAnn) _dot(_annivColor),
            if (hasAnn && hasEv) const SizedBox(width: 3),
            if (hasEv) _dot(kBlue),
          ]),
        ]),
      ),
    );
  }

  Widget _dot(Color c) => Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

  Widget _legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        _dot(c),
        const SizedBox(width: 5),
        Text(t, style: T.tiny),
      ]);

  Widget _item(Color c, String title, String sub, String? time) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: cardBox(r: 9),
        child: Row(children: [
          Container(width: 4, height: 34, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
            ]),
          ),
          if (time != null) Text(time, style: T.tiny),
        ]),
      );
}
