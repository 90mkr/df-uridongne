// 일정 관리 (생활 도구 「일정 관리」, 대표님 12-04): 날짜·시각을 정해 등록 → 달력에 찍힘 → 다가오면 첫 화면 소식 맨 위.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/kdays.dart' show isRedDay;
import '../../core/ui.dart';
import '../anniv/data.dart' show dday, ddayText, annivs, annivsOn, annivArt, loadAnnivs, Anniv;
import 'data.dart';
import '../../core/back_nav.dart';
import '../../core/calendar_page.dart' show CalendarPage;

const _wd = ['월', '화', '수', '목', '금', '토', '일'];

class ScheduleFeature extends Feature {
  @override
  String get id => 'schedule';
  @override
  String get name => '달력'; // 12-12 대표님: 「일정 관리」와 달력을 하나로 — 이름은 달력
  @override
  String get icon => 'schedule';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 61;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  // 12-12 대표님: 들어가면 달력이 바로 — 날짜 누르고 등록 (예전 목록 화면 SchedulePage 는 안 씀)
  Widget page(BuildContext context, Complex c) => CalendarPage(c: c);

  // 홈 「달력·일정」 칸 (대표님 12-05): 왼쪽 반은 작은 달력(일정 있는 날 점), 오른쪽은 고른 날 일정 — 일정 없어도 달력으로 씀
  @override
  Widget? mainCard(BuildContext context, Complex c) => const _CalCard();

  // 첫 화면 소식 맨 위: 일주일 안에 다가온 일정 (가장 가까운 것 하나)
  @override
  Future<Brief?> brief(Complex c, DateTime now) async {
    await loadScheds();
    final up = upcomingScheds(now);
    if (up.isEmpty) return null;
    final s = up.first;
    final n = dday(s.date, now);
    if (n > 7) return null;
    return Brief(
      icon: 'schedule',
      kicker: '다가오는 일정',
      bold: n == 0 ? '오늘 ' : (n == 1 ? '내일 ' : '$n일 뒤 '),
      hot: s.title,
      sub: '${s.date.month}월 ${s.date.day}일 (${_wd[s.date.weekday - 1]})${s.time.isEmpty ? '' : ' · ${s.time}'}',
      score: n <= 1 ? 85 : (n <= 3 ? 65 : 40),
    );
  }
}

// ignore: unused_element
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});
  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  @override
  void initState() {
    super.initState();
    loadScheds().whenComplete(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _edit([Sched? s]) async {
    await editSched(context, s: s);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final up = upcomingScheds(now);
    final top = MediaQuery.of(context).padding.top;
    final groups = <DateTime, List<Sched>>{};
    for (final s in up) {
      groups.putIfAbsent(s.date, () => []).add(s);
    }
    return Scaffold(
      backgroundColor: Colors.white,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kBlue,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('일정 등록', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(kPad, top + 6, kPad, 100),
        children: [
          Row(children: [
            const PillHead('일정 관리', inset: kPad),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(0, 14, 0, 0), // 12-12: 알약에 붙어 있던 설명 — 띄우고 아래 내용과 왼쪽 줄 맞춤
            child: Text('등록한 일정은 달력에 찍히고, 다가오면 첫 화면 맨 위에 알려 드려요.', style: TextStyle(fontSize: 12.5, color: kSub, height: 1.4)),
          ),
          const SizedBox(height: 18),
          if (groups.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40),
              decoration: cardBox(),
              child: const Column(children: [
                LineIcon('schedule', size: 56),
                SizedBox(height: 12),
                MixTitle('챙길 일정을', '등록해 보세요', size: 17),
                SizedBox(height: 6),
                Text('병원 예약, 모임, 마감처럼 날짜가 있는 일을 적어 두세요', style: T.small, textAlign: TextAlign.center),
              ]),
            )
          else
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Text(
                  '${e.key.month}월 ${e.key.day}일 (${_wd[e.key.weekday - 1]}) · ${ddayText(dday(e.key, now))}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk),
                ),
              ),
              for (final s in e.value)
                GestureDetector(
                  onTap: () => _edit(s),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: cardBox(r: 9),
                    child: Row(children: [
                      Container(width: 4, height: 34, decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: kInk)),
                      ),
                      if (s.time.isNotEmpty) Text(s.time, style: T.tiny),
                    ]),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}

/// 일정 등록·고치기 창 (달력에서도 씀 — 고른 날짜로 새로 등록)
Future<void> editSched(BuildContext context, {Sched? s, DateTime? date}) async {
  // 12-12 대표님: 아래에서 올라오는 흰 창 말고 등록 화면으로
  final r = await Navigator.push<Object>(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead(s == null ? '일정 등록' : '일정 고치기')),
        body: SafeArea(top: false, child: _SchedForm(s: s, date: date)),
      ),
    ),
  );
  if (r == null) return;
  final l = [...schedules.value];
  if (r == 'del' && s != null) {
    l.removeWhere((x) => x.id == s.id);
  } else if (r is Sched) {
    final i = l.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      l[i] = r;
    } else {
      l.add(r);
    }
  }
  await saveScheds(l);
}

