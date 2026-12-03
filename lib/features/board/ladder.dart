// 사다리 타기 (재미코너) — 대표님 12-03: 선만 있는 성의 없는 화면 말고, 배경이 있고 재미있게, 사다리도 더 복잡하게
// - 배경: 하늘·해·떠가는 구름·새·언덕·꽃 (그림 파일 없이 값으로 그림)
// - 참가자: 입체 동물 얼굴(assets/art/av_*.png) 2~8명, 얼굴·이름 바꿈
// - 사다리: 기둥은 줄무늬 사탕 막대(위에 구슬), 가로대는 나무판 — 높이가 제각각이고 비스듬한 미끄럼판도 섞임
// - 가운데는 구름으로 가려 두었다가 첫 출발 때 걷힘. 얼굴이 길을 따라 내려가며 자기 색 빛줄기, 도착하면 팻말이 통 튀고 꽃가루
// - 이 휴대폰 안에서만 (서버·저장 없음)
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';

const _avNames = ['곰돌이', '토끼', '고양이', '강아지', '식빵', '개구리', '병아리', '판다', '찹쌀떡', '여우', '새싹', '펭귄', '햄스터', '코알라', '사과', '사자'];
const _avColors = [
  Color(0xFFB07A4F), Color(0xFFF07AA0), Color(0xFFF08A3A), Color(0xFFD99A3A), Color(0xFFD9A040), Color(0xFF3FB04A), Color(0xFFE8B400), Color(0xFF4A5468),
  Color(0xFFEC6FA0), Color(0xFFEF7A32), Color(0xFF4FA83A), Color(0xFF2F4A8A), Color(0xFF8A90A0), Color(0xFF7A8898), Color(0xFFE53935), Color(0xFFDB9A2B),
];
const _poleColors = [Color(0xFFFF8FA3), Color(0xFFFFC24B), Color(0xFF5ED39A), Color(0xFF5AB2F2), Color(0xFFB38CF5), Color(0xFFFF9F6B), Color(0xFF4FD1C5), Color(0xFFF77FCB)];

String _av(int i) => 'assets/art/av_${i.toString().padLeft(2, '0')}.png';
bool _isWin(String s) => !(s.contains('꽝') || s.contains('통과') || s.contains('얻어'));

class LadderPage extends StatelessWidget {
  const LadderPage({super.key});
  @override
  Widget build(BuildContext context) => const DetailPage(title: '사다리 타기', body: LadderGame());
}

class LadderGame extends StatefulWidget {
  const LadderGame({super.key});
  @override
  State<LadderGame> createState() => _LadderGameState();
}

