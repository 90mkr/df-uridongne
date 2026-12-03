// 일정 관리 (생활 도구 「일정 관리」, 대표님 12-04): 날짜·시각을 정해 등록 → 달력에 찍힘 → 다가오면 첫 화면 소식 맨 위.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../anniv/data.dart' show dday, ddayText;
import 'data.dart';

const _wd = ['월', '화', '수', '목', '금', '토', '일'];

class ScheduleFeature extends Feature {
  @override
  String get id => 'schedule';
  @override
  String get name => '일정 관리';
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
  Widget page(BuildContext context, Complex c) => const SchedulePage();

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
            IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, size: 26, color: kInk)),
            const SizedBox(width: 2),
            const LineIcon('schedule', size: 32),
            const SizedBox(width: 8),
            const Text('일정 관리', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.7, color: kInk)),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 2, 0, 0),
            child: Text('등록한 일정은 달력에 찍히고, 다가오면 첫 화면 맨 위에 알려 드려요.', style: TextStyle(fontSize: 12.5, color: kSub)),
          ),
          const SizedBox(height: 18),
          if (groups.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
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
  final r = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
    builder: (_) => _SchedForm(s: s, date: date),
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
          MixTitle('일정', widget.s == null ? '등록' : '고치기', size: 17),
          const SizedBox(height: 14),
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
