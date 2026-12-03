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

// ───────────────────────── 재미코너 첫 화면 ─────────────────────────
class FunCorner extends StatelessWidget {
  final Complex c;
  const FunCorner({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final games = <(String, String, String, _Pic, Widget Function(BuildContext))>[
      ('룰렛', '돌리기', '점심 메뉴, 커피 내기, 벌칙까지\n칸을 넣고 돌려서 정해요', _Pic.wheel, (_) => const RoulettePage()),
      ('사다리', '타기', '이름과 결과를 넣고\n사다리를 타서 정해요', _Pic.ladder, (_) => const LadderPage()),
      if (featureById('roulette') != null)
        ('오늘', '뭐 먹지?', '돌리면 메뉴와 함께\n우리 동네 가게까지 알려 줘요', _Pic.plate, (ctx) => featureById('roulette')!.page(ctx, c)),
    ];
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > 560;
      return ListView(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text.rich(TextSpan(children: [
                  TextSpan(text: '심심할 땐 ', style: TextStyle(fontWeight: FontWeight.w300)),
                  TextSpan(text: '재미코너', style: TextStyle(fontWeight: FontWeight.w800)),
                ]), style: TextStyle(fontSize: 21, letterSpacing: -0.7, height: 1.2)),
                const SizedBox(height: 3),
                const Text('내기, 메뉴 고르기, 순서 정하기를 한 번에', style: TextStyle(fontSize: 12.5, color: kSub)),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: wide ? 4 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: wide ? 0.86 : 0.9,
                  children: [
                    for (final g in games)
                      shadowWrap(
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(kRadius),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(kRadius),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: g.$5)),
                            child: Ink(
                              decoration: cardBox(shadow: false),
                              padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Expanded(child: Align(alignment: Alignment.centerLeft, child: _GamePic(g.$4))),
                                const SizedBox(height: 8),
                                Text.rich(TextSpan(children: [
                                  TextSpan(text: g.$1, style: const TextStyle(fontWeight: FontWeight.w800)),
                                  TextSpan(text: ' ${g.$2}', style: const TextStyle(fontWeight: FontWeight.w300)),
                                ]), style: const TextStyle(fontSize: 15.5, letterSpacing: -0.4, height: 1.2)),
                                const SizedBox(height: 3),
                                Text(g.$3, maxLines: 2, style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.35)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('놀이는 계속 늘어나요. 있었으면 하는 놀이는 「오류 신고·개선 제안」으로 알려 주세요.', textAlign: TextAlign.center, style: T.tiny),
              ]),
            ),
          ),
        ],
      );
    });
  }
}

enum _Pic { wheel, ladder, balls, plate }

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

class _RoulettePageState extends State<RoulettePage> with SingleTickerProviderStateMixin {
  List<String> items = List.of(_presets.first.$2);
  String preset = _presets.first.$1;
  double angle = 0, from = 0, to = 0;
  String? result;
  final _input = TextEditingController();
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 4300))
    ..addListener(() => setState(() => angle = from + (to - from) * Curves.easeOutQuart.transform(_a.value)))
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
    _input.dispose();
    super.dispose();
  }

  void _spin() {
    if (_a.isAnimating || items.length < 2) return;
    HapticFeedback.selectionClick();
    setState(() {
      result = null;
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
    HapticFeedback.mediumImpact();
    setState(() => result = items[i]);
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
          final size = math.min(box.maxWidth - kPad * 2, 340.0);
          return ListView(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 40), children: [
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
                    });
                  }),
                  const SizedBox(width: 6),
                ],
                if (preset == '내 룰렛') _chip('내 룰렛', true, () {}),
              ]),
            ),
            const SizedBox(height: 18),
            Center(
              child: GestureDetector(
                onTap: _spin,
                child: SizedBox(
                  width: size,
                  height: size + 14,
                  child: Stack(alignment: Alignment.topCenter, children: [
                    Positioned(top: 14, child: Transform.rotate(angle: angle, child: CustomPaint(size: Size.square(size), painter: _WheelPainter(items)))),
                    CustomPaint(size: const Size(28, 30), painter: _PinPainter()),
                    Positioned(
                      top: 14 + size / 2 - 30,
                      child: Container(
                        width: 60,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: kCardLine), boxShadow: kShadow),
                        child: Text(_a.isAnimating ? '···' : '돌리기', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kBlue)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (w, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: FadeTransition(opacity: a, child: w)),
              child: result == null
                  ? Text(_a.isAnimating ? '두근두근…' : '원판이나 가운데를 누르면 돌아가요', key: ValueKey(_a.isAnimating), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: kSub))
                  : Column(key: ValueKey(result), children: [
                      const Text('결과는', style: TextStyle(fontSize: 12.5, color: kSub)),
                      const SizedBox(height: 2),
                      Text(result!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: kInk)),
                      TextButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '[니즈콕 룰렛] $preset 결과: $result'));
                          toast(context, '결과를 복사했어요. 단톡방에 붙여 넣어 보세요');
                        },
                        child: const Text('결과 복사하기', style: TextStyle(fontSize: 12.5, color: kSub)),
                      ),
                    ]),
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
          ]);
        }),
      );
}

class _WheelPainter extends CustomPainter {
  final List<String> items;
  _WheelPainter(this.items);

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
      var col = _pal[i % _pal.length];
      if (n % _pal.length == 1 && i == n - 1) col = _pal[3]; // 첫 칸과 같은 색이 붙지 않게
      cv.drawArc(rect, start, sweep, true, Paint()..color = col);
      cv.drawLine(c, c + Offset(math.cos(start), math.sin(start)) * r, Paint()
        ..color = Colors.white
        ..strokeWidth = 1.5);
      // 글자: 칸 가운데 각도로 돌려 바깥쪽에
      final mid = start + sweep / 2;
      final tp = TextPainter(
        text: TextSpan(text: items[i], style: TextStyle(fontSize: n > 8 ? 11.5 : 13.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.4)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r * 0.62);
      cv.save();
      cv.translate(c.dx, c.dy);
      cv.rotate(mid);
      cv.translate(r * 0.9 - tp.width, -tp.height / 2);
      tp.paint(cv, Offset.zero);
      cv.restore();
    }
    cv.drawCircle(c, r - 0.5, Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.white
      ..strokeWidth = 5);
    cv.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..color = kCardLine
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.items != items || o.items.length != items.length;
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    cv.drawShadow(p, Colors.black, 2, false);
    cv.drawPath(p, Paint()..color = kInk);
  }

  @override
  bool shouldRepaint(_) => false;
}
