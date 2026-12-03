// 재미코너 (12-03 대표님: 소통방 네 번째 칸) — 심심할 때 이웃과 함께 노는 작은 놀이 모음
// 룰렛 돌리기 · 사다리 타기 · (본부의) 오늘 뭐 먹지?  (로또 번호 뽑기는 12-03 복권 칸으로 옮김)
// 놀이는 앞으로 몇 개씩 더 붙일 예정 → _games 목록에 한 줄씩 더하면 됨
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../features/registry.dart' show featureById;
import '../fun/gomoku.dart';
import '../fun/jigsaw.dart';
import 'crossword.dart';
import 'ladder.dart';

final _rnd = math.Random();

// 놀이 공통 색 (원판 칸·사다리 길) — 니즈콕 녹색과 어울리는 밝은 색
const _pal = [
  Color(0xFFFFD25E),
  Color(0xFF6FD3A0),
  Color(0xFFFF9C88),
  Color(0xFF7DBBFF),
  Color(0xFFC3A4FF),
  Color(0xFFFFB067),
  Color(0xFF5FCFCB),
  Color(0xFFF7A3C6),
];

// ───────────────────────── 재미코너 첫 화면 (포스터 카드, 12-03 대표님) ─────────────────────────
// 어두운 게임 바탕 위에 영화 포스터처럼 그림 카드 여섯 장 (2열 3줄, 한 화면). 설명 글 없이 제목만.
class FunCorner extends StatelessWidget {
  final Complex c;
  const FunCorner({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final games = <(String, String, String, Widget Function(BuildContext))>[
      ('룰렛', '돌리기', 'assets/fun/card_roulette.jpg', (_) => const RoulettePage()),
      ('사다리', '타기', 'assets/fun/card_ladder.jpg', (_) => const LadderPage()),
      ('가로세로', '낱말', 'assets/fun/card_cross.jpg', (_) => const CrosswordPage()),
      ('오목', '한 판', 'assets/fun/card_gomoku.jpg', (_) => DetailPage(title: '오목 한 판', body: const GomokuGame())),
      ('그림', '맞추기', 'assets/fun/card_puzzle.jpg', (_) => DetailPage(title: '그림 맞추기', body: const JigsawGame())),
      if (featureById('roulette') != null)
        ('오늘', '뭐 먹지?', 'assets/fun/card_food.jpg', (ctx) => featureById('roulette')!.page(ctx, c)),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A1F4A), Color(0xFF0A0D20)]),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(kPad, 22, kPad, 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('재미코너', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.9)),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.84,
                  children: [
                    for (final g in games)
                      _PosterCard(
                        title: g.$1,
                        word: g.$2,
                        art: g.$3,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: g.$4)),
                      ),
                  ],
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// 포스터 카드: 그림 가득 + 아래 어두운 그라데이션 + 큰 제목 (글자는 밝게)
class _PosterCard extends StatelessWidget {
  final String title, word, art;
  final VoidCallback onTap;
  const _PosterCard({required this.title, required this.word, required this.art, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 14, offset: const Offset(0, 6))]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(art, fit: BoxFit.cover, cacheWidth: 520, gaplessPlayback: true),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xE6000000)],
                    stops: [0.42, 1],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 12,
                bottom: 13,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white, height: 1.0, letterSpacing: -1.0)),
                  const SizedBox(height: 4),
                  Text(word, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFFFFD84D), letterSpacing: -0.3)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

enum _Pic { wheel, ladder, balls, plate, cross, gomoku, puzzle }

// 칸마다 작은 그림 (가는 선 + 옅은 면, 동그라미 상자 없이) · 살짝 움직임
class _GamePic extends StatefulWidget {
  final _Pic pic;
  const _GamePic(this.pic);
  @override
  State<_GamePic> createState() => _GamePicState();
}

class _GamePicState extends State<_GamePic> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(seconds: 8));

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) _a.repeat();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 64,
        height: 64,
        child: AnimatedBuilder(animation: _a, builder: (_, __) => CustomPaint(painter: _PicPainter(widget.pic, _a.value))),
      );
}

