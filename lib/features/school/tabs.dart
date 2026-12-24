// 학교 생활 탭 (대표님 12-09 「학교 급식 → 학교 생활」, 시안 https://claude.ai/artifact/RoVjQtVkHBdsSzpf46JTZv)
// 급식 · 시간표 · 학사일정 · 학교 정보 — 시간표·학교 정보는 화면을 열 때 나이스에서 바로 받음
import 'package:flutter/material.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';

const _wd = ['월', '화', '수', '목', '금', '토', '일'];
const _sun = Color(0xFFE5484D);
const _sat = Color(0xFF3F7BD9);
const _off = Color(0xFFD13B40);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// 가는 선 가로 탭 (선택한 칸만 녹색 밑줄)
class SchoolTabs extends StatelessWidget {
  final int on;
  final ValueChanged<int> onTap;
  const SchoolTabs({super.key, required this.on, required this.onTap});
  static const names = ['급식', '시간표', '학사일정', '학교 정보', '학원'];

  @override
  Widget build(BuildContext context) => BoxTabs(labels: names, on: on, onTap: onTap, height: 40, fontSize: 13.5);
}

// ---------------- 시간표 ----------------
class SchoolTimeTab extends StatefulWidget {
  final School s;
  final DateTime now;
  const SchoolTimeTab({super.key, required this.s, required this.now});
  @override
  State<SchoolTimeTab> createState() => _TimeState();
}

class _TimeState extends State<SchoolTimeTab> {
  String? grade, cls;
  String? pg; // 고르는 중인 학년
  late DateTime monday;
  late int sel;
  Future<List<Lesson>>? lessons;
  Future<Map<int, List<String>>>? classes;
  var loaded = false;

  @override
  void initState() {
    super.initState();
    final t = _day(widget.now);
    // 주말이면 다음 주
    monday = t.weekday <= 5 ? t.subtract(Duration(days: t.weekday - 1)) : t.add(Duration(days: 8 - t.weekday));
    sel = t.weekday <= 5 ? t.weekday - 1 : 0;
    classes = classesOf(widget.s);
    myClass(widget.s.id).then((v) {
      if (!mounted) return;
      setState(() {
        loaded = true;
        if (v != null) {
          grade = v.$1;
          cls = v.$2;
          _load();
        }
      });
    });
  }

  void _load() {
    if (grade == null || cls == null) return;
    lessons = weekLessons(widget.s, grade!, cls!, monday);
  }

  void _week(int n) => setState(() {
        monday = monday.add(Duration(days: 7 * n));
        final t = _day(widget.now);
        sel = t.difference(monday).inDays.clamp(0, 4).toInt();
        if (t.isBefore(monday) || t.isAfter(monday.add(const Duration(days: 4)))) sel = 0;
        _load();
      });