class _LadderGameState extends State<LadderGame> with SingleTickerProviderStateMixin {
  final rnd = math.Random();
  int n = 4;
  late List<int> av = (List<int>.generate(16, (i) => i)..shuffle(rnd)).take(8).toList();
  late List<String> names = [for (final a in av) _avNames[a]];
  List<String> prizes = ['당첨', for (var i = 1; i < 8; i++) '꽝'];
  bool playing = false;
  late final AnimationController idle = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    idle.dispose();
    super.dispose();
  }

  void _preset(String kind) => setState(() {
        if (kind == 'one') prizes = ['당첨', for (var i = 1; i < 8; i++) '꽝'];
        if (kind == 'coffee') prizes = ['커피 쏘기', for (var i = 1; i < 8; i++) '얻어 마시기'];
        if (kind == 'half') prizes = [for (var i = 0; i < 8; i++) i.isEven ? '당첨' : '통과'];
        if (kind == 'order') prizes = [for (var i = 0; i < 8; i++) '${i + 1}등'];
      });

  Future<String?> _ask(String title, String init) {
    final c = TextEditingController(text: init);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(controller: c, autofocus: true, maxLength: 8, decoration: const InputDecoration(counterText: ''), onSubmitted: (v) => Navigator.pop(ctx, v.trim())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: kSub))),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('확인', style: TextStyle(color: kBlue, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (playing) {
      return _Board(n: n, av: av.take(n).toList(), names: names.take(n).toList(), prizes: prizes.take(n).toList(), onSetup: () => setState(() => playing = false));
    }
    // ── 준비 화면: 위는 언덕 위에 선 참가자들, 아래는 정하기
    return ListView(padding: EdgeInsets.zero, children: [
      SizedBox(
        height: 232,
        child: AnimatedBuilder(
          animation: idle,
          builder: (context, _) => Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _Scene(t: idle.value, hill: 0.70))),
            const Positioned(
              left: kPad,
              top: 18,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: '누가 ', style: TextStyle(fontWeight: FontWeight.w300)),
                  TextSpan(text: '당첨될까?', style: TextStyle(fontWeight: FontWeight.w800)),
                ]), style: TextStyle(fontSize: 23, letterSpacing: -0.8, color: kInk, height: 1.15)),
                SizedBox(height: 4),
                Text('얼굴을 누르면 다른 친구로 바뀌어요', style: TextStyle(fontSize: 12, color: Color(0xFF4F6A7A))),
              ]),
            ),
            // 언덕 위 참가자 (통통 뜀)
            Positioned(
              left: 8,
              right: 8,
              bottom: 22,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        var next = (av[i] + 1) % 16;
                        while (av.take(n).contains(next)) {
                          next = (next + 1) % 16;
                        }
                        if (names[i] == _avNames[av[i]]) names[i] = _avNames[next];
                        av[i] = next;
                        HapticFeedback.selectionClick();
                      }),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Transform.translate(
                          offset: Offset(0, -5 * math.sin(idle.value * 2 * math.pi * 6 + i * 1.1).abs()),
                          child: Image.asset(_av(av[i]), width: math.min(58.0, 330.0 / n), height: math.min(58.0, 330.0 / n)),
                        ),
                        Container(width: 26, height: 4, decoration: BoxDecoration(color: const Color(0x2A1E5A1E), borderRadius: BorderRadius.circular(4))),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const MixTitle('몇 명', '이 하나요?', size: 15),
            const Spacer(),
            _Step(icon: Icons.remove_rounded, onTap: n > 2 ? () => setState(() => n--) : null),
            SizedBox(width: 46, child: Text('$n명', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk))),
            _Step(icon: Icons.add_rounded, onTap: n < 8 ? () => setState(() => n++) : null),
          ]),
          const SizedBox(height: 18),
          const MixTitle('이름', '눌러서 고쳐요', size: 13.5),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var i = 0; i < n; i++)
              InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () async {
                  final v = await _ask('이름', names[i]);
                  if (v != null && v.isNotEmpty) setState(() => names[i] = v);
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Image.asset(_av(av[i]), width: 24, height: 24),
                    const SizedBox(width: 5),
                    Text(names[i], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 20),
          const MixTitle('결과', '눌러서 고쳐요 · 자리는 섞여요', size: 13.5),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (k, label) in const [('one', '당첨 하나'), ('coffee', '커피 내기'), ('half', '반반'), ('order', '등수 정하기')])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () => _preset(k),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: kSoft, borderRadius: BorderRadius.circular(15)),
                      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kBlue)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < n; i++)
              GestureDetector(
                onTap: () async {
                  final v = await _ask('결과 ${i + 1}', prizes[i]);
                  if (v != null && v.isNotEmpty) setState(() => prizes[i] = v);
                },
                child: _Sign(text: prizes[i], win: _isWin(prizes[i]), stake: false),
              ),
          ]),
          const SizedBox(height: 28),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() => playing = true);
              },
              style: ElevatedButton.styleFrom(backgroundColor: kBlue, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius))),
              child: const Text('사다리 만들기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Step extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _Step({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(border: Border.all(color: kCardLine), borderRadius: BorderRadius.circular(5)),
          child: Icon(icon, size: 18, color: onTap == null ? kLine : kInk),
        ),
      );
}

/// 결과 팻말 (당첨은 금빛). stake 면 아래에 나무 말뚝
class _Sign extends StatelessWidget {
  final String text;
  final bool win, stake, small;
  const _Sign({required this.text, required this.win, this.stake = true, this.small = false});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: small ? 5 : 12, vertical: small ? 5 : 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: win ? const [Color(0xFFFFE680), Color(0xFFFFB531)] : const [Color(0xFFFFFDF7), Color(0xFFF1E6D2)]),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: win ? const Color(0xFFE09A12) : const Color(0xFFD9C6A3)),
            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 5, offset: Offset(0, 1))],
          ),
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: small ? 11 : 13, fontWeight: FontWeight.w800, color: win ? const Color(0xFF7A4600) : const Color(0xFF8A7556), letterSpacing: -0.3)),
        ),
        if (stake) Container(width: 5, height: 12, decoration: const BoxDecoration(color: Color(0xFFB98552), borderRadius: BorderRadius.vertical(bottom: Radius.circular(2)))),
      ]);
}

