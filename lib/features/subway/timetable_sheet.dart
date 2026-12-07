// 「전체 시간표」 창 (대표님 12-07: 다음 열차 2~3대만 나와 막차까지 보고 싶음)
// 네이버식 — 가운데 시(時), 양옆에 방향별 분(分). 지금 시각 줄로 바로 내려가고, 지나간 열차는 흐리게, 다음 열차는 녹색 굵게.
// 요일(평일·토·일)을 골라 볼 수 있음. 시간표를 받아 둔 역만 (수도권 실시간 역은 곧 올 몇 대뿐이라 제외)
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';

Future<void> openTimetable(BuildContext context, Station s) => showSheet(context, (ctx) => _Sheet(s: s));

class _Sheet extends StatefulWidget {
  final Station s;
  const _Sheet({required this.s});
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  late String day = Station.dayCode(DateTime.now());
  final _nowKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _jump();
  }

  // 지금 시각 줄이 위쪽에 오게
  void _jump() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _nowKey.currentContext;
        if (c != null) Scrollable.ensureVisible(c, alignment: 0.08, duration: const Duration(milliseconds: 280));
      });

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final now = DateTime.now();
    final today = Station.dayCode(now);
    final isToday = day == today;
    final cur = now.hour * 60 + now.minute;
    final dirs = s.dirs;

    // 시(時)별로 묶기 — 새벽 0~1시 열차는 그날 맨 끝(24·25시)으로
    int hourOf(String t) {
      final h = int.tryParse(t.substring(0, 2)) ?? 0;
      return h < 4 ? h + 24 : h;
    }

    final by = <String, Map<int, List<String>>>{};
    final hours = <int>{};
    for (final ud in dirs) {
      final m = <int, List<String>>{};
      for (final (t, _) in s.day(day, ud)) {
        final h = hourOf(t);
        (m[h] ??= []).add(t.substring(2, 4));
        hours.add(h);
      }
      by[ud] = m;
    }
    final hs = hours.toList()..sort();

    // 오늘이면 방향마다 다음 열차 한 대 (녹색 굵게)
    final nextT = <String, String>{};
    if (isToday) {
      for (final ud in dirs) {
        final n = s.next(ud, now, n: 1);
        if (n.isNotEmpty) nextT[ud] = n.first.hhmm;
      }
    }
    final curH = now.hour < 4 ? now.hour + 24 : now.hour;
    final curAdj = now.hour < 4 ? cur + 1440 : cur;
    // 지금 줄: 지금 시각 이후 첫 줄 (막차가 지났으면 표시 안 함)
    final nowRow = isToday ? hs.firstWhere((h) => h >= curH, orElse: () => -1) : -1;

    String names(String ud) => s.towards(ud, now);

    Widget mins(String ud, int h, {required bool left}) {
      final list = by[ud]?[h] ?? const <String>[];
      return Wrap(
        alignment: left ? WrapAlignment.end : WrapAlignment.start,
        spacing: 8,
        runSpacing: 2,
        children: [
          for (final mm in list)
            Builder(builder: (_) {
              final t = h * 60 + (int.tryParse(mm) ?? 0);
              final past = isToday && t < curAdj;
              final hh = (h % 24).toString().padLeft(2, '0');
              final isNext = nextT[ud] == '$hh$mm';
              return Text(
                mm,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: isNext ? FontWeight.w800 : FontWeight.w500,
                  color: isNext ? kBlue : (past ? const Color(0xFFC3C7CE) : kInk),
                ),
              );
            }),
        ],
      );
    }

    final two = dirs.length > 1;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 머리: 역 이름 · 노선 · 요일 고르기
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 12, kPad, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${s.name}역 ', style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: '전체 시간표', style: TextStyle(fontWeight: FontWeight.w300)),
            ]),
            style: const TextStyle(fontSize: 17, letterSpacing: -0.5, color: kInk),
          ),
          const SizedBox(height: 2),
          Text('${s.line} · 시간표 기준이라 몇 분 늦어질 수 있어요', style: T.tiny),
          const SizedBox(height: 10),
          Row(children: [
            for (final (code, label) in const [('01', '평일'), ('02', '토요일'), ('03', '일요일·공휴일')])
              if (code == '01' || s.hasDay(code))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () {
                      setState(() => day = code);
                      if (code == today) _jump();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: day == code ? const Color(0xFFF1FCF6) : Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: day == code ? kBlue : kLine),
                      ),
                      child: Text(code == today ? '$label(오늘)' : label, style: TextStyle(fontSize: 12, fontWeight: day == code ? FontWeight.w700 : FontWeight.w500, color: day == code ? kBlue : kSub)),
                    ),
                  ),
                ),
          ]),
        ]),
      ),
      // 방향 이름 줄 (고정)
      Container(
        padding: const EdgeInsets.symmetric(horizontal: kPad, vertical: 8),
        decoration: const BoxDecoration(color: Color(0xFFF7F9F8), border: Border(top: BorderSide(color: kLine), bottom: BorderSide(color: kLine))),
        child: Row(children: [
          if (two) Expanded(child: Text(names(dirs[0]), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kInk))),
          const SizedBox(width: 44, child: Text('시', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: kSub))),
          Expanded(child: Text(names(two ? dirs[1] : dirs[0]), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kInk))),
        ]),
      ),
      Flexible(
        child: hs.isEmpty
            ? const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('이 요일 시간표가 없어요', style: T.small)))
            : SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(children: [
                  for (final h in hs)
                    Container(
                      key: h == nowRow ? _nowKey : null,
                      padding: const EdgeInsets.symmetric(horizontal: kPad, vertical: 7),
                      decoration: BoxDecoration(
                        color: h == nowRow ? const Color(0xFFF1FCF6) : Colors.white,
                        border: const Border(bottom: BorderSide(color: Color(0xFFEEF1F0))),
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (two) Expanded(child: mins(dirs[0], h, left: true)),
                        SizedBox(
                          width: 44,
                          child: Text(
                            (h % 24).toString().padLeft(2, '0'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w800, color: h == nowRow ? kBlue : kSub),
                          ),
                        ),
                        Expanded(child: mins(two ? dirs[1] : dirs[0], h, left: false)),
                      ]),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text([for (final ud in dirs) if (s.day(day, ud).isNotEmpty) '${s.dest(ud, now)} 첫차 ${_hm(s.day(day, ud).first.$1)} · 막차 ${_hm(s.day(day, ud).last.$1)}'].join('\n'), textAlign: TextAlign.center, style: T.tiny),
                  ),
                ]),
              ),
      ),
    ]);
  }
}

String _hm(String t) => '${t.substring(0, 2)}:${t.substring(2, 4)}';