  Future<void> _pick(String g, String c) async {
    await setMyClass(widget.s.id, g, c);
    if (!mounted) return;
    setState(() {
      grade = g;
      cls = c;
      pg = null;
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const _Wait();
    final days = [for (var i = 0; i < 5; i++) monday.add(Duration(days: i))];
    final today = _day(widget.now);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      // 12-09 대표님: 학년·반은 그누보드 메뉴처럼 드롭박스 둘을 한 줄에 · 드롭박스·요일 칸 직각, 사이 2px
      FutureBuilder<Map<int, List<String>>>(
        future: classes,
        builder: (_, snap) {
          var map = snap.data ?? const <int, List<String>>{};
          if (snap.connectionState == ConnectionState.done && map.isEmpty) {
            final gMax = widget.s.kind == '초' ? 6 : 3;
            map = {for (var g = 1; g <= gMax; g++) g: [for (var c = 1; c <= 12; c++) '$c']};
          }
          final g = pg ?? grade;
          final cs = g == null ? const <String>[] : (map[int.tryParse(g) ?? 0] ?? const <String>[]);
          return Row(children: [
            _Drop(
              width: 82,
              hint: '학년',
              value: g != null && map.containsKey(int.tryParse(g)) ? g : null,
              items: [for (final k in map.keys) ('$k', '$k학년')],
              onChanged: (v) => setState(() {
                pg = v;
                if (v != grade) cls = null;
              }),
            ),
            const SizedBox(width: 2),
            _Drop(
              width: 72,
              hint: '반',
              value: cls != null && cs.contains(cls) && (pg == null || pg == grade) ? cls : null,
              items: [for (final c in cs) (c, '$c반')],
              onChanged: (v) {
                if (v != null && g != null) _pick(g, v);
              },
            ),
            const Spacer(),
            if (grade != null && cls != null) ...[
              _Arrow(Icons.chevron_left_rounded, '지난주', () => _week(-1)),
              Text('${days.first.month}.${days.first.day}–${days.last.month}.${days.last.day}', style: const TextStyle(fontSize: 11.5, color: kSub)),
              _Arrow(Icons.chevron_right_rounded, '다음 주', () => _week(1)),
            ],
          ]);
        },
      ),
      if (grade == null || cls == null)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 12),
          child: Text('우리 아이 학년·반을 고르면 시간표가 나와요.\n한 번 고르면 다음부터 바로 보여 드려요.', style: T.small, textAlign: TextAlign.center),
        ),
      if (grade != null && cls != null) ...[
      const SizedBox(height: 8),
      Row(children: [
        for (final (i, d) in days.indexed) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(2),
              onTap: () => setState(() => sel = i),
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: i == sel ? kBlue : Colors.white,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: i == sel ? kBlue : kLine),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_wd[i], style: TextStyle(fontSize: 11.5, color: i == sel ? Colors.white : kSub)),
                  Text('${d.day}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: i == sel ? Colors.white : (d == today ? kBlue : kInk))),
                ]),
              ),
            ),
          ),
        ],
      ]),
      FutureBuilder<List<Lesson>>(
        future: lessons,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) return const _Wait();
          final all = snap.data ?? const <Lesson>[];
          if (all.isEmpty) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(4, 18, 4, 14),
              child: Text('학교가 아직 이 주 시간표를 나이스에 올리지 않았어요.\n올라오면 바로 보여 드려요.', style: T.small, textAlign: TextAlign.center),
            );
          }
          final dayL = all.where((l) => l.ymd == ymd(days[sel])).toList();
          final maxP = all.map((l) => l.period).fold(0, (a, b) => b > a ? b : a);
          // 지금 몇 교시 (대표님 12-09: 다른 앱처럼 지금 시간으로 몇 교시인지까지)
          final bell = bellTimes(widget.s.kind, maxP < 7 ? 7 : maxP);
          final isToday = days[sel] == today;
          final nowM = widget.now.hour * 60 + widget.now.minute;
          final lastP = dayL.isEmpty ? 0 : dayL.map((l) => l.period).reduce((a, b) => b > a ? b : a);
          final cur = isToday ? nowPeriod(bell, nowM, lastP) : null;
          // 학교가 한 주를 1교시만 올려 둔 경우 (12-09 인천은송초 3-1: 나이스 자료 자체가 요일마다 1교시 1건)
          final thin = maxP <= 1;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 10),
            if (thin) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(color: const Color(0xFFF6F8F7), borderRadius: BorderRadius.circular(2)),
                child: const Text('학교가 이번 주 시간표를 나이스에 1교시만 올려 두었어요.\n학교가 나머지를 채우면 바로 보여 드려요. 지난주·다음 주는 ‹ › 로 볼 수 있어요.', style: TextStyle(fontSize: 12, height: 1.45, color: kSub)),
              ),
              const SizedBox(height: 8),
            ],
            if (cur != null && dayL.isNotEmpty) ...[
              _NowBar(cur: cur, lessons: dayL, bell: bell),
              const SizedBox(height: 8),
            ],
            if (dayL.isEmpty)
              const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 10), child: Text('이날은 수업이 없어요', style: T.small, textAlign: TextAlign.center))
            else
              Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), border: Border.all(color: kLine)),
                child: Column(children: [
                  for (final (i, l) in dayL.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: kLine),
                    Builder(builder: (_) {
                      final on = cur != null && cur.$1 == l.period && cur.$2;
                      final t = l.period <= bell.length ? bell[l.period - 1] : null;
                      return Container(
                        height: 48,
                        color: on ? const Color(0xFFF1FCF6) : null,
                        child: Row(children: [
                          SizedBox(
                            width: 105, // 12-09 대표님: 교시 칸 1.5배
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text('${l.period}교시', style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w800 : FontWeight.w500, color: on ? kBlue : kSub)),
                              if (t != null) Text('${hm(t.$1)}~${hm(t.$2)}', style: const TextStyle(fontSize: 10, color: kMute)),
                            ]),
                          ),
                          Expanded(child: Text(l.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
                          if (on) const Padding(padding: EdgeInsets.only(right: 10), child: Pill('지금 수업 중', color: kBlue, bg: kSoft)),
                          const SizedBox(width: 6),
                        ]),
                      );
                    }),
                  ],
                ]),
              ),
            const SizedBox(height: 16),
            const Padding(padding: EdgeInsets.only(left: 4), child: Text('이번 주 한눈에', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800))),
            const SizedBox(height: 8),
            // 휴대폰에서 표는 줄바꿈 대신 옆으로 밀기
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), border: Border.all(color: kLine)),
                clipBehavior: Clip.antiAlias,
                child: Table(
                  defaultColumnWidth: const FixedColumnWidth(62),
                  columnWidths: const {0: FixedColumnWidth(30)},
                  border: const TableBorder(horizontalInside: BorderSide(color: kLine), verticalInside: BorderSide(color: kLine)),
                  children: [
                    TableRow(decoration: const BoxDecoration(color: Color(0xFFF6F8F7)), children: [
                      const SizedBox(height: 32),
                      for (final (i, d) in days.indexed)
                        _cell('${_wd[i]} ${d.day}', head: true, on: i == sel),
                    ]),
                    for (var p = 1; p <= maxP; p++)
                      TableRow(children: [
                        _cell('$p', sub: true),
                        for (final (i, d) in days.indexed)
                          _cell(all.where((l) => l.ymd == ymd(d) && l.period == p).map((l) => l.subject).firstOrNull ?? '', on: i == sel),
                      ]),
                  ],
                ),
              ),
            ),
          ]);
        },
      ),
      const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 4), child: Text('학교가 나이스에 올린 시간표예요. 바뀐 수업은 다를 수 있어요. 수업 시각은 보통 시간표 기준이라 학교마다 몇 분씩 다를 수 있어요.', style: T.tiny)),
      ],
    ]);
  }

  Widget _cell(String t, {bool head = false, bool sub = false, bool on = false}) => Container(
        height: head ? 32 : 40,
        alignment: Alignment.center,
        color: on && !head ? const Color(0xFFF1FCF6) : null,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Text(
          t,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: head || sub ? 11.5 : 12, height: 1.2, color: sub ? kSub : (head && on ? kBlue : kInk), fontWeight: head ? FontWeight.w700 : FontWeight.w500),
        ),
      );
}