// ── 가로대: 기둥 g 의 y1 과 기둥 g+1 의 y2 를 잇는 나무판 (y 는 0~1, 다르면 비스듬한 미끄럼판)
class _Rung {
  final int g;
  final double y1, y2;
  const _Rung(this.g, this.y1, this.y2);
  double get lo => math.min(y1, y2);
  double get hi => math.max(y1, y2);
}

class _Board extends StatefulWidget {
  final int n;
  final List<int> av;
  final List<String> names, prizes;
  final VoidCallback onSetup;
  const _Board({required this.n, required this.av, required this.names, required this.prizes, required this.onSetup});
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> with TickerProviderStateMixin {
  final rnd = math.Random();
  late List<_Rung> rungs;
  late List<int> slot; // 결과 자리 (섞음)
  final Map<int, int> done = {}; // 참가자 → 도착한 기둥
  int? running;
  bool revealed = false, autoAll = false;
  String? last;
  late final AnimationController run = AnimationController(vsync: this);
  late final AnimationController cloud = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController party = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController idle = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  int partyCol = -1;

  @override
  void initState() {
    super.initState();
    _make();
  }

  @override
  void dispose() {
    run.dispose();
    cloud.dispose();
    party.dispose();
    idle.dispose();
    reveal.dispose();
    super.dispose();
  }

  void _make() {
    final n = widget.n;
    for (var tries = 0; tries < 30; tries++) {
      rungs = [];
      final want = [for (var g = 0; g < n - 1; g++) (n <= 3 ? 8 : n <= 5 ? 7 : 6) + rnd.nextInt(3)];
      for (var round = 0; round < 400; round++) {
        final g = rnd.nextInt(n - 1);
        if (rungs.where((r) => r.g == g).length >= want[g]) continue;
        final y1 = 0.05 + rnd.nextDouble() * 0.9;
        final tilt = rnd.nextDouble() < 0.35 ? (rnd.nextBool() ? 1 : -1) * (0.05 + rnd.nextDouble() * 0.07) : 0.0;
        final y2 = (y1 + tilt).clamp(0.04, 0.96);
        final nr = _Rung(g, y1, y2);
        // 같은 기둥을 쓰는 가로대끼리 높이 폭이 겹치면 안 됨 (길이 꼬이지 않게)
        final ok = rungs.every((r) => (r.g - g).abs() > 1 || (r.hi + 0.05 < nr.lo || nr.hi + 0.05 < r.lo));
        if (ok) rungs.add(nr);
      }
      final ends = [for (var i = 0; i < n; i++) _walk(i).$2];
      final enough = List.generate(n - 1, (g) => rungs.where((r) => r.g == g).length >= 3).every((e) => e);
      if (ends.toSet().length == n && enough) break;
    }
    slot = List<int>.generate(n, (i) => i)..shuffle(rnd);
    done.clear();
    running = null;
    revealed = false;
    autoAll = false;
    last = null;
    cloud.value = 0;
    reveal.value = 0;
  }

  /// 길: (기둥, 높이 0~1) 점들과 도착 기둥
  (List<(int, double)>, int) _walk(int start) => _walkR(start).$1;

  /// 길 + 지나가는 가로대 순서
  ((List<(int, double)>, int), List<int>) _walkR(int start) {
    var c = start;
    var y = -1.0;
    final pts = <(int, double)>[(c, 0)];
    final order = <int>[];
    for (var guard = 0; guard < 200; guard++) {
      _Rung? best;
      double by = 2;
      bool left = false;
      for (final r in rungs) {
        if (r.g == c && r.y1 > y && r.y1 < by) {
          best = r;
          by = r.y1;
          left = false;
        } else if (r.g == c - 1 && r.y2 > y && r.y2 < by) {
          best = r;
          by = r.y2;
          left = true;
        }
      }
      if (best == null) break;
      order.add(rungs.indexOf(best));
      pts.add((c, by));
      if (left) {
        c = best.g;
        y = best.y1;
      } else {
        c = best.g + 1;
        y = best.y2;
      }
      pts.add((c, y));
    }
    pts.add((c, 1));
    return ((pts, c), order);
  }

  /// 가로대마다 보이는 정도 (0~1): 친구가 지나간 가로대만 하나씩 나타남 — 처음부터 다 보이면 눈으로 따라가 한 번에 끝나 버림 (대표님 12-03)
  Map<int, double> _seen() {
    final m = <int, double>{};
    if (reveal.value > 0) {
      for (var k = 0; k < rungs.length; k++) {
        m[k] = reveal.value;
      }
    }
    for (final i in [...done.keys, if (running != null) running!]) {
      final ((pts, _), order) = _walkR(i);
      if (i != running) {
        for (final k in order) {
          m[k] = 1;
        }
        continue;
      }
      final px = _px(pts);
      final cum = <double>[0];
      for (var k = 1; k < px.length; k++) {
        cum.add(cum.last + (px[k] - px[k - 1]).distance);
      }
      final gone = cum.last * Curves.easeInOutSine.transform(run.value);
      for (var j = 0; j < order.length; j++) {
        final at = cum[1 + 2 * j];
        final v = ((gone - (at - 46)) / 36).clamp(0.0, 1.0);
        m[order[j]] = math.max(m[order[j]] ?? 0, v);
      }
    }
    return m;
  }

  // 판 위 좌표
  double _left = 0, _gapW = 0, _top = 0, _bottom = 0;
  double _x(int c) => _left + c * _gapW;
  double _y(double t) => _top + t * (_bottom - _top);
  List<Offset> _px(List<(int, double)> pts) => [for (final (c, t) in pts) Offset(_x(c), _y(t))];

  Future<void> _go(int i) async {
    if (running != null || done.containsKey(i)) return;
    HapticFeedback.selectionClick();
    if (!revealed) {
      revealed = true;
      cloud.forward();
    }
    final (pts, end) = _walk(i);
    final px = _px(pts);
    var len = 0.0;
    for (var k = 1; k < px.length; k++) {
      len += (px[k] - px[k - 1]).distance;
    }
    setState(() {
      running = i;
      last = null;
    });
    run.duration = Duration(milliseconds: (len * 3.2).clamp(1800, 4200).round());
    await run.forward(from: 0);
    if (!mounted) return;
    final prize = widget.prizes[slot[end]];
    _isWin(prize) ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
    partyCol = end;
    party.forward(from: 0);
    setState(() {
      done[i] = end;
      running = null;
      last = '${widget.names[i]} → $prize';
    });
    if (done.length == widget.n) reveal.forward(from: 0);
    if (autoAll) {
      final next = [for (var k = 0; k < widget.n; k++) if (!done.containsKey(k)) k];
      if (next.isEmpty) {
        autoAll = false;
      } else {
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted && autoAll) _go(next.first);
      }
    }
  }