class _SchedForm extends StatefulWidget {
  final Sched? s;
  final DateTime? date;
  const _SchedForm({this.s, this.date});
  @override
  State<_SchedForm> createState() => _SchedFormState();
}

class _SchedFormState extends State<_SchedForm> {
  late final title = TextEditingController(text: widget.s?.title ?? '');
  late DateTime date = widget.s?.date ?? widget.date ?? DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  late String time = widget.s?.time ?? '';

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2040));
    if (d != null) setState(() => date = d);
  }

  Future<void> _pickTime() async {
    final init = time.isEmpty
        ? TimeOfDay.now()
        : TimeOfDay(hour: int.parse(time.split(':')[0]), minute: int.parse(time.split(':')[1]));
    final t = await showTimePicker(context: context, initialTime: init);
    if (t != null) {
      setState(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  Widget _pick(String label, String value, VoidCallback onTap, {VoidCallback? onLong}) => GestureDetector(
        onTap: onTap,
        onLongPress: onLong,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: cardBox(r: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: T.tiny),
            const SizedBox(height: 3),
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(kPad, 18, kPad, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 4),
          Field('무엇을 하나요', title, hint: '예: 병원 예약, 모임', max: 30),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _pick('날짜', '${date.year}년 ${date.month}월 ${date.day}일 (${_wd[date.weekday - 1]})', _pickDate),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _pick('시각 (선택)', time.isEmpty ? '없음' : time, _pickTime, onLong: () => setState(() => time = '')),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('시각을 지우려면 시각 칸을 길게 누르세요', style: T.tiny),
          ),
          const SizedBox(height: 18),
          Row(children: [
            if (widget.s != null) ...[
              SizedBox(width: 90, child: Btn('지우기', onTap: () => Navigator.pop(context, 'del'))),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Btn('저장', primary: true, onTap: () {
                final t = title.text.trim();
                if (t.isEmpty) return toast(context, '무엇을 하는지 적어 주세요');
                Navigator.pop(
                  context,
                  Sched(
                    id: widget.s?.id ?? DateTime.now().millisecondsSinceEpoch % 1000000000,
                    title: t,
                    date: date,
                    time: time,
                  ),
                );
              }),
            ),
          ]),
        ]),
      ),
    );
  }
}


// ---------------- 홈 「달력·일정」 칸 ----------------
class _CalCard extends StatefulWidget {
  const _CalCard();
  @override
  State<_CalCard> createState() => _CalCardState();
}