class _Arrow extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _Arrow(this.icon, this.tip, this.onTap);
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        padding: EdgeInsets.zero,
        onPressed: onTap,
        icon: Icon(icon, size: 22, color: kSub),
      );
}

class _Wait extends StatelessWidget {
  const _Wait();
  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.all(28), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: kBlue, strokeWidth: 2))));
}

// ---------------- 학사일정 (달력 + 목록) ----------------
class SchoolSchedTab extends StatefulWidget {
  final School s;
  final DateTime now;
  const SchoolSchedTab({super.key, required this.s, required this.now});
  @override
  State<SchoolSchedTab> createState() => _SchedState();
}

class _SchedState extends State<SchoolSchedTab> {
  late DateTime month = DateTime(widget.now.year, widget.now.month);
  DateTime? pick;

  @override
  Widget build(BuildContext context) {
    final today = _day(widget.now);
    final evs = <DateTime, List<String>>{};
    for (final (d, n) in widget.s.events) {
      final t = DateTime.tryParse(d);
      if (t == null) continue;
      evs.putIfAbsent(_day(t), () => []).add(n);
    }
    final first = DateTime(month.year, month.month);
    final lead = first.weekday % 7; // 일요일 시작
    final nDays = DateTime(month.year, month.month + 1, 0).day;
    final cells = <DateTime?>[for (var i = 0; i < lead; i++) null, for (var d = 1; d <= nDays; d++) DateTime(month.year, month.month, d)];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final canPrev = month.isAfter(DateTime(today.year, today.month));
    final canNext = month.isBefore(DateTime(today.year, today.month + 2));
    final list = [
      for (final e in evs.entries)
        if (e.key.year == month.year && e.key.month == month.month && !e.key.isBefore(today) && (pick == null || e.key == pick))
          for (final n in e.value) (e.key, n),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      Row(children: [
        const SizedBox(width: 4),
        Text('${month.year}', style: const TextStyle(fontSize: 11, color: kMute)),
        const SizedBox(width: 6),
        Text.rich(TextSpan(children: [
          TextSpan(text: '${month.month}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const TextSpan(text: '월', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w300)),
        ])),
        const Spacer(),
        _Arrow(Icons.chevron_left_rounded, '이전 달', canPrev ? () => setState(() {
              month = DateTime(month.year, month.month - 1);
              pick = null;
            }) : () {}),
        _Arrow(Icons.chevron_right_rounded, '다음 달', canNext ? () => setState(() {
              month = DateTime(month.year, month.month + 1);
              pick = null;
            }) : () {}),
      ]),
      Row(children: [
        for (final (i, w) in ['일', '월', '화', '수', '목', '금', '토'].indexed)
          Expanded(child: Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(w, style: TextStyle(fontSize: 11, color: i == 0 ? _sun : (i == 6 ? _sat : kSub)))))),
      ]),
      for (var r = 0; r < cells.length ~/ 7; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(child: Builder(builder: (_) {
              final d = cells[r * 7 + c];
              if (d == null) return const SizedBox(height: 44);
              final e = evs[d];
              final off = e != null && e.any(isOff);
              final isToday = d == today;
              final isPick = d == pick;
              final color = isToday ? Colors.white : (off || c == 0 ? _sun : (c == 6 ? _sat : kInk));
              return InkWell(
                borderRadius: BorderRadius.circular(2),
                onTap: e == null ? null : () => setState(() => pick = isPick ? null : d),
                child: SizedBox(
                  height: 44,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isToday ? kBlue : null,
                        shape: BoxShape.circle,
                        border: isPick && !isToday ? Border.all(color: kBlue) : null,
                      ),
                      child: Text('${d.day}', style: TextStyle(fontSize: 13, fontWeight: e != null || isToday ? FontWeight.w800 : FontWeight.w400, color: color)),
                    ),
                    const SizedBox(height: 2),
                    Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: e == null ? Colors.transparent : (off ? _sun : kMute))),
                  ]),
                ),
              );
            })),
        ]),
      const SizedBox(height: 8),
      const Divider(height: 1, color: kLine),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
          child: Text(widget.s.events.isEmpty ? '학교가 아직 학사일정을 나이스에 올리지 않았어요' : '이달에 남은 일정이 없어요', style: T.small, textAlign: TextAlign.center),
        ),
      for (final (i, (d, n)) in list.indexed) ...[
        if (i > 0) const Divider(height: 1, color: kLine),
        SizedBox(
          height: 52,
          child: Row(children: [
            SizedBox(
              width: 50,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${d.day}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.1)),
                Text(_wd[d.weekday - 1], style: const TextStyle(fontSize: 10.5, color: kMute)),
              ]),
            ),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                if (isOff(n)) const Text('쉬는 날 · 등교 없음', style: TextStyle(fontSize: 11.5, color: _off)),
              ]),
            ),
            Text(d == today ? '오늘' : 'D-${d.difference(today).inDays}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: i == 0 ? kBlue : kSub)),
            const SizedBox(width: 6),
          ]),
        ),
      ],
      const Padding(padding: EdgeInsets.fromLTRB(4, 8, 4, 4), child: Text('학교가 나이스에 올린 학사일정 (앞으로 두 달)이에요.', style: T.tiny)),
    ]);
  }
}