  Offset _along(List<Offset> pts, double t) {
    var len = 0.0;
    for (var k = 1; k < pts.length; k++) {
      len += (pts[k] - pts[k - 1]).distance;
    }
    var want = len * t;
    for (var k = 1; k < pts.length; k++) {
      final d = (pts[k] - pts[k - 1]).distance;
      if (want <= d) return Offset.lerp(pts[k - 1], pts[k], d == 0 ? 0 : want / d)!;
      want -= d;
    }
    return pts.last;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final allDone = done.length == n;
    return Column(children: [
      Expanded(
        child: LayoutBuilder(builder: (ctx, box) {
          final w = box.maxWidth;
          final h = box.maxHeight;
          final side = math.max(30.0, w / n / 2);
          _left = side;
          _gapW = (w - side * 2) / (n - 1);
          _top = 104;
          _bottom = h - 74;
          final face = math.min(52.0, math.max(34.0, _gapW * 0.8));
          return AnimatedBuilder(
            animation: Listenable.merge([run, cloud, party, idle, reveal]),
            builder: (context, _) {
              final trails = <int, (List<Offset>, Color, double)>{
                for (final i in [...done.keys, if (running != null) running!]) i: (_px(_walk(i).$1), _avColors[widget.av[i]], i == running ? Curves.easeInOutSine.transform(run.value) : 1.0),
              };
              return Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
                Positioned.fill(child: CustomPaint(painter: _Scene(t: idle.value, hill: (_bottom + 6) / h))),
                Positioned.fill(child: CustomPaint(painter: _LadderPaint(n: n, x: _x, y: _y, top: _top, bottom: _bottom, rungs: rungs, seen: _seen(), trails: trails))),
                // 가운데 구름 (첫 출발 때 위로 흩어짐)
                if (cloud.value < 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: _top + 20,
                    bottom: h - _bottom + 22,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (1 - cloud.value).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, -40 * Curves.easeIn.transform(cloud.value)),
                          child: Transform.scale(
                            scale: 1 + 0.15 * cloud.value,
                            child: CustomPaint(
                              painter: _CloudBank(t: idle.value),
                              child: const Center(
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  Text.rich(TextSpan(children: [
                                    TextSpan(text: '위의 친구를 ', style: TextStyle(fontWeight: FontWeight.w300)),
                                    TextSpan(text: '눌러 출발!', style: TextStyle(fontWeight: FontWeight.w800)),
                                  ]), style: TextStyle(fontSize: 17, color: kInk, letterSpacing: -0.5)),
                                  SizedBox(height: 4),
                                  Text('나무판은 친구가 지나갈 때만 나타나요', style: TextStyle(fontSize: 12, color: kSub)),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // 결과 팻말 (언덕에 꽂힘)
                for (var c = 0; c < n; c++)
                  Builder(builder: (context) {
                    final who = [for (final e in done.entries) if (e.value == c) e.key].firstOrNull;
                    final prize = widget.prizes[slot[c]];
                    final pop = (c == partyCol && party.isAnimating) ? Curves.elasticOut.transform(party.value.clamp(0.0, 1.0)) : 1.0;
                    return Positioned(
                      left: _x(c) - _gapW * 0.48,
                      width: _gapW * 0.96,
                      top: _bottom + 8,
                      child: Transform.scale(
                        scale: who == null ? 1 : 0.85 + 0.2 * pop,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _Sign(text: prize, win: _isWin(prize), small: _gapW < 66),
                          const SizedBox(height: 2),
                          Text(who == null ? ' ' : widget.names[who], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: who == null ? kMute : _avColors[widget.av[who]])),
                        ]),
                      ),
                    );
                  }),
                // 이름표 (맨 위)
                for (var i = 0; i < n; i++)
                  Positioned(
                    left: _x(i) - _gapW / 2 + 2,
                    width: _gapW - 4,
                    top: 8,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.88), borderRadius: BorderRadius.circular(9)),
                        child: Text(widget.names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: done.containsKey(i) ? kMute : kInk)),
                      ),
                    ),
                  ),
                // 참가자 얼굴
                for (var i = 0; i < n; i++)
                  Builder(builder: (context) {
                    final moving = running == i;
                    final finished = done.containsKey(i);
                    Offset pos;
                    double size;
                    double tilt = 0;
                    if (moving) {
                      final pts = trails[i]!.$1;
                      final t = Curves.easeInOutSine.transform(run.value);
                      pos = _along(pts, t);
                      final ahead = _along(pts, math.min(1, t + 0.01));
                      tilt = ((ahead.dx - pos.dx) / 30).clamp(-0.35, 0.35);
                      size = face * 0.86;
                    } else if (finished) {
                      return const Positioned(left: 0, top: 0, child: SizedBox.shrink()); // 도착하면 팻말 아래 이름으로 (Positioned 로 둬야 판 크기가 0으로 줄지 않음 — 12-03 백지 오류)
                    } else {
                      final hop = running == null ? -4 * math.sin(idle.value * 2 * math.pi * 7 + i * 1.3).abs() : 0.0;
                      pos = Offset(_x(i), _top - face / 2 - 4 + hop);
                      size = face;
                    }
                    return Positioned(
                      left: pos.dx - size / 2,
                      top: pos.dy - size / 2,
                      width: size,
                      height: size,
                      child: GestureDetector(
                        onTap: () => _go(i),
                        child: Transform.rotate(
                          angle: tilt,
                          child: DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: _avColors[widget.av[i]].withValues(alpha: moving ? 0.5 : 0.15), blurRadius: moving ? 18 : 6)]),
                            child: Image.asset(_av(widget.av[i])),
                          ),
                        ),
                      ),
                    );
                  }),
                // 꽃가루
                if (party.isAnimating && partyCol >= 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _Confetti(at: Offset(_x(partyCol), _bottom + 14), t: party.value, big: _isWin(widget.prizes[slot[partyCol]]), seed: partyCol * 31 + done.length)),
                    ),
                  ),
              ]);
            },
          );
        }),
      ),
      // 아래: 방금 결과 + 단추
      Container(
        padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 14),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kLine))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 22,
            child: Center(
              child: Text(
                running != null ? '${widget.names[running!]} 내려가는 중…' : (allDone ? '모두 나왔어요 · 새 사다리로 한 판 더!' : (last ?? '친구를 하나씩 누르거나 「모두 공개」')),
                style: TextStyle(fontSize: 13, fontWeight: last != null && running == null ? FontWeight.w800 : FontWeight.w400, color: last != null && running == null ? kInk : kSub),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Btn('설정', h: 44, onTap: running == null ? widget.onSetup : null)),
            const SizedBox(width: 10),
            Expanded(child: Btn('새 사다리', h: 44, onTap: running == null ? () => setState(_make) : null)),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Btn(allDone ? '다 나왔어요' : '모두 공개', h: 44, primary: true, onTap: (allDone || running != null)
                  ? null
                  : () {
                      autoAll = true;
                      _go([for (var k = 0; k < n; k++) if (!done.containsKey(k)) k].first);
                    }),
            ),
          ]),
        ]),
      ),
    ]);
  }
}