class _PicPainter extends CustomPainter {
  final _Pic pic;
  final double t;
  _PicPainter(this.pic, this.t);

  @override
  void paint(Canvas cv, Size s) {
    final line = Paint()
      ..color = kInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final c = Offset(s.width / 2, s.height / 2);
    switch (pic) {
      case _Pic.wheel:
        final r = s.width * 0.42;
        final rect = Rect.fromCircle(center: c, radius: r);
        const n = 6;
        for (var i = 0; i < n; i++) {
          cv.drawArc(rect, t * math.pi * 2 + i * math.pi * 2 / n, math.pi * 2 / n, true, Paint()..color = _pal[i].withValues(alpha: 0.55));
        }
        cv.drawCircle(c, r, line);
        cv.drawCircle(c, r * 0.16, Paint()..color = Colors.white);
        cv.drawCircle(c, r * 0.16, line);
        final p = Path()
          ..moveTo(c.dx - 5, 1)
          ..lineTo(c.dx + 5, 1)
          ..lineTo(c.dx, 11)
          ..close();
        cv.drawPath(p, Paint()..color = kBlue);
      case _Pic.ladder:
        final xs = [s.width * 0.2, s.width * 0.5, s.width * 0.8];
        for (final x in xs) {
          cv.drawLine(Offset(x, 8), Offset(x, s.height - 6), line);
        }
        final rungs = [(0, 0.3), (1, 0.48), (0, 0.66), (1, 0.82)];
        for (final (i, y) in rungs) {
          cv.drawLine(Offset(xs[i], s.height * y), Offset(xs[i + 1], s.height * y), line);
        }
        // 길 따라 내려가는 점
        final pts = [Offset(xs[0], 8), Offset(xs[0], s.height * 0.3), Offset(xs[1], s.height * 0.3), Offset(xs[1], s.height * 0.48), Offset(xs[2], s.height * 0.48), Offset(xs[2], s.height - 6)];
        final k = (t * 2) % 1.0;
        final seg = (k * (pts.length - 1)).floor().clamp(0, pts.length - 2);
        final f = k * (pts.length - 1) - seg;
        final dot = Offset.lerp(pts[seg], pts[seg + 1], f)!;
        cv.drawCircle(dot, 4.5, Paint()..color = kBlue.withValues(alpha: 0.85));
        cv.drawCircle(Offset(xs[2], s.height - 4), 5, Paint()..color = const Color(0xFFFFD25E));
      case _Pic.balls:
        final b = [(0.3, 0.62, 13.0, _ballColor(7)), (0.62, 0.58, 12.0, _ballColor(23)), (0.47, 0.3, 11.0, _ballColor(38))];
        for (var i = 0; i < b.length; i++) {
          final (x, y, r, col) = b[i];
          final bob = math.sin((t * 4 + i * 0.33) * math.pi * 2) * 2.5;
          final o = Offset(s.width * x, s.height * y + bob);
          cv.drawCircle(o, r, Paint()..color = col.withValues(alpha: 0.75));
          cv.drawCircle(o, r, line);
          cv.drawCircle(o + Offset(-r * 0.35, -r * 0.35), r * 0.22, Paint()..color = Colors.white.withValues(alpha: 0.8));
        }
      case _Pic.cross:
        // 3×3 칸: 막힌 칸 둘 + 글자가 하나씩 써지는 모습
        const grid = ['가나#', '#다라', '마#바'];
        final cw = s.width * 0.27;
        final ox = (s.width - cw * 3) / 2, oy = (s.height - cw * 3) / 2;
        final shown = (t * 12).floor() % 7;
        var k = 0;
        for (var r = 0; r < 3; r++) {
          for (var cc = 0; cc < 3; cc++) {
            final rect = RRect.fromRectAndRadius(Rect.fromLTWH(ox + cc * cw + 1.5, oy + r * cw + 1.5, cw - 3, cw - 3), const Radius.circular(2.5));
            if (grid[r][cc] == '#') {
              cv.drawRRect(rect, Paint()..color = kInk.withValues(alpha: 0.75));
              continue;
            }
            cv.drawRRect(rect, Paint()..color = (r == 1 ? kSoftYellow : Colors.white));
            cv.drawRRect(rect, line);
            if (k < shown) {
              final tp = TextPainter(text: TextSpan(text: grid[r][cc], style: TextStyle(fontSize: cw * 0.5, fontWeight: FontWeight.w800, color: kBlue)), textDirection: TextDirection.ltr)..layout();
              tp.paint(cv, rect.center - Offset(tp.width / 2, tp.height / 2));
            }
            k++;
          }
        }
      case _Pic.gomoku:
      {
        final w = s.width;
        final lp = Paint()
          ..color = kInk.withValues(alpha: 0.45)
          ..strokeWidth = 1;
        for (var i = 0; i < 4; i++) {
          final p = w * 0.14 + i * w * 0.24;
          cv.drawLine(Offset(p, w * 0.14), Offset(p, w * 0.86), lp);
          cv.drawLine(Offset(w * 0.14, p), Offset(w * 0.86, p), lp);
        }
        cv.drawCircle(Offset(w * 0.38, w * 0.38), w * 0.1, Paint()..color = kInk);
        cv.drawCircle(Offset(w * 0.62, w * 0.62), w * 0.1, Paint()..color = Colors.white);
        cv.drawCircle(Offset(w * 0.62, w * 0.62), w * 0.1, line);
        break;
      }
      case _Pic.puzzle:
      {
        final w = s.width;
        final cell = w * 0.24, gap = w * 0.04;
        for (var r = 0; r < 3; r++) {
          for (var k = 0; k < 3; k++) {
            if (r == 2 && k == 2) continue;
            final rect = Rect.fromLTWH(w * 0.1 + k * (cell + gap), w * 0.1 + r * (cell + gap), cell, cell);
            cv.drawRRect(RRect.fromRectXY(rect, 3, 3), Paint()..color = _pal[(r * 3 + k) % _pal.length].withValues(alpha: 0.75));
          }
        }
        break;
      }
      case _Pic.plate:
        cv.drawOval(Rect.fromCenter(center: c + const Offset(0, 8), width: s.width * 0.86, height: s.height * 0.42), Paint()..color = kSoftYellow);
        cv.drawOval(Rect.fromCenter(center: c + const Offset(0, 8), width: s.width * 0.86, height: s.height * 0.42), line);
        final steam = Path();
        for (var i = 0; i < 3; i++) {
          final x = s.width * (0.36 + i * 0.14);
          final w = math.sin((t * 3 + i * 0.3) * math.pi * 2) * 2;
          steam
            ..moveTo(x, s.height * 0.46)
            ..cubicTo(x - 4 + w, s.height * 0.36, x + 4 + w, s.height * 0.28, x + w, s.height * 0.16);
        }
        cv.drawPath(steam, line..color = kSub);
        cv.drawCircle(c + const Offset(-6, 6), 5, Paint()..color = const Color(0xFFFF9C88));
        cv.drawCircle(c + const Offset(6, 9), 4, Paint()..color = const Color(0xFF6FD3A0));
    }
  }

