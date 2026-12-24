// 지하철 「가는 중」 화면 (대표님 12-24) — 알림을 누르거나 「지하철 안내 시작」을 누르면 열림
//  위: 지금 어느 역 · 내릴 때까지 몇 분 (크게) / 아래: 역 줄 위로 열차가 내려감, 역을 누르면 지금 위치로 맞춤 / 맨 아래: 탔어요 · 다음 열차
import 'package:flutter/material.dart';

import '../../core/data.dart' show prefGet;
import '../../core/notify.dart' show canNotify;
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'ride.dart';
import 'ride_ctl.dart';

/// 경로 화면의 단추: 누르면 시간표를 이어 붙여 바로 안내 시작
class RideStartBtn extends StatefulWidget {
  final Future<List<RideSpec>> Function() specs;
  final int? walkSecs; // 첫 역까지 걷는 초 (없으면 노선도 화면에서 고른 「역까지 걷는 시간」)
  const RideStartBtn({super.key, required this.specs, this.walkSecs});
  @override
  State<RideStartBtn> createState() => _RideStartBtnState();
}

class _RideStartBtnState extends State<RideStartBtn> {
  bool busy = false;

  Future<void> _go() async {
    if (busy) return;
    setState(() => busy = true);
    Ride? r;
    try {
      final w = widget.walkSecs ?? (int.tryParse(await prefGet('subway.walk') ?? '') ?? 5) * 60;
      r = await buildRide(await widget.specs(), DateTime.now(), walkSecs: w);
    } catch (_) {}
    if (!mounted) return;
    if (r == null) {
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('오늘 열차가 끝났거나 이 구간은 아직 시간표가 없어요')));
      return;
    }
    final ok = await rideStart(r);
    if (!mounted) return;
    setState(() => busy = false);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => RidePage(noNote: canNotify && !ok)));
  }

  @override
  Widget build(BuildContext context) => Material(
        color: kBlue,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: _go,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
            child: Row(children: [
              const Icon(Icons.notifications_active_outlined, size: 21, color: Colors.white),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(busy ? '열차 시간을 맞추는 중…' : '지하철 안내 시작', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.4, height: 1.25)),
                  const Text('지금 역·남은 시간을 알림으로, 내릴 때 진동', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Color(0xE6FFFFFF), letterSpacing: -0.3, height: 1.35)),
                ]),
              ),
              if (busy)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              else
                const Icon(Icons.chevron_right_rounded, size: 22, color: Colors.white),
            ]),
          ),
        ),
      );
}

/// 앱 아래 메뉴 위 한 줄: 안내 중일 때만 (다른 칸을 보다가도 남은 시간이 보임)
class RideMiniBar extends StatelessWidget {
  const RideMiniBar({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([rideNow, rideTick]),
        builder: (context, _) {
          final r = rideNow.value;
          if (r == null) return const SizedBox.shrink();
          final n = r.resolve(rideSec());
          final l = r.legs[n.leg];
          final (a, b) = switch (n.phase) {
            RidePhase.wait => (stn(l.stops.first), n.secs < 0 ? '이어 탈 열차 없음' : l.guess ? '타면 「지금 탔어요」 누르기' : '열차 ${n.secs < 60 ? '곧 출발' : '${leftMin(n.secs)} 뒤'}'),
            RidePhase.ride => ('지금 ${stn(l.stops[n.idx])}', '${stn(l.stops.last)}까지 ${leftMin(n.secs)}'),
            RidePhase.done => ('${stn(r.to)} 도착', '안내를 마칠게요'),
          };
          return Material(
            color: kBlue,
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RidePage())),
              child: SizedBox(
                height: 42,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: kPad),
                  child: Row(children: [
                    const Icon(Icons.directions_subway_outlined, size: 18, color: Colors.white),
                    const SizedBox(width: 8),
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3))),
                    const SizedBox(width: 8),
                    Expanded(child: Text(b, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Colors.white, letterSpacing: -0.3))),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: Colors.white),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

class RidePage extends StatefulWidget {
  final bool noNote; // 알림이 꺼져 있음
  const RidePage({super.key, this.noNote = false});
  @override
  State<RidePage> createState() => _RidePageState();
}

class _RidePageState extends State<RidePage> {
  Ride? _last; // 안내가 끝나 비워져도 마지막 화면은 남겨 둠

  @override
  void initState() {
    super.initState();
    rideRefresh();
  }

  void _say(String t, {Ride? undo}) {
    final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final c = m.showSnackBar(SnackBar(
      content: Text(t),
      duration: const Duration(seconds: 4),
      action: undo == null ? null : SnackBarAction(label: '되돌리기', onPressed: () => rideSet(undo)),
    ));
    // 단추가 달린 알림 줄은 저절로 안 사라져 아래 단추를 가림 → 4초 뒤 닫기
    var shut = false;
    c.closed.then((_) => shut = true);
    Future.delayed(const Duration(seconds: 4), () {
      if (!shut) c.close();
    });
  }