// ---------------- 학교 정보 ----------------
class SchoolInfoTab extends StatefulWidget {
  final School s;
  final Complex c;
  const SchoolInfoTab({super.key, required this.s, required this.c});
  @override
  State<SchoolInfoTab> createState() => _InfoState();
}

class _InfoState extends State<SchoolInfoTab> {
  late final Future<Map?> info = schoolInfo(widget.s);

  String _memo(String v) {
    if (v.length != 8) return '';
    final m = int.tryParse(v.substring(4, 6)), d = int.tryParse(v.substring(6, 8));
    return m == null || d == null ? '' : '$m월 $d일';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map?>(
        future: info,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) return const _Wait();
          final r = snap.data ?? const {};
          String v(String k) => '${r[k] ?? ''}'.trim();
          final addr = [v('ORG_RDNMA'), v('ORG_RDNDA')].where((x) => x.isNotEmpty).join(' ');
          final tel = v('ORG_TELNO');
          var home = v('HMPG_ADRES');
          if (home.isNotEmpty && !home.startsWith('http')) home = 'http://$home';
          final kind = [v('FOND_SC_NM'), v('COEDU_SC_NM')].where((x) => x.isNotEmpty).join(' · ');
          final memo = _memo(v('FOAS_MEMRD'));
          final rows = <(String, String, VoidCallback?)>[
            (widget.c.fromWord, distText(meters(widget.c.pos, widget.s.pos)), null),
            if (addr.isNotEmpty) ('주소', addr, null),
            if (tel.isNotEmpty) ('전화', tel, () => callTel(tel)),
            if (home.isNotEmpty) ('홈페이지', home.replaceFirst(RegExp(r'^https?://'), ''), () => openUrl(home)),
            if (kind.isNotEmpty) ('설립', kind, null),
            if (memo.isNotEmpty) ('개교기념일', '$memo · 보통 쉬는 날', null),
          ];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 4),
            for (final (i, (k, t, tap)) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, color: kLine),
              InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 74, child: Text(k, style: const TextStyle(fontSize: 12.5, color: kSub))),
                    Expanded(child: Text(t, style: TextStyle(fontSize: 13.5, height: 1.35, fontWeight: FontWeight.w600, color: tap == null ? kInk : kBlue))),
                    if (tap != null) const Icon(Icons.chevron_right_rounded, size: 18, color: kMute),
                  ]),
                ),
              ),
            ],
            if (r.isEmpty) const Padding(padding: EdgeInsets.fromLTRB(4, 6, 4, 6), child: Text('교육부 나이스 서버가 지금 응답하지 않아요. 잠시 뒤 다시 열어 주세요.', style: T.tiny)),
            const Padding(padding: EdgeInsets.fromLTRB(4, 8, 4, 4), child: Text('출처: 교육부 나이스 교육정보 개방 포털', style: T.tiny)),
          ]);
        },
      );
}

