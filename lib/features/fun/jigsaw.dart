// 그림 맞추기 (재미 코너, 대표님 12-03): 실사 풍경 사진을 조각낸 뒤 흐트러뜨려 놓고,
// 손으로 끌어 제자리에 맞추는 조각 퍼즐. 가까이 가져가면 제자리에 붙고, 조각 사이 선은 아주 가늘게.
// 사진은 assets/puzzle/ 에 있음. 초급 3×2 · 중급 6×4 · 고급 9×6 (사진 가로:세로 3:2 이라 조각은 정사각형).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'common.dart';

class _Pic {
  final String name, asset;
  const _Pic(this.name, this.asset);
}

const _pics = <_Pic>[
  _Pic('봄 논', 'assets/puzzle/land1.jpg'),
  _Pic('단풍 숲길', 'assets/puzzle/land2.jpg'),
  _Pic('노을 바다', 'assets/puzzle/land3.jpg'),
  _Pic('산골 아침', 'assets/puzzle/land4.jpg'),
];

class _Level {
  final String name;
  final int cols, rows;
  const _Level(this.name, this.cols, this.rows);
}

const _levels = <_Level>[
  _Level('초급', 3, 2),
  _Level('중급', 6, 4),
  _Level('고급', 9, 6),
];

class _Piece {
  final int c, r; // 제자리 칸 (열, 행)
  Offset pos; // 지금 놓인 자리: 보드 가로·세로를 1로 본 비율
  bool done = false;
  _Piece(this.c, this.r, this.pos);
}

class JigsawGame extends StatefulWidget {
  const JigsawGame({super.key});
  @override
  State<JigsawGame> createState() => _JigsawGameState();
}

class _JigsawGameState extends State<JigsawGame> {
  final _rnd = math.Random();
  int pic = 0, lvl = 0;
  late List<_Piece> pieces;
  List<_Piece> order = []; // 쌓이는 순서 (뒤가 위)
  bool showOrig = false;
  bool won = false;

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  _Level get level => _levels[lvl];
  int get placed => pieces.where((p) => p.done).length;

  // 조각을 보드 안에 흐트러뜨림
  void _newGame() {
    final cols = level.cols, rows = level.rows;
    pieces = [for (var r = 0; r < rows; r++) for (var c = 0; c < cols; c++) _Piece(c, r, Offset.zero)];
    for (final p in pieces) {
      p.pos = Offset(_rnd.nextDouble() * (1 - 1 / cols), _rnd.nextDouble() * (1 - 1 / rows));
    }
    order = List.of(pieces);
    won = false;
  }

  void _restart(VoidCallback change) => setState(() {
        change();
        _newGame();
      });

  void _settle(_Piece p, double w, double h) {
    final tx = p.c / level.cols, ty = p.r / level.rows;
    final dx = (p.pos.dx - tx) * w, dy = (p.pos.dy - ty) * h;
    final tol = w / level.cols * 0.3; // 조각 한 칸의 30% 안에 들어오면 붙음
    if (math.sqrt(dx * dx + dy * dy) >= tol) return;
    setState(() {
      p.pos = Offset(tx, ty);
      p.done = true;
      order.remove(p);
      order.insert(0, p); // 맞춘 조각은 맨 아래로
      if (pieces.every((q) => q.done)) {
        won = true;
      }
    });
    HapticFeedback.lightImpact();
    if (won) toast(context, '완성했어요! 한 장의 풍경이 나왔어요');
  }

  Widget _piece(_Piece p, double w, double h) {
    final pw = w / level.cols, ph = h / level.rows;
    final view = Container(
      width: pw,
      height: ph,
      // 조각 사이 선: 아주 가늘게 (0.6px, 흰색 반투명)
      foregroundDecoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 0.6)),
      decoration: p.done
          ? null
          : BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 4, offset: const Offset(0, 2))]),
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -p.c * pw,
              top: -p.r * ph,
              width: w,
              height: h,
              child: Image.asset(_pics[pic].asset, fit: BoxFit.fill, cacheWidth: 900, gaplessPlayback: true),
            ),
          ],
        ),
      ),
    );
    return Positioned(
      left: p.pos.dx * w,
      top: p.pos.dy * h,
      child: GestureDetector(
        onPanStart: p.done
            ? null
            : (_) => setState(() {
                  order.remove(p);
                  order.add(p); // 잡은 조각을 맨 위로
                }),
        onPanUpdate: p.done
            ? null
            : (d) => setState(() {
                  final x = p.pos.dx + d.delta.dx / w, y = p.pos.dy + d.delta.dy / h;
                  p.pos = Offset(x.clamp(0.0, 1 - 1 / level.cols), y.clamp(0.0, 1 - 1 / level.rows));
                }),
        onPanEnd: p.done ? null : (_) => _settle(p, w, h),
        child: view,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 30),
      children: [
        // 그림 고르기
        Row(children: [
          for (var i = 0; i < _pics.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => _restart(() => pic = i),
                child: Container(
                  margin: EdgeInsets.only(right: i == _pics.length - 1 ? 0 : 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: i == pic ? kBlue : kCardLine, width: i == pic ? 1.5 : 1),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: AspectRatio(
                    aspectRatio: 3 / 2,
                    child: Image.asset(_pics[i].asset, fit: BoxFit.cover, cacheWidth: 200),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        // 난이도
        Row(children: [
          for (var i = 0; i < _levels.length; i++) ...[
            funBtn('${_levels[i].name} ${_levels[i].cols}×${_levels[i].rows}', () => _restart(() => lvl = i), strong: i == lvl),
            if (i < _levels.length - 1) const SizedBox(width: 6),
          ],
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text(
              won ? '완성했어요!' : '$placed / ${pieces.length} 맞췄어요',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4),
            ),
          ),
          funBtn(showOrig ? '원본 끄기' : '원본 보기', () => setState(() => showOrig = !showOrig)),
          const SizedBox(width: 6),
          funBtn('새 판', () => _restart(() {}), strong: true),
        ]),
        const SizedBox(height: 10),
        // 보드
        LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth, h = w * 2 / 3;
          return SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: Container(color: const Color(0xFFF3F5F8))),
                if (showOrig)
                  Positioned.fill(
                    child: Opacity(opacity: 0.25, child: Image.asset(_pics[pic].asset, fit: BoxFit.fill, cacheWidth: 900)),
                  ),
                for (final p in order) _piece(p, w, h),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),
        const Text('조각을 손으로 끌어 옮기세요. 제자리 가까이 가져가면 붙어요.', style: T.small),
      ],
    );
  }
}