  Future<void> _at(Ride r, int i, int j) async {
    final before = Ride.parse(r.toJsonText());
    await rideAt(i, j);
    if (mounted) _say(j == 0 ? '지금 ${stn(r.legs[i].stops[0])}에서 탄 것으로 맞췄어요' : '지금 ${stn(r.legs[i].stops[j])}으로 맞췄어요', undo: before);
  }

  Future<void> _miss(Ride r, int i) async {
    final before = Ride.parse(r.toJsonText());
    final ok = await rideMiss(i);
    if (mounted) _say(ok ? '다음 열차로 바꿨어요' : '이 뒤로는 열차가 없어요', undo: ok ? before : null);
  }

  Future<void> _earlier(Ride r, int i) async {
    final c = Ride.parse(r.toJsonText())!;
    if (c.earlier(i, rideSec())) {
      await rideSet(c);
    } else {
      _say('앞 열차는 이미 떠났어요');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([rideNow, rideTick]),
        builder: (context, _) {
          final live = rideNow.value;
          if (live != null) _last = live;
          final r = _last;
          return DetailPage(
            title: '지하철 가는 중',
            actions: [
              if (live != null)
                TextButton(
                  onPressed: () async {
                    await rideStop();
                    if (context.mounted) Navigator.maybePop(context);
                  },
                  child: const Text('안내 끝내기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kSub)),
                ),
            ],
            body: r == null
                ? const Center(child: Text('지금 안내 중인 경로가 없어요\n길찾기에서 「지하철 안내 시작」을 눌러 주세요', textAlign: TextAlign.center, style: T.small))
                : _body(r, live == null),
          );
        },
      );

  Widget _body(Ride r, bool over) {
    final now = rideSec();
    final n = r.resolve(now);
    final p = r.picks();
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 24), children: [
          _head(r, n, p, over),
          if (widget.noNote)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('휴대폰 알림이 꺼져 있어 화면을 끄면 안 보여요. 휴대폰 설정 → 앱 → 니즈콕 → 알림을 켜 주세요.', style: TextStyle(fontSize: 12, color: Color(0xFFC2410C), height: 1.4)),
            ),
          const SectionBand(gap: 18),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('지나는 역', style: T.h2),
            const SizedBox(width: 8),
            Expanded(child: Text(over ? '' : '시간이 다르면 지금 역을 눌러 맞추세요', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.small)),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < r.legs.length; i++) ...[
            if (i > 0) _transfer(r, i),
            for (var j = 0; j < r.legs[i].stops.length; j++) _stop(r, n, p, i, j, over),
          ],
          const SizedBox(height: 14),
          const Text('시간표를 이어 셈한 값이에요. 「지금 탔어요」를 누르면 그 시각에 맞추고, 서울 노선은 실시간 도착 정보로도 맞춰요. 급행이나 지연 때는 달라질 수 있으니 안내 방송도 함께 들어 주세요.', style: T.tiny),
        ]),
      ),
      if (!over) _bar(r, n),
    ]);
  }

  // 지금 역(굵게) · 남은 분(가장 크게)
  Widget _head(Ride r, RideNow n, List<int> p, bool over) {
    final l = r.legs[n.leg];
    final col = Color(l.color);
    final fin = n.leg == r.legs.length - 1;
    final String top, main, sub;
    String big = '', unit = '';
    void mins(int s) {
      if (s < 60) {
        big = '곧';
      } else if (s >= 3600) {
        big = '${s ~/ 3600}:${(s % 3600 ~/ 60).toString().padLeft(2, '0')}';
        unit = '시간';
      } else {
        big = '${s ~/ 60}';
        unit = '분';
      }
    }

    switch (n.phase) {
      case RidePhase.wait:
        main = stn(l.stops.first);
        if (n.secs < 0) {
          top = '이어 탈 열차가 없어요';
          sub = '오늘 ${l.line} 열차가 끝났어요';
        } else if (l.guess) {
          top = n.leg > 0 ? '갈아타는 곳' : '타는 곳';
          sub = '열차에 타면 「지금 탔어요」를 눌러 주세요 · ${stn(l.stops.last)}까지 ${n.left}정거장';
        } else {
          final t = l.trains[p[n.leg]];
          top = '${n.leg > 0 ? '갈아타는 곳 · ' : ''}${clockOf(r.time(n.leg, p[n.leg], 0))} 열차 출발까지';
          sub = '${t.end}행 · ${stn(l.stops.last)}까지 ${n.left}정거장${fin ? '' : ' 가서 갈아타요'}';
          mins(n.secs);
        }
      case RidePhase.ride:
        top = n.left <= 1 ? (fin ? '다음 역에서 내려요' : '다음 역에서 갈아타요') : '지금';
        main = stn(l.stops[n.idx]);
        sub = '다음 ${stn(l.stops[n.idx + 1])} · ${stn(l.stops.last)}까지 ${n.left}정거장${fin ? '' : ' (갈아타기)'}';
        mins(n.secs);
        unit = n.secs < 60 ? '도착' : '$unit 남음';
      case RidePhase.done:
        top = over ? '안내를 마쳤어요' : '도착했어요';
        main = stn(r.to);
        sub = '조심히 가세요';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(20)),
          child: Text(l.line, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.2)),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(top, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kSub, letterSpacing: -0.3))),
      ]),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.bottomLeft, child: Text(main, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.15, color: kInk)))),
        if (big.isNotEmpty) ...[
          const SizedBox(width: 12),
          Text(big, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w300, letterSpacing: -2, height: 1, color: kBlue)),
          if (unit.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 3, bottom: 4), child: Text(unit, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kBlue))),
        ],
      ]),
      const SizedBox(height: 6),
      Text(sub, style: const TextStyle(fontSize: 13.5, color: kInk, letterSpacing: -0.3, height: 1.4)),
      if (n.phase != RidePhase.done && n.arrive > 0)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text('${stn(r.to)} ${clockOf(n.arrive)} 도착 예정 · ${r.legs.any((l) => l.guess) ? '어림' : r.conf > 0 ? '탄 시각 기준' : '시간표 기준'}', style: T.small),
        ),
    ]);
  }

  Widget _transfer(Ride r, int i) => Padding(
        padding: const EdgeInsets.fromLTRB(46, 8, 0, 8),
        child: Text('${r.legs[i].line} 갈아타기', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.3)),
      );

  // 역 한 줄: 시각 · 노선 색 줄(지난 곳은 흐림) · 역 이름. 지금 자리에 열차 그림
  Widget _stop(Ride r, RideNow n, List<int> p, int i, int j, bool over) {
    final l = r.legs[i];
    final col = Color(l.color);
    final here = n.phase != RidePhase.done && n.leg == i && n.idx == j;
    final past = n.phase == RidePhase.done || i < n.leg || (i == n.leg && n.phase == RidePhase.ride && j < n.idx);
    final edge = j == 0 || j == l.last;
    final t = i < p.length && i >= r.from ? clockOf(r.time(i, p[i], j)) : '';
    return InkWell(
      onTap: over ? null : () => _at(r, i, j),
      child: SizedBox(
        height: edge ? 42 : 34,
        child: Row(children: [
          SizedBox(width: 38, child: Text(t, style: TextStyle(fontSize: 11.5, color: past ? kMute : kSub, fontFeatures: const [FontFeature.tabularFigures()]))),
          SizedBox(
            width: 26,
            child: Stack(alignment: Alignment.center, children: [
              Column(children: [
                Expanded(child: Container(width: 4, color: j == 0 ? Colors.transparent : col.withValues(alpha: past || here ? 0.28 : 1))),
                Expanded(child: Container(width: 4, color: j == l.last ? Colors.transparent : col.withValues(alpha: past ? 0.28 : 1))),
              ]),
              if (here)
                Container(width: 24, height: 24, decoration: const BoxDecoration(color: kBlue, shape: BoxShape.circle), child: const Icon(Icons.directions_subway_rounded, size: 15, color: Colors.white))
              else
                Container(width: edge ? 13 : 8, height: edge ? 13 : 8, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: past ? const Color(0xFFC9CED6) : col, width: edge ? 3 : 1.5))),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${stn(l.stops[j])}${j == 0 ? ' 타기' : (j == l.last ? ' 내리기' : '')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: here || edge ? 15 : 13, fontWeight: here || edge ? FontWeight.w800 : FontWeight.w400, color: past ? kMute : kInk, letterSpacing: -0.3),
            ),
          ),
          if (here) Text(n.phase == RidePhase.wait ? '기다리는 중' : '지금 여기', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: kBlue)),
        ]),
      ),
    );
  }

  // 엄지가 닿는 맨 아래: 기다릴 땐 「지금 탔어요」, 가는 중엔 놓쳤을 때만
  Widget _bar(Ride r, RideNow n) {
    final i = n.leg;
    final wait = n.phase == RidePhase.wait && n.secs >= 0;
    final missed = n.phase == RidePhase.ride && n.idx <= 1;
    if (!wait && !missed) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.fromLTRB(kPad, 10, kPad, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kLine))),
      child: Row(children: [
        if (wait) ...[
          if (!r.legs[i].guess) ...[
          SizedBox(width: 76, child: Btn('앞 열차', h: 48, onTap: () => _earlier(r, i))),
          const SizedBox(width: 8),
          SizedBox(width: 84, child: Btn('다음 열차', h: 48, onTap: () => _miss(r, i))),
          const SizedBox(width: 8),
          ],
          Expanded(child: Btn('지금 탔어요', h: 48, primary: true, onTap: () => _at(r, i, 0))),
        ] else
          Expanded(child: Btn('아직 못 탔어요 · 다음 열차로', h: 46, onTap: () => _miss(r, i))),
      ]),
    );
  }
}