  @override
  bool shouldRepaint(_PicPainter o) => o.t != t || o.pic != pic;
}

Color _ballColor(int n) => n <= 10
    ? const Color(0xFFFBC400)
    : n <= 20
        ? const Color(0xFF69C8F2)
        : n <= 30
            ? const Color(0xFFFF7272)
            : n <= 40
                ? const Color(0xFFAAAAAA)
                : const Color(0xFFB0D840);

Widget _chip(String text, bool on, VoidCallback onTap) => InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? kInk : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: on ? kInk : const Color(0xFFD7DCE3)),
        ),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? Colors.white : kInk)),
      ),
    );

// ───────────────────────── 룰렛 돌리기 ─────────────────────────
const _presets = <(String, List<String>)>[
  ('점심 메뉴', ['짜장면', '김치찌개', '돈까스', '국밥', '초밥', '햄버거']),
  ('커피 내기', ['아메리카노 쏘기', '통과', '통과', '라떼 쏘기', '통과', '디저트 쏘기']),
  ('벌칙', ['노래 한 곡', '설거지', '심부름', '통과', '엉덩이로 이름 쓰기', '애교 3종']),
  ('예 / 아니요', ['예', '아니요']),
];

class RoulettePage extends StatefulWidget {
  const RoulettePage({super.key});
  @override
  State<RoulettePage> createState() => _RoulettePageState();
}