// ---------------- 수업 시각 (보통 시간표) ----------------
// 나이스에는 종 시간이 없어 학교급별 보통 시간으로 계산 (초 40분 · 중 45분 · 고 50분 수업, 쉬는 시간 10분, 4교시 뒤 점심 50분)
List<(int, int)> bellTimes(String kind, int n) {
  final len = kind == '초' ? 40 : (kind == '중' ? 45 : 50);
  var t = kind == '고' ? 8 * 60 + 40 : 9 * 60;
  final out = <(int, int)>[];
  for (var p = 1; p <= n; p++) {
    out.add((t, t + len));
    t += len + (p == 4 ? 50 : 10);
  }
  return out;
}

String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// 지금 (교시, 수업 중인가) — 수업 전이면 (1, false), 쉬는 시간이면 (다음 교시, false), 끝났으면 null
(int, bool)? nowPeriod(List<(int, int)> bell, int now, int last) {
  if (last <= 0) return null;
  for (var p = 1; p <= last && p <= bell.length; p++) {
    final (a, b) = bell[p - 1];
    if (now < a) return (p, false);
    if (now < b) return (p, true);
  }
  return null;
}

// 오늘 시간표 위 한 줄 — 「지금 3교시 · 수학 (10:50까지)」 / 「쉬는 시간 · 다음 4교시 과학」
class _NowBar extends StatelessWidget {
  final (int, bool) cur;
  final List<Lesson> lessons;
  final List<(int, int)> bell;
  const _NowBar({required this.cur, required this.lessons, required this.bell});
  @override
  Widget build(BuildContext context) {
    final (p, inClass) = cur;
    final sub = lessons.where((l) => l.period == p).map((l) => l.subject).firstOrNull ?? '';
    final t = p <= bell.length ? bell[p - 1] : null;
    final first = p == 1 && !inClass;
    final lunch = !inClass && p == 5;
    final head = inClass ? '지금 $p교시' : (first ? '곧 1교시' : (lunch ? '점심시간' : '쉬는 시간'));
    final tail = inClass ? '$sub${t == null ? '' : ' · ${hm(t.$2)}까지'}' : '다음 $p교시 $sub${t == null ? '' : ' · ${hm(t.$1)} 시작'}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(color: inClass ? kBlue : const Color(0xFFF1FCF6), borderRadius: BorderRadius.circular(2)),
      child: Row(children: [
        Icon(inClass ? Icons.menu_book_rounded : Icons.notifications_none_rounded, size: 18, color: inClass ? Colors.white : kBlue),
        const SizedBox(width: 8),
        Text(head, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: inClass ? Colors.white : kBlue)),
        const SizedBox(width: 8),
        Expanded(child: Text(tail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: inClass ? Colors.white : kInk))),
      ]),
    );
  }
}

/// 그누보드 메뉴 같은 드롭박스 (학년·반 고르기, 12-09)
class _Drop extends StatelessWidget {
  final double width;
  final String hint;
  final String? value;
  final List<(String, String)> items;
  final ValueChanged<String?> onChanged;
  const _Drop({required this.width, required this.hint, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: 36,
        padding: const EdgeInsets.only(left: 10, right: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2), border: Border.all(color: const Color(0xFFD5DBD8))),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            isDense: true,
            hint: Text(hint, style: const TextStyle(fontSize: 13.5, color: kMute)),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: kSub),
            borderRadius: BorderRadius.circular(2),
            menuMaxHeight: 320,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.3),
            items: [for (final (v, t) in items) DropdownMenuItem(value: v, child: Text(t))],
            onChanged: items.isEmpty ? null : onChanged,
          ),
        ),
      );
}