// ── 배경: 하늘·해·구름·새·언덕·꽃 ─────────────────────────────
class _Scene extends CustomPainter {
  final double t; // 0~1 반복 (12초)
  final double hill; // 언덕이 시작되는 높이 (0~1)
  _Scene({required this.t, required this.hill});

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFAEDDFB), Color(0xFFDDF1FD), Color(0xFFF4FAF2)], stops: [0, 0.55, 1]).createShader(Offset.zero & s));
    // 해 (천천히 도는 빛살)
    final sun = Offset(w - 46, 46);
    canvas.drawCircle(sun, 46, Paint()..color = const Color(0x33FFE48A));
    final ray = Paint()
      ..color = const Color(0x66FFD54A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 10; k++) {
      final a = k / 10 * 2 * math.pi + t * 2 * math.pi;
      canvas.drawLine(sun + Offset(math.cos(a), math.sin(a)) * 28, sun + Offset(math.cos(a), math.sin(a)) * 36, ray);
    }
    canvas.drawCircle(sun, 22, Paint()..shader = const RadialGradient(colors: [Color(0xFFFFF2A8), Color(0xFFFFCB3D)]).createShader(Rect.fromCircle(center: sun, radius: 22)));
    // 떠가는 구름
    for (final (y, sc, sp, off) in const [(0.10, 1.0, 1.0, 0.0), (0.24, 0.7, 2.0, 0.45), (0.40, 0.55, 3.0, 0.75)]) {
      final x = ((off + t * sp) % 1.0) * (w + 180) - 90;
      _puff(canvas, Offset(x, h * y), 26 * sc, const Color(0xE6FFFFFF));
    }
    // 새 두 마리
    final bird = Paint()
      ..color = const Color(0x995B7A8C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var b = 0; b < 2; b++) {
      final bx = ((t * 1.5 + b * 0.1) % 1.0) * (w + 60) - 30;
      final by = h * 0.17 + b * 12 + 4 * math.sin(t * 40 + b);
      final flap = 3 + 3 * math.sin(t * 2 * math.pi * 24 + b);
      canvas.drawPath(Path()
        ..moveTo(bx - 7, by - flap)
        ..quadraticBezierTo(bx - 3, by - 1, bx, by)
        ..quadraticBezierTo(bx + 3, by - 1, bx + 7, by - flap), bird);
    }
    // 언덕 두 겹
    final hy = h * hill;
    final back = Path()..moveTo(0, hy - 6);
    for (var x = 0.0; x <= w; x += 8) {
      back.lineTo(x, hy - 6 - 16 * math.sin(x / w * math.pi * 1.6 + 0.6));
    }
    back
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0xFFC9EBBE));
    final front = Path()..moveTo(0, hy + 10);
    for (var x = 0.0; x <= w; x += 8) {
      front.lineTo(x, hy + 10 - 10 * math.sin(x / w * math.pi * 2.3 + 2.2));
    }
    front
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF9EDC8C), Color(0xFF7FCB72)]).createShader(Rect.fromLTRB(0, hy, w, h)));
    // 꽃·풀
    final r = math.Random(7);
    for (var k = 0; k < (w / 26).round(); k++) {
      final fx = r.nextDouble() * w;
      final fy = hy + 18 + r.nextDouble() * (h - hy - 22);
      if (r.nextBool()) {
        final col = [const Color(0xFFFFFFFF), const Color(0xFFFFD84D), const Color(0xFFFF9EB5)][k % 3];
        for (var p = 0; p < 5; p++) {
          final a = p / 5 * 2 * math.pi;
          canvas.drawCircle(Offset(fx + math.cos(a) * 2.6, fy + math.sin(a) * 2.6), 2, Paint()..color = col);
        }
        canvas.drawCircle(Offset(fx, fy), 1.4, Paint()..color = const Color(0xFFF2A516));
      } else {
        final g = Paint()
          ..color = const Color(0xFF5DB15A)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(fx, fy), Offset(fx - 3, fy - 6), g);
        canvas.drawLine(Offset(fx, fy), Offset(fx + 1, fy - 7), g);
        canvas.drawLine(Offset(fx, fy), Offset(fx + 4, fy - 5), g);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Scene o) => o.t != t || o.hill != hill;
}