class _RoulettePageState extends State<RoulettePage> with TickerProviderStateMixin {
  List<String> items = List.of(_presets.first.$2);
  String preset = _presets.first.$1;
  double angle = 0, from = 0, to = 0;
  String? result;
  int win = -1;
  int _peg = 0;
  DateTime _tick = DateTime(2000);
  final _input = TextEditingController();
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))
    ..addListener(() {
      setState(() => angle = from + (to - from) * Curves.easeOutQuart.transform(_a.value));
      // 못이 바늘을 지날 때마다 톡 (너무 빠르면 건너뜀)
      final peg = (angle / (math.pi * 2 / items.length)).floor();
      if (peg != _peg) {
        _peg = peg;
        final now = DateTime.now();
        if (now.difference(_tick).inMilliseconds > 70) {
          _tick = now;
          HapticFeedback.selectionClick();
        }
      }
    })
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _done();
    });

  @override
  void initState() {
    super.initState();
    () async {
      final saved = await prefGet('board.fun.roulette');
      if (saved == null || !mounted) return;
      try {
        final l = (jsonDecode(saved) as List).map((e) => '$e').toList();
        if (l.length >= 2) {
          setState(() {
            items = l;
            preset = '내 룰렛';
          });
        }
      } catch (_) {}
    }();
  }

  @override
  void dispose() {
    _a.dispose();
    _glow.dispose();
    _input.dispose();
    super.dispose();
  }

  void _spin() {
    if (_a.isAnimating || items.length < 2) return;
    HapticFeedback.selectionClick();
    setState(() {
      result = null;
      win = -1;
      from = angle % (math.pi * 2);
      to = from + math.pi * 2 * (6 + _rnd.nextInt(3)) + _rnd.nextDouble() * math.pi * 2;
    });
    _a.forward(from: 0);
  }

  // 바늘은 맨 위. 원판은 angle 만큼 돌아 있음 → 바늘 아래 칸 찾기
  void _done() {
    final n = items.length;
    final sweep = math.pi * 2 / n;
    final a = ((-angle) % (math.pi * 2) + math.pi * 2) % (math.pi * 2);
    final i = (a / sweep).floor() % n;
    HapticFeedback.heavyImpact();
    setState(() {
      result = items[i];
      win = i;
    });
  }

  void _save() {
    preset = '내 룰렛';
    prefSet('board.fun.roulette', jsonEncode(items));
  }

  void _add() {
    final t = _input.text.trim();
    if (t.isEmpty || items.length >= 12) return;
    setState(() {
      items.add(t);
      result = null;
      _save();
    });
    _input.clear();
  }

  @override
  Widget build(BuildContext context) => DetailPage(
        title: '룰렛 돌리기',
        body: LayoutBuilder(builder: (context, box) {
          final size = math.min(box.maxWidth - kPad * 2, 330.0);
          final sweep = math.pi * 2 / items.length;
          // 바늘 기울기: 못이 바늘 밑을 지난 직후 오른쪽으로 튕김
          final phase = ((angle % sweep) + sweep) % sweep / sweep;
          final tilt = _a.isAnimating ? (phase < 0.3 ? 0.45 * (1 - phase / 0.3) : 0.0) : 0.0;
          return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            // ── 게임장 무대
            AnimatedBuilder(
              animation: _glow,
              builder: (context, _) => CustomPaint(
                painter: _StagePainter(_glow.value),
                child: Column(children: [
                  const SizedBox(height: 16),
                  Text('ROULETTE', style: TextStyle(fontSize: 11, letterSpacing: 6, fontWeight: FontWeight.w700, color: const Color(0xFFE9C46A).withValues(alpha: 0.85))),
                  const SizedBox(height: 2),
                  Text(preset, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5)),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _spin,
                    child: SizedBox(
                      width: size,
                      height: size + 18,
                      child: Stack(alignment: Alignment.topCenter, children: [
                        Positioned(top: 18, child: CustomPaint(size: Size.square(size), painter: _FramePainter(_glow.value, _a.isAnimating, result != null))),
                        Positioned(
                          top: 18 + size * 0.1,
                          child: Transform.rotate(
                            angle: angle,
                            child: CustomPaint(size: Size.square(size * 0.8), painter: _WheelPainter(items, win: result == null ? -1 : win, pulse: (math.sin(_glow.value * 2 * math.pi * 8) + 1) / 2)),
                          ),
                        ),
                        Positioned(top: 18 + size * 0.1, child: IgnorePointer(child: CustomPaint(size: Size.square(size * 0.8), painter: _GlossPainter()))),
                        Positioned(
                          top: 18 + size / 2 - 34,
                          child: Container(
                            width: 68,
                            height: 68,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(center: Alignment(-0.35, -0.45), colors: [Color(0xFFFFF3C4), Color(0xFFE2A82C), Color(0xFF8C5E14)], stops: [0, 0.6, 1]),
                              boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 3))],
                            ),
                            child: Container(
                              width: 54,
                              height: 54,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFF5A1630), Color(0xFF2A0716)])),
                              child: Text(_a.isAnimating ? '···' : 'SPIN', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1, color: Color(0xFFFFD970))),
                            ),
                          ),
                        ),
                        Positioned(top: 0, child: CustomPaint(size: const Size(34, 46), painter: _PinPainter(tilt))),
                      ]),
                    ),
                  ),
                  CustomPaint(size: Size(size * 0.7, 30), painter: _StandPainter()),
                  SizedBox(
                    height: 78,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        transitionBuilder: (w, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: FadeTransition(opacity: a, child: w)),
                        child: result == null
                            ? Text(_a.isAnimating ? '두근두근…' : '원판을 누르면 돌아가요', key: ValueKey(_a.isAnimating), style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.7)))
                            : Column(key: ValueKey(result), mainAxisSize: MainAxisSize.min, children: [
                                Text('★ 결과 ★', style: TextStyle(fontSize: 11, letterSpacing: 2, color: const Color(0xFFE9C46A).withValues(alpha: 0.9))),
                                const SizedBox(height: 2),
                                ShaderMask(
                                  shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3C4), Color(0xFFE2A82C)]).createShader(r),
                                  child: Text(result!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: Colors.white)),
                                ),
                              ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 34,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in _presets) ...[
                  _chip(p.$1, preset == p.$1, () {
                    if (_a.isAnimating) return;
                    setState(() {
                      items = List.of(p.$2);
                      preset = p.$1;
                      result = null;
                      win = -1;
                    });
                  }),
                  const SizedBox(width: 6),
                ],
                if (preset == '내 룰렛') _chip('내 룰렛', true, () {}),
              ]),
            ),
            if (result != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: '[니즈콕 룰렛] $preset 결과: $result'));
                    toast(context, '결과를 복사했어요. 단톡방에 붙여 넣어 보세요');
                  },
                  child: const Text('결과 복사하기', style: TextStyle(fontSize: 12.5, color: kSub)),
                ),
              ),
            const SizedBox(height: 18),
            Row(children: [
              const MixTitle('룰렛', '칸', size: 14.5),
              const SizedBox(width: 6),
              Text('${items.length}/12', style: T.tiny),
              const Spacer(),
              if (preset == '내 룰렛')
                TextButton(
                  onPressed: () {
                    prefSet('board.fun.roulette', '');
                    setState(() {
                      items = List.of(_presets.first.$2);
                      preset = _presets.first.$1;
                      result = null;
                    });
                  },
                  child: const Text('처음으로', style: TextStyle(fontSize: 12, color: kSub)),
                ),
            ]),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var i = 0; i < items.length; i++)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFD7DCE3))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: _pal[i % _pal.length], shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(items[i], style: const TextStyle(fontSize: 12.5, color: kInk)),
                    InkWell(
                      onTap: items.length <= 2 || _a.isAnimating
                          ? null
                          : () => setState(() {
                                items.removeAt(i);
                                result = null;
                                _save();
                              }),
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.close_rounded, size: 14, color: kMute)),
                    ),
                  ]),
                ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _input,
                    maxLength: 12,
                    onSubmitted: (_) => _add(),
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '칸 이름을 넣어 보세요',
                      hintStyle: const TextStyle(fontSize: 13, color: kMute),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: Color(0xFFD7DCE3))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kInk)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 72, child: Btn('추가', h: 42, onTap: items.length >= 12 ? null : _add)),
            ]),
            const SizedBox(height: 6),
            const Text('칸을 고치면 「내 룰렛」으로 이 휴대폰에 저장돼요.', style: T.tiny),
              ]),
            ),
          ]);
        }),
      );
}