class _CalCardState extends State<_CalCard> {
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime sel = _today();

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    loadScheds().whenComplete(() {
      if (mounted) setState(() {});
    });
    // 12-07 대표님: 기념일에서 등록한 것도 이 달력에 그림으로
    loadAnnivs().whenComplete(() {
      if (mounted) setState(() {});
    });
    annivs.addListener(_re);
  }

  void _re() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    annivs.removeListener(_re);
    super.dispose();
  }

  Future<void> _add() async {
    await editSched(context, date: sel);
    if (mounted) setState(() {});
  }

  Future<void> _edit(Sched s) async {
    await editSched(context, s: s);
    if (mounted) setState(() {});
  }

  Widget _cal() {
    final today = _today();
    final first = DateTime(month.year, month.month, 1);
    final lead = first.weekday % 7; // 일요일 시작
    final days = DateTime(month.year, month.month + 1, 0).day;
    final has = {
      for (final s in schedules.value)
        if (s.date.year == month.year && s.date.month == month.month) s.date.day,
    };
    final cells = <Widget>[];
    for (var i = 0; i < 42; i++) {
      final d = i - lead + 1;
      if (d < 1 || d > days) {
        cells.add(const SizedBox());
        continue;
      }
      final date = DateTime(month.year, month.month, d);
      final isToday = date == today, isSel = date == sel;
      final sun = i % 7 == 0 || isRedDay(date), sat = i % 7 == 6; // 12-20 대표님: 명절·공휴일도 빨간 날
      final ann = annivsOn(date);
      cells.add(GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => sel = date),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
            width: 26,
            height: 21,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              // 12-07 대표님: 기념일은 숫자 뒤에 그림
              if (ann.isNotEmpty && !isToday) Positioned(left: -1, right: -1, top: -4, bottom: -4, child: Image.asset(annivArt(ann.first.kind), fit: BoxFit.contain)),
              Container(
                width: 21,
                height: 21,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isToday ? kBlue : (isSel && ann.isEmpty ? const Color(0xFFE9EEEA) : null),
                  border: isSel && ann.isNotEmpty && !isToday ? Border.all(color: kBlue, width: 1) : null,
                ),
                child: Text('$d',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isToday || isSel || ann.isNotEmpty ? FontWeight.w800 : FontWeight.w500,
                      color: isToday ? Colors.white : (sun ? const Color(0xFFD9534F) : (sat ? const Color(0xFF3B7BD1) : kInk)),
                      shadows: ann.isNotEmpty && !isToday ? const [Shadow(color: Colors.white, blurRadius: 2.5), Shadow(color: Colors.white, blurRadius: 5)] : null,
                    )),
              ),
              if (ann.isNotEmpty && isToday) Positioned(right: -5, top: -5, child: Image.asset(annivArt(ann.first.kind), width: 13, height: 13)),
            ]),
          ),
          Container(width: 4, height: 4, margin: const EdgeInsets.only(top: 1), decoration: BoxDecoration(shape: BoxShape.circle, color: has.contains(d) ? kBlue : Colors.transparent)),
        ]),
      ));
    }
    final rows = (lead + days + 6) ~/ 7;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Text('${month.month}월', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4)),
        if (month.year != DateTime.now().year) Text(' ${month.year}', style: T.tiny),
        const Spacer(),
        _nav(Icons.chevron_left_rounded, () => setState(() => month = DateTime(month.year, month.month - 1))),
        _nav(Icons.chevron_right_rounded, () => setState(() => month = DateTime(month.year, month.month + 1))),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Text('일월화수목금토'[i],
                textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: i == 0 ? const Color(0xFFD9534F) : (i == 6 ? const Color(0xFF3B7BD1) : kMute))),
          ),
      ]),
      const SizedBox(height: 2),
      for (var r = 0; r < rows; r++)
        SizedBox(height: 27, child: Row(children: [for (var c = 0; c < 7; c++) Expanded(child: cells[r * 7 + c])])),
    ]);
  }

  Widget _nav(IconData i, VoidCallback f) => InkWell(
        onTap: f,
        borderRadius: BorderRadius.circular(4),
        child: Padding(padding: const EdgeInsets.all(2), child: Icon(i, size: 20, color: kSub)),
      );

  // 일정 한 줄 (그날 일정은 진한 초록 막대, 다가오는 일정은 옅은 막대)
  Widget _row(Sched s, String sub, bool on) => GestureDetector(
        onTap: () => _edit(s),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 3, height: 30, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: on ? kBlue : const Color(0xFFCFE6D8), borderRadius: BorderRadius.circular(2))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: kSub)),
              ]),
            ),
          ]),
        ),
      );

  // 그날 기념일 한 줄 (그림 + 이름 + 몇 번째)
  Widget _annRow(Anniv a) {
    final n = a.year == null ? null : sel.year - a.year!;
    final sub = a.kind == '생일' && n != null && n > 0 ? '$n번째 생일' : (n != null && n > 0 ? '$n주년' : a.kind);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(children: [
        Image.asset(annivArt(a.kind), width: 28, height: 28),
        const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
            Text(sub, maxLines: 1, style: const TextStyle(fontSize: 11, color: Color(0xFFA9740A), fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }

  // 다가오는 일정 날짜: 내일 / 12월 9일 (화) · 14:00
  String _when(Sched s) {
    final n = s.date.difference(_today()).inDays;
    final d = n == 1 ? '내일' : (n == 2 ? '모레' : '${s.date.month}월 ${s.date.day}일 (${_wd[s.date.weekday - 1]})');
    return s.time.isEmpty ? d : '$d · ${s.time}';
  }

  @override
  Widget build(BuildContext context) {
    final list = schedOn(sel);
    final today = _today();
    final dayAnn = annivsOn(sel);
    // 고른 날 다음부터 다가오는 일정 — 오른쪽 칸이 넘치지 않게 그날 일정과 합쳐 4개까지
    final used = list.length + annivsOn(sel).length; // 기념일 줄도 자리 차지
    final room = used >= 3 ? 0 : (used == 0 ? 3 : 4 - used - 1);
    final more = room <= 0 ? const <Sched>[] : upcomingScheds(sel.add(const Duration(days: 1))).take(room).toList();
    final n = sel.difference(today).inDays;
    final head = n == 0 ? '오늘' : (n == 1 ? '내일' : '${sel.month}월 ${sel.day}일');
    return Container(
      decoration: homeCardBox(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _cal()),
          Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: const Color(0xFFEEF0F2)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                // 12-20: 오른쪽에 ⋮ 가 붙어 좁은 폰(360)에서 「12월 20일 일요일」이 넘치지 않게 한 줄로 살짝 줄임
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: head, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                      TextSpan(text: ' ${_wd[sel.weekday - 1]}요일', style: const TextStyle(fontSize: 12, color: kSub)),
                    ])),
                  ),
                ),
                InkWell(
                  onTap: _add,
                  borderRadius: BorderRadius.circular(4),
                  child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.add_rounded, size: 21, color: kBlue)),
                ),
                const HomeMore(), // 12-20 홈 카드 ⋮
              ]),
              const SizedBox(height: 8),
              // 12-05 대표님: 그날 일정이 없으면 늘 비어 보임 → 아래에 다가오는 일정 몇 개
              if (list.isEmpty && more.isEmpty && dayAnn.isEmpty)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _add,
                    child: const Align(
                      alignment: Alignment.topLeft,
                      child: Text('일정이 없어요\n＋ 로 등록', style: TextStyle(fontSize: 12, color: kMute, height: 1.4)),
                    ),
                  ),
                )
              else ...[
                for (final a in dayAnn.take(2)) _annRow(a),
                for (final s in list.take(4)) _row(s, s.time.isEmpty ? '하루 종일' : s.time, true),
                if (list.length > 4) Text('외 ${list.length - 4}개', style: T.tiny),
                if (more.isNotEmpty) ...[
                  if (list.isNotEmpty) const SizedBox(height: 4),
                  Text(list.isEmpty ? '일정 없음 · 다가오는 일정' : '다가오는 일정', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kSub)),
                  const SizedBox(height: 7),
                  for (final s in more) _row(s, _when(s), false),
                ],
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