void _puff(Canvas c, Offset o, double r, Color col) {
  final p = Paint()..color = col;
  c.drawCircle(o + Offset(-r * 1.1, r * 0.25), r * 0.7, p);
  c.drawCircle(o, r, p);
  c.drawCircle(o + Offset(r * 1.05, r * 0.15), r * 0.8, p);
  c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - r * 1.7, o.dy + r * 0.1, o.dx + r * 1.8, o.dy + r * 0.9), Radius.circular(r * 0.4)), p);
}

/// 사다리 가운데를 가리는 뭉게구름
class _CloudBank extends CustomPainter {
  final double t;
  _CloudBank({required this.t});
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Rect.fromLTRB(16, 26, s.width - 16, s.height - 20);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(30)));
    final r = math.Random(3);
    for (var x = rect.left + 14; x < rect.right - 6; x += 30) {
      path.addOval(Rect.fromCircle(center: Offset(x, rect.top + 4 * math.sin(t * 2 * math.pi * 3 + x)), radius: 22 + r.nextDouble() * 14));
      path.addOval(Rect.fromCircle(center: Offset(x + 10, rect.bottom), radius: 18 + r.nextDouble() * 12));
    }
    for (var y = rect.top + 20; y < rect.bottom - 10; y += 34) {
      path.addOval(Rect.fromCircle(center: Offset(rect.left, y), radius: 18 + r.nextDouble() * 8));
      path.addOval(Rect.fromCircle(center: Offset(rect.right, y + 10), radius: 18 + r.nextDouble() * 8));
    }
    canvas.drawPath(path.shift(const Offset(0, 5)), Paint()
      ..color = const Color(0x225A86A8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawPath(path, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFFFF), Color(0xFFF0F6FC)]).createShader(rect.inflate(30)));
  }

  @override
  bool shouldRepaint(covariant _CloudBank o) => o.t != t;
}