// ── 룰렛 게임장 (대표님 12-03: 판을 실사처럼, 게임장 분위기) ──
// 어두운 무대 + 조명, 금테 원판 둘레에 깜빡이는 전구, 칸 경계마다 금 못, 못에 걸려 톡톡 튀는 바늘, 가운데 금빛 단추, 받침대
const _casino = [Color(0xFFC8102E), Color(0xFF1F1F27), Color(0xFFE2A82C), Color(0xFF0F8A5F), Color(0xFF2350B0), Color(0xFF7A3CC2), Color(0xFFE5602A), Color(0xFF12808C)];
Color _segCol(int i, int n) {
  var c = _casino[i % _casino.length];
  if (i == n - 1 && n > 1 && _casino[i % _casino.length] == _casino[0]) c = _casino[3];
  return c;
}

bool _darkSeg(Color c) => c.computeLuminance() < 0.32;

/// 무대 배경: 짙은 자줏빛 + 위에서 비추는 조명 두 줄기 + 반짝이
class _StagePainter extends CustomPainter {
  final double t;
  _StagePainter(this.t);
  @override
  void paint(Canvas cv, Size s) {
    final r = Offset.zero & s;
    cv.drawRect(r, Paint()..shader = const RadialGradient(center: Alignment(0, -0.2), radius: 1.1, colors: [Color(0xFF4A1430), Color(0xFF240A1C), Color(0xFF0E0610)], stops: [0, 0.55, 1]).createShader(r));
    for (final (x0, sway) in [(0.12, 1.0), (0.88, -1.0)]) {
      final top = Offset(s.width * x0, -10);
      final aim = s.width * 0.5 + sway * 40 * math.sin(t * 2 * math.pi);
      final p = Path()
        ..moveTo(top.dx - 6, top.dy)
        ..lineTo(top.dx + 6, top.dy)
        ..lineTo(aim + 110, s.height * 0.95)
        ..lineTo(aim - 110, s.height * 0.95)
        ..close();
      cv.drawPath(p, Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0x44FFE7B0), const Color(0x00FFE7B0)]).createShader(r)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    final rnd = math.Random(11);
    for (var k = 0; k < 40; k++) {
      final p = Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height);
      final tw = (math.sin(t * 2 * math.pi * 3 + k * 1.7) + 1) / 2;
      cv.drawCircle(p, 0.6 + 1.2 * tw, Paint()..color = Color.fromRGBO(255, 222, 160, 0.15 + 0.5 * tw));
    }
    // 바닥 빛 (원판 아래 둥근 반사)
    cv.drawOval(Rect.fromCenter(center: Offset(s.width / 2, s.height - 40), width: s.width * 0.9, height: 60), Paint()
      ..color = const Color(0x33FF9DB8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24));
  }

  @override
  bool shouldRepaint(covariant _StagePainter o) => o.t != t;
}

