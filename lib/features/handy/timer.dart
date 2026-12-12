// 편의 도구 6번 — 타이머 · 스톱워치 (12-13 대표님)
// 화면을 나가도 계속 돈다(앱이 켜져 있는 동안). 타이머가 끝나면 진동·소리, 앱이 뒤에 있으면 알림.
// 참고 앱보다 낫게: 자주 쓰는 시간 한 번에(1·3·5·10·15·30분), 남은 시간 고리, 스톱워치 구간 기록(가장 빠른·느린 구간 표시),
// 앱을 닫아도 정확히 울려야 하면 「휴대폰 시계로 맞추기」(안드로이드 시계 앱 타이머).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/box_tabs.dart';
import '../../core/notify.dart';
import '../../core/theme.dart';

const _noteId = 93013;

String _mmss(int sec) {
  final h = sec ~/ 3600, m = sec % 3600 ~/ 60, s = sec % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String _watch(Duration d) {
  final cs = d.inMilliseconds ~/ 10 % 100, s = d.inSeconds % 60, m = d.inMinutes % 60, h = d.inHours;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${h > 0 ? '$h:' : ''}${two(m)}:${two(s)}.${two(cs)}';
}

/// 화면을 나가도 이어지게 바깥에 둠
class _Clock extends ChangeNotifier {
  // 타이머
  int setSec = 0; // 맞춘 시간
  DateTime? endAt; // 도는 중이면 끝나는 때
  int? pausedLeft; // 멈춰 둔 남은 초
  bool ringing = false;
  Timer? _end, _tick, _ring;

  // 스톱워치
  DateTime? swStart;
  Duration swAcc = Duration.zero;
  final laps = <Duration>[]; // 구간마다 걸린 시간

  int get left {
    if (endAt != null) return math.max(0, (endAt!.difference(DateTime.now()).inMilliseconds / 1000).ceil());
    return pausedLeft ?? setSec;
  }

  bool get running => endAt != null;
  bool get swRunning => swStart != null;
  Duration get swNow => swAcc + (swStart == null ? Duration.zero : DateTime.now().difference(swStart!));

  void _ticker() {
    _tick?.cancel();
    if (running || swRunning || ringing) {
      _tick = Timer.periodic(Duration(milliseconds: swRunning ? 47 : 250), (_) => notifyListeners());
    }
  }

  void add(int s) {
    if (running) return;
    pausedLeft = null;
    setSec = (setSec + s).clamp(0, 99 * 3600);
    notifyListeners();
  }

  void setTo(int s) {
    if (running) return;
    pausedLeft = null;
    setSec = s;
    notifyListeners();
  }

  void start() {
    final l = left;
    if (l <= 0) return;
    endAt = DateTime.now().add(Duration(seconds: l));
    pausedLeft = null;
    _end?.cancel();
    _end = Timer(Duration(seconds: l), _done);
    askNotePermission().then((_) => scheduleNote(_noteId, endAt!, '타이머가 끝났어요', '${_mmss(setSec)} 맞춘 타이머 — 니즈콕'));
    _ticker();
    notifyListeners();
  }

  void pause() {
    if (!running) return;
    pausedLeft = left;
    endAt = null;
    _end?.cancel();
    cancelNote(_noteId);
    _ticker();
    notifyListeners();
  }

  void reset() {
    endAt = null;
    pausedLeft = null;
    _end?.cancel();
    cancelNote(_noteId);
    stopRing();
  }

  void _done() {
    endAt = null;
    pausedLeft = 0;
    ringing = true;
    var n = 0;
    _ring?.cancel();
    void buzz() {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    }

    buzz();
    _ring = Timer.periodic(const Duration(milliseconds: 1200), (t) {
      if (++n >= 25) return stopRing(); // 30초쯤 울리고 멈춤
      buzz();
    });
    _ticker();
    notifyListeners();
  }

  void stopRing() {
    _ring?.cancel();
    ringing = false;
    if (pausedLeft == 0) pausedLeft = null;
    _ticker();
    notifyListeners();
  }

  // 스톱워치
  void swToggle() {
    if (swRunning) {
      swAcc = swNow;
      swStart = null;
    } else {
      swStart = DateTime.now();
    }
    _ticker();
    notifyListeners();
  }

  void lap() {
    if (!swRunning) return;
    final total = swNow;
    final before = laps.fold(Duration.zero, (a, b) => a + b);
    laps.insert(0, total - before);
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void swReset() {
    swStart = null;
    swAcc = Duration.zero;
    laps.clear();
    _ticker();
    notifyListeners();
  }
}

final _clock = _Clock();

class TimerPage extends StatefulWidget {
  const TimerPage({super.key});
  @override
  State<TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<TimerPage> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    if (_clock.swRunning && !_clock.running) tab = 1;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _clock,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 30), children: [
          BoxTabs(
            labels: [_clock.running ? '타이머 ●' : '타이머', _clock.swRunning ? '스톱워치 ●' : '스톱워치'],
            on: tab,
            height: 40,
            fontSize: 13.5,
            onTap: (i) => setState(() => tab = i),
          ),
          const SizedBox(height: 18),
          if (tab == 0) _timer() else _stopwatch(),
        ]),
      );

  // ---------------- 타이머 ----------------
  Widget _timer() {
    final c = _clock;
    final left = c.left;
    final frac = c.setSec == 0 ? 0.0 : left / c.setSec;
    final idle = !c.running && c.pausedLeft == null && !c.ringing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 230,
        child: CustomPaint(
          painter: _Ring(c.ringing ? 0 : frac, c.ringing),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(c.ringing ? '끝!' : _mmss(left), style: TextStyle(fontSize: 50, fontWeight: FontWeight.w800, letterSpacing: -1.5, color: c.ringing ? kBlue : kInk, fontFeatures: const [FontFeature.tabularFigures()])),
              if (!idle && !c.ringing) Text(c.running ? '${_end()} 에 끝나요' : '멈춤', style: const TextStyle(fontSize: 12, color: kMute)),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (c.ringing)
        _big('알림 끄기', c.stopRing)
      else ...[
        if (idle) ...[
          // 자주 쓰는 시간
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final m in const [1, 3, 5, 10, 15, 30])
              _pill('$m분', c.setSec == m * 60, () => c.setTo(m * 60)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            for (final (t, s) in const [('+10초', 10), ('+30초', 30), ('+1분', 60), ('+5분', 300)]) ...[
              Expanded(child: _ghost(t, () => c.add(s))),
              if (t != '+5분') const SizedBox(width: 8),
            ],
          ]),
          const SizedBox(height: 14),
        ],
        Row(children: [
          Expanded(child: _big(c.running ? '일시정지' : (c.pausedLeft != null ? '계속' : '시작'), c.running ? c.pause : (left > 0 ? c.start : null))),
          const SizedBox(width: 10),
          SizedBox(width: 96, child: _ghost('초기화', () {
            c.reset();
            c.setTo(0);
          }, h: 52)),
        ]),
        if (idle && c.setSec > 0) ...[
          const SizedBox(height: 14),
          Center(
            child: TextButton(
              onPressed: () async {
                final ok = await setPhoneTimer(c.setSec, '니즈콕 타이머');
                if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('이 기기에서는 시계 앱으로 넘길 수 없어요'), duration: Duration(seconds: 2)));
              },
              child: const Text('앱을 닫아도 꼭 울려야 하면 → 휴대폰 시계 타이머로 맞추기', style: TextStyle(fontSize: 12, color: kSub, decoration: TextDecoration.underline, decorationColor: kMute)),
            ),
          ),
        ],
      ],
    ]);
  }

  String _end() {
    final e = _clock.endAt!;
    final h = e.hour, m = e.minute.toString().padLeft(2, '0');
    return '${h < 12 ? '오전' : '오후'} ${h % 12 == 0 ? 12 : h % 12}:$m';
  }

  // ---------------- 스톱워치 ----------------
  Widget _stopwatch() {
    final c = _clock;
    final ls = c.laps;
    Duration? best, worst;
    if (ls.length >= 2) {
      best = ls.reduce((a, b) => a < b ? a : b);
      worst = ls.reduce((a, b) => a > b ? a : b);
    }
    final started = c.swRunning || c.swAcc > Duration.zero;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 26),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(_watch(c.swNow), style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w800, letterSpacing: -1.5, fontFeatures: [FontFeature.tabularFigures()])),
      ),
      const SizedBox(height: 30),
      Row(children: [
        Expanded(child: _big(c.swRunning ? '정지' : (started ? '계속' : '시작'), c.swToggle, dark: c.swRunning)),
        const SizedBox(width: 10),
        SizedBox(width: 96, child: _ghost(c.swRunning ? '구간' : '초기화', c.swRunning ? c.lap : (started ? c.swReset : null), h: 52)),
      ]),
      if (ls.isNotEmpty) ...[
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
          child: Column(children: [
            for (final (i, d) in ls.indexed) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: kLine, indent: 14, endIndent: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  SizedBox(width: 56, child: Text('구간 ${ls.length - i}', style: const TextStyle(fontSize: 12.5, color: kSub))),
                  if (d == best || d == worst)
                    Text(d == best ? '가장 빠름' : '가장 느림', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: d == best ? kBlue : const Color(0xFFD9822B))),
                  const Spacer(),
                  Text(_watch(d), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(width: 14),
                  Text(_watch(ls.sublist(i).fold(Duration.zero, (a, b) => a + b)), style: const TextStyle(fontSize: 12, color: kMute, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
              ),
            ],
          ]),
        ),
      ],
    ]);
  }

  // ---------------- 단추 ----------------
  Widget _big(String t, VoidCallback? f, {bool dark = false}) => SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: f,
          style: FilledButton.styleFrom(backgroundColor: dark ? kInk : kBlue, disabledBackgroundColor: const Color(0xFFDCE7E1), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius))),
          child: Text(t, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
      );

  Widget _ghost(String t, VoidCallback? f, {double h = 42}) => SizedBox(
        height: h,
        child: OutlinedButton(
          onPressed: f,
          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius))),
          child: Text(t, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: f == null ? kMute : kInk)),
        ),
      );

  Widget _pill(String t, bool on, VoidCallback f) => Material(
        color: on ? kBlue : const Color(0xFFF3F5F4),
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : kInk)),
          ),
        ),
      );
}

class _Ring extends CustomPainter {
  final double f;
  final bool ring;
  _Ring(this.f, this.ring);
  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 8;
    final o = s.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = ring ? kBlue : const Color(0xFFEDF0EE);
    c.drawCircle(o, r, p);
    if (f > 0 && !ring) {
      c.drawArc(Rect.fromCircle(center: o, radius: r), -math.pi / 2, math.pi * 2 * f, false, p..color = kBlue);
    }
  }

  @override
  bool shouldRepaint(_Ring o) => o.f != f || o.ring != ring;
}
