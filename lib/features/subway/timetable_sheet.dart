// 「전체 시간표」 창 (대표님 12-07: 다음 열차 2~3대만 나와 막차까지 보고 싶음)
// 대표님이 보내 주신 네이버 「시간표 도착 정보」 모양 그대로 —
// 위에 방향 두 칸(고른 쪽 짙게), 아래로 지금부터 막차까지 한 줄씩: 출발 시각 · 이 역 › 종착 · 남은 분
// 남은 분은 내림(2분 40초 → 2분). 중간에 끝나는 열차(예: 박촌)는 종착 이름을 짙게 보여 줌. 맨 끝 줄에 「막차」
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'feature.dart' show lineColor;

Future<void> openTimetable(BuildContext context, Station s, {String? ud}) => showSheet(context, (ctx) => _Sheet(s: s.asTable, ud0: ud)); // 12-11: 실시간 역은 하루 시간표로

class _Sheet extends StatefulWidget {
  final Station s;
  final String? ud0;
  const _Sheet({required this.s, this.ud0});
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  late String ud = widget.ud0 ?? (widget.s.dirs.isEmpty ? 'U' : widget.s.dirs.first);
  // 12-07 대표님: 새로고침 단추 + 카운트다운 — 목록은 20초마다 저절로 다시 셈(단추 둘레 원이 줄어드는 걸로 남은 초 표시),
  // 맨 위 다음 열차는 1초마다 「4분 32초」로 줄어듦. 단추를 누르면 바로 다시 셈
  static const _cycle = 20;
  late DateTime at = DateTime.now();
  DateTime clock = DateTime.now();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        clock = DateTime.now();
        if (clock.difference(at).inSeconds >= _cycle) at = clock;
      });
    });
  }

  void _refresh() => setState(() => at = clock = DateTime.now());

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  // 지금부터 막차까지 — 새벽 0~3시 열차는 그날 밤 연장(24시 넘김)으로 셈
  List<Departure> _rest(Station s, String ud, DateTime now) {
    final list = s.day(Station.dayCode(now.hour < 4 ? now.subtract(const Duration(hours: 4)) : now), ud);
    final cur = (now.hour < 4 ? now.hour + 24 : now.hour) * 3600 + now.minute * 60 + now.second;
    final out = <Departure>[];
    for (final (t, end) in list) {
      final h0 = int.tryParse(t.substring(0, 2)), mi = int.tryParse(t.substring(2, 4));
      if (h0 == null || mi == null) continue;
      final dep = (h0 < 4 ? h0 + 24 : h0) * 3600 + mi * 60;
      if (dep + 30 < cur) continue; // 그 분 시작 30초까지는 「곧 출발」
      out.add(Departure(dep <= cur ? 0 : (dep - cur) ~/ 60, t.substring(0, 4), end));
    }
    return out;
  }

  // 맨 위 열차: 초까지 「4분 32초」 (1초마다 줄어듦)
  String _live(Departure d) {
    final h0 = int.parse(d.hhmm.substring(0, 2)), mi = int.parse(d.hhmm.substring(2, 4));
    final c = clock;
    final dep = (h0 < 4 ? h0 + 24 : h0) * 3600 + mi * 60;
    final cur = (c.hour < 4 ? c.hour + 24 : c.hour) * 3600 + c.minute * 60 + c.second;
    final sec = dep - cur;
    if (sec <= 0) return '곧 출발';
    if (sec >= 3600) return _left(sec ~/ 60);
    return sec < 60 ? '$sec초' : '${sec ~/ 60}분 ${(sec % 60).toString().padLeft(2, '0')}초';
  }

  String _left(int m) => m <= 0 ? '곧 출발' : (m < 60 ? '$m분' : '${m ~/ 60}시간 ${m % 60}분');

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final now = at;
    final dirs = s.dirs;
    final rows = _rest(s, ud, now);
    final main = s.dest(ud, now).replaceAll(RegExp(r'행$'), '');
    String hm(DateTime t) => '${t.hour < 12 ? '오전' : '오후'} ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}';

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 머리: 역 이름 + 노선 · 닫기
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 10, 8, 10),
        child: Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${s.name}역 ', style: const TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                TextSpan(text: s.line, style: TextStyle(fontWeight: FontWeight.w700, color: lineColor(s.line))),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, letterSpacing: -0.5),
            ),
          ),
          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, size: 22, color: kInk)),
        ]),
      ),
      const Divider(height: 1, thickness: 1, color: kLine),
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 10),
        child: Row(children: [
          const Text('시간표 도착 정보', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
          const Spacer(),
          Text('${hm(now)} 기준', style: const TextStyle(fontSize: 12, color: kSub)),
          const SizedBox(width: 8),
          _Refresh(left: (_cycle - clock.difference(at).inSeconds).clamp(0, _cycle) / _cycle, onTap: _refresh),
        ]),
      ),
      // 방향 두 칸 — 고른 쪽만 짙게
      if (dirs.length > 1)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPad),
          child: Container(
            height: 40,
            decoration: BoxDecoration(color: const Color(0xFFF1F3F2), borderRadius: BorderRadius.circular(5)),
            child: Row(children: [
              for (final d in dirs)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => ud = d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: d == ud ? const Color(0xFF3A3D42) : Colors.transparent, borderRadius: BorderRadius.circular(5)),
                      child: Text(
                        s.towards(d, now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, letterSpacing: -0.3, fontWeight: d == ud ? FontWeight.w800 : FontWeight.w500, color: d == ud ? Colors.white : kSub),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPad),
          child: Text(s.towards(ud, now), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
        ),
      const SizedBox(height: 4),
      Flexible(
        child: rows.isEmpty
            ? const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: Text('오늘 열차가 끝났어요', style: T.small)))
            : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(kPad, 0, kPad, 16),
                itemCount: rows.length + 1,
                separatorBuilder: (_, i) => i >= rows.length - 1 ? const SizedBox.shrink() : const Divider(height: 1, thickness: 1, color: Color(0xFFEEF1F0)),
                itemBuilder: (_, i) {
                  if (i == rows.length) {
                    return const Padding(padding: EdgeInsets.only(top: 14), child: Text('시간표 기준이라 실제 열차는 몇 분 늦어질 수 있어요', textAlign: TextAlign.center, style: T.tiny));
                  }
                  final d = rows[i];
                  final end = d.end.replaceAll(RegExp(r'역$'), '');
                  final short = end.isNotEmpty && end != main; // 중간에 끝나는 열차
                  final last = i == rows.length - 1;
                  return SizedBox(
                    height: 50,
                    child: Row(children: [
                      SizedBox(
                        width: 50,
                        child: Text(d.clock, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kSub, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: s.name),
                            const TextSpan(text: ' › ', style: TextStyle(color: kMute)),
                            TextSpan(text: end.isEmpty ? main : end, style: TextStyle(fontWeight: short ? FontWeight.w800 : FontWeight.w500, color: kInk)),
                            if (last) const TextSpan(text: '  막차', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFE0603A))),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, color: kSub, letterSpacing: -0.3),
                        ),
                      ),
                      Text(
                        i == 0 ? _live(d) : _left(d.mins),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: i == 0 ? kBlue : const Color(0xFF3F9B6A), fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ]),
                  );
                },
              ),
      ),
    ]);
  }
}

// 새로고침 단추 — 둘레 녹색 원이 다음 자동 갱신까지 남은 시간만큼 줄어듦
class _Refresh extends StatelessWidget {
  final double left; // 1 → 0
  final VoidCallback onTap;
  const _Refresh({required this.left, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Stack(alignment: Alignment.center, children: [
            Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kLine))),
            SizedBox(
              width: 32,
              height: 32,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: left),
                duration: const Duration(milliseconds: 950),
                builder: (_, v, __) => CircularProgressIndicator(value: v, strokeWidth: 1.4, color: kBlue, backgroundColor: Colors.transparent),
              ),
            ),
            const Icon(Icons.refresh_rounded, size: 17, color: kInk),
          ]),
        ),
      );
}