/// 고정 테두리: 금테 + 전구 (돌 때는 줄지어 달리고, 당첨이면 다 같이 번쩍)
class _FramePainter extends CustomPainter {
  final double t;
  final bool spinning, won;
  _FramePainter(this.t, this.spinning, this.won);
  @override
  void paint(Canvas cv, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    cv.drawCircle(c + const Offset(0, 8), r, Paint()
      ..color = const Color(0x99000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    final ring = Rect.fromCircle(center: c, radius: r);
    cv.drawCircle(c, r, Paint()..shader = const SweepGradient(colors: [Color(0xFFFFE9A6), Color(0xFFB8862B), Color(0xFFFFD970), Color(0xFF8C5E14), Color(0xFFFFE9A6)]).createShader(ring));
    cv.drawCircle(c, r * 0.9, Paint()..color = const Color(0xFF3B1020));
    cv.drawCircle(c, r * 0.9, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF6E4A10));
    const bulbs = 24;
    for (var k = 0; k < bulbs; k++) {
      final a = k / bulbs * 2 * math.pi;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 0.95;
      bool on;
      if (won) {
        on = ((t * 16).floor() % 2) == 0;
      } else if (spinning) {
        on = ((k + (t * 60).floor()) % 4) == 0;
      } else {
        on = ((k + (t * 4).floor()) % 2) == 0;
      }
      if (on) {
        cv.drawCircle(p, r * 0.05, Paint()
          ..color = const Color(0xAAFFE28A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      }
      cv.drawCircle(p, r * 0.026, Paint()..shader = RadialGradient(center: const Alignment(-0.3, -0.4), colors: on ? const [Colors.white, Color(0xFFFFD34D)] : const [Color(0xFFB59A6A), Color(0xFF6B5126)]).createShader(Rect.fromCircle(center: p, radius: r * 0.026)));
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter o) => true;
}

/// 도는 원판: 칸(입체 음영) + 글자 + 칸 경계 금 못. 당첨 칸은 빛남
class _WheelPainter extends CustomPainter {
  final List<String> items;
  final int win;
  final double pulse;
  _WheelPainter(this.items, {this.win = -1, this.pulse = 0});

  @override
  void paint(Canvas cv, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    final n = items.length;
    final sweep = math.pi * 2 / n;
    final rect = Rect.fromCircle(center: c, radius: r);
    for (var i = 0; i < n; i++) {
      // 칸 i 는 바늘(맨 위, -90°)에서 시계 방향으로 i 번째
      final start = -math.pi / 2 + i * sweep;
      final col = _segCol(i, n);
      final hsl = HSLColor.fromColor(col);
      cv.drawArc(rect, start, sweep, true, Paint()..shader = RadialGradient(colors: [hsl.withLightness((hsl.lightness + 0.12).clamp(0, 1)).toColor(), col, hsl.withLightness((hsl.lightness - 0.08).clamp(0, 1)).toColor()], stops: const [0, 0.7, 1]).createShader(rect));
      if (i == win) {
        cv.drawArc(rect, start, sweep, true, Paint()..color = Colors.white.withValues(alpha: 0.12 + 0.25 * pulse));
      }
      cv.drawLine(c, c + Offset(math.cos(start), math.sin(start)) * r, Paint()
        ..color = const Color(0xFFE9C46A)
        ..strokeWidth = 1.6);
      final mid = start + sweep / 2;
      final dark = _darkSeg(col);
      final tp = TextPainter(
        text: TextSpan(
          text: items[i],
          style: TextStyle(
            fontSize: n > 8 ? 11.5 : 13.5,
            fontWeight: FontWeight.w800,
            color: dark ? Colors.white : const Color(0xFF3A2200),
            letterSpacing: -0.4,
            shadows: dark ? const [Shadow(color: Color(0x88000000), blurRadius: 3, offset: Offset(0, 1))] : null,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r * 0.58);
      cv.save();
      cv.translate(c.dx, c.dy);
      cv.rotate(mid);
      cv.translate(r * 0.86 - tp.width, -tp.height / 2);
      tp.paint(cv, Offset.zero);
      cv.restore();
    }
    // 금 못
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * sweep;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 0.93;
      cv.drawCircle(p + const Offset(0.8, 1.2), r * 0.03, Paint()..color = const Color(0x66000000));
      cv.drawCircle(p, r * 0.03, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.4), colors: const [Color(0xFFFFF6CF), Color(0xFFC99528)]).createShader(Rect.fromCircle(center: p, radius: r * 0.03)));
    }
    cv.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF8C5E14)
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_WheelPainter o) => true;
}

/// 원판 위 고정 광택 (돌아도 빛은 그대로 → 진짜 판 같음)
class _GlossPainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    cv.drawCircle(c, r, Paint()..shader = const RadialGradient(center: Alignment(-0.35, -0.55), radius: 0.9, colors: [Color(0x40FFFFFF), Color(0x00FFFFFF)]).createShader(rect));
    cv.drawCircle(c, r, Paint()..shader = const RadialGradient(radius: 0.5, colors: [Color(0x00000000), Color(0x00000000), Color(0x40000000)], stops: [0, 0.8, 1]).createShader(Rect.fromCircle(center: c, radius: r * 2)));
  }