// ── 사다리 ─────────────────────────────────────────────
class _LadderPaint extends CustomPainter {
  final int n;
  final double Function(int) x;
  final double Function(double) y;
  final double top, bottom;
  final List<_Rung> rungs;
  final Map<int, double> seen;
  final Map<int, (List<Offset>, Color, double)> trails;
  _LadderPaint({required this.n, required this.x, required this.y, required this.top, required this.bottom, required this.rungs, required this.seen, required this.trails});

  @override
  void paint(Canvas canvas, Size size) {
    // 기둥: 줄무늬 사탕 막대 + 위 구슬 + 아래 풀 덤불
    for (var c = 0; c < n; c++) {
      final col = _poleColors[c % _poleColors.length];
      final r = RRect.fromRectAndRadius(Rect.fromLTRB(x(c) - 5, top, x(c) + 5, bottom + 4), const Radius.circular(5));
      canvas.drawRRect(r.shift(const Offset(2, 2)), Paint()..color = const Color(0x1F000000));
      canvas.drawRRect(r, Paint()..color = col);
      canvas.save();
      canvas.clipRRect(r);
      final stripe = Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 4;
      for (var yy = top - 10; yy < bottom + 10; yy += 15) {
        canvas.drawLine(Offset(x(c) - 8, yy), Offset(x(c) + 8, yy + 9), stripe);
      }
      canvas.drawRect(Rect.fromLTRB(x(c) - 3.5, top, x(c) - 1.8, bottom), Paint()..color = Colors.white.withValues(alpha: 0.5));
      canvas.restore();
      final ball = Offset(x(c), top - 1);
      canvas.drawCircle(ball, 7.5, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.5), colors: [Colors.white, col]).createShader(Rect.fromCircle(center: ball, radius: 7.5)));
      final g = Paint()..color = const Color(0xFF6CC062);
      for (final dx in [-9.0, -3.0, 4.0, 10.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x(c) + dx, bottom + 4), width: 10, height: 7), g);
      }
    }
    // 가로대: 나무판 (비스듬하면 미끄럼판)
    for (var k = 0; k < rungs.length; k++) {
      final rg = rungs[k];
      final v = seen[k] ?? 0;
      if (v <= 0) continue;
      final a = Offset(x(rg.g), y(rg.y1));
      final b = Offset(x(rg.g + 1), y(rg.y2));
      final d = b - a;
      final len = d.distance;
      final ang = math.atan2(d.dy, d.dx);
      canvas.save();
      canvas.translate(a.dx, a.dy);
      canvas.rotate(ang);
      // 나타날 때 통 튀어나옴
      final pop = Curves.easeOutBack.transform(v);
      canvas.translate(len / 2, 0);
      canvas.scale(0.4 + 0.6 * pop, 0.4 + 0.6 * pop);
      canvas.translate(-len / 2, 0);
      final rect = RRect.fromRectAndRadius(Rect.fromLTRB(4, -5, len - 4, 5), const Radius.circular(4));
      canvas.drawRRect(rect.shift(const Offset(0, 3)), Paint()..color = const Color(0x24000000));
      final slide = rg.y1 != rg.y2;
      canvas.drawRRect(
        rect,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: slide ? const [Color(0xFFFFD98A), Color(0xFFF0A63C)] : const [Color(0xFFF5C68C), Color(0xFFCF8C4B)]).createShader(rect.outerRect),
      );
      canvas.drawLine(const Offset(10, -2), Offset(len - 10, -2), Paint()
        ..color = const Color(0x55FFFFFF)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round);
      final nail = Paint()..color = const Color(0xFF8E5A2B);
      canvas.drawCircle(const Offset(9, 0.5), 1.7, nail);
      canvas.drawCircle(Offset(len - 9, 0.5), 1.7, nail);
      canvas.restore();
    }
    // 지나간 길: 자기 색 빛줄기
    for (final (pts, color, t) in trails.values) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var k = 1; k < pts.length; k++) {
        path.lineTo(pts[k].dx, pts[k].dy);
      }
      final ms = path.computeMetrics().toList();
      if (ms.isEmpty) continue;
      final m = ms.first;
      final part = m.extractPath(0, m.length * t.clamp(0.0, 1.0));
      canvas.drawPath(part, Paint()
        ..color = color.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      canvas.drawPath(part, Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);
      canvas.drawPath(part, Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _Confetti extends CustomPainter {
  final Offset at;
  final double t;
  final bool big;
  final int seed;
  _Confetti({required this.at, required this.t, required this.big, required this.seed});
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed);
    const cols = [Color(0xFFFFC24B), Color(0xFF5ED39A), Color(0xFF5AB2F2), Color(0xFFFF8FA3), Color(0xFFB38CF5)];
    final count = big ? 70 : 24;
    for (var i = 0; i < count; i++) {
      final ang = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.2;
      final sp = (big ? 180 : 110) + r.nextDouble() * (big ? 260 : 120);
      final p = at + Offset(math.cos(ang) * sp * t, math.sin(ang) * sp * t + 420 * t * t);
      final paint = Paint()..color = cols[i % cols.length].withValues(alpha: (1 - t * t).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(t * 9 + i);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3, paint);
      } else {
        canvas.drawRect(const Rect.fromLTWH(-4.5, -2, 9, 4), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Confetti o) => true;
}