  @override
  bool shouldRepaint(_) => false;
}

/// 바늘: 금빛 깃 + 빨간 보석. tilt 만큼 못에 걸려 기울어짐
class _PinPainter extends CustomPainter {
  final double tilt;
  _PinPainter(this.tilt);
  @override
  void paint(Canvas cv, Size s) {
    final pivot = Offset(s.width / 2, s.height * 0.28);
    cv.save();
    cv.translate(pivot.dx, pivot.dy);
    cv.rotate(tilt);
    cv.translate(-pivot.dx, -pivot.dy);
    final p = Path()
      ..moveTo(s.width * 0.12, s.height * 0.22)
      ..quadraticBezierTo(s.width / 2, -s.height * 0.08, s.width * 0.88, s.height * 0.22)
      ..lineTo(s.width / 2, s.height)
      ..close();
    cv.drawShadow(p, Colors.black, 4, false);
    cv.drawPath(p, Paint()..shader = const LinearGradient(colors: [Color(0xFFFFEDB0), Color(0xFFD9A031), Color(0xFF8C5E14)], stops: [0, 0.5, 1]).createShader(Offset.zero & s));
    cv.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF6E4A10));
    cv.drawCircle(pivot, s.width * 0.16, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.4), colors: const [Color(0xFFFF9AA8), Color(0xFFC8102E), Color(0xFF6A0012)]).createShader(Rect.fromCircle(center: pivot, radius: s.width * 0.16)));
    cv.restore();
  }

  @override
  bool shouldRepaint(covariant _PinPainter o) => o.tilt != tilt;
}

/// 받침대
class _StandPainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    final p = Path()
      ..moveTo(s.width * 0.38, 0)
      ..lineTo(s.width * 0.62, 0)
      ..lineTo(s.width * 0.8, s.height - 6)
      ..lineTo(s.width * 0.2, s.height - 6)
      ..close();
    cv.drawPath(p, Paint()..shader = const LinearGradient(colors: [Color(0xFF6E4A10), Color(0xFFE9C46A), Color(0xFF8C5E14)]).createShader(Offset.zero & s));
    cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(s.width * 0.12, s.height - 8, s.width * 0.88, s.height), const Radius.circular(3)), Paint()..shader = const LinearGradient(colors: [Color(0xFF8C5E14), Color(0xFFFFE9A6), Color(0xFF8C5E14)]).createShader(Offset.zero & s));
  }

  @override
  bool shouldRepaint(_) => false;
}
