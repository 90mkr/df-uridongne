// 그림 맞추기 (재미 코너, 대표님 12-03): 사진을 바둑판처럼 칸으로 자르고, 빈칸 하나를 두고 섞어 둔 슬라이드 퍼즐.
// 칸은 틀 안에 정해진 자리에 가지런히 있고, 빈칸 옆의 칸을 누르거나 끌면 가로·세로로만 밀려 들어갑니다.
// 한쪽 끝부터 그림이 맞춰지며 완성되면 한 장의 풍경이 나옵니다. 칸 사이 선은 아주 가늘게.
// 사진은 assets/puzzle/ 에 있음. 초급 3×2 · 중급 6×4 · 고급 9×6 (사진 가로:세로 3:2 라 칸은 정사각형).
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

const _blank = -1;

class JigsawGame extends StatefulWidget {
  const JigsawGame({super.key});
  @override
  State<JigsawGame> createState() => _JigsawGameState();
}

class _JigsawGameState extends State<JigsawGame> {
  final _rnd = math.Random();
  int pic = 0, lvl = 0;
  // 칸 번호(자리) → 들어 있는 조각 번호(제자리 번호). 빈칸은 _blank.
  late List<int> slots;
  int moves = 0;
  bool showOrig = false;

  // 끌고 있는 칸 (자리 번호) 과 끌린 거리(픽셀)
  int? _dragSlot;
  double _dx = 0, _dy = 0;

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  _Level get level => _levels[lvl];
  int get cols => level.cols;
  int get rows => level.rows;
  int get count => cols * rows;
  bool get solved {
    for (var i = 0; i < count - 1; i++) {
      if (slots[i] != i) return false;
    }
    return slots[count - 1] == _blank;
  }

  // 빈칸 하나를 두고 무작위로 밀어 섞음 → 항상 풀 수 있는 판
  void _newGame() {
    slots = [for (var i = 0; i < count - 1; i++) i]..add(_blank);
    var b = count - 1;
    for (var k = 0; k < 400; k++) {
      final nb = _neighbors(b);
      final j = nb[_rnd.nextInt(nb.length)];
      slots[b] = slots[j];
      slots[j] = _blank;
      b = j;
    }
    if (solved) return _newGame();
    moves = 0;
    _dragSlot = null;
    _dx = 0;
    _dy = 0;
  }

  // 자리 i 와 가로·세로로 이웃한 자리들
  List<int> _neighbors(int i) {
    final r = i ~/ cols, c = i % cols;
    return [
      if (r > 0) i - cols,
      if (r < rows - 1) i + cols,
      if (c > 0) i - 1,
      if (c < cols - 1) i + 1,
    ];
  }

  int get _blankAt => slots.indexOf(_blank);

  void _restart(VoidCallback change) => setState(() {
        change();
        _newGame();
      });

  // 자리 s 의 조각을 빈칸 자리로 옮김
  void _slideInto(int s) {
    final b = _blankAt;
    slots[b] = slots[s];
    slots[s] = _blank;
    moves++;
    _dragSlot = null;
    _dx = 0;
    _dy = 0;
    if (solved) {
      toast(context, '완성했어요! $moves번 만에 한 장의 풍경이 나왔어요');
      HapticFeedback.lightImpact();
    }
  }

  void _tap(int s) {
    if (solved) return;
    if (!_neighbors(_blankAt).contains(s)) return;
    setState(() => _slideInto(s));
  }

  // 빈칸 쪽으로만, 가로·세로 한 방향으로 끌리도록 제한
  void _dragUpdate(int s, DragUpdateDetails d, double pw, double ph) {
    if (solved) return;
    final b = _blankAt;
    if (!_neighbors(b).contains(s)) return;
    final br = b ~/ cols, bc = b % cols, sr = s ~/ cols, sc = s % cols;
    setState(() {
      _dragSlot = s;
      if (br == sr) {
        final lim = (bc - sc) * pw;
        _dx = _clampTo(_dx + d.delta.dx, lim);
        _dy = 0;
      } else {
        final lim = (br - sr) * ph;
        _dy = _clampTo(_dy + d.delta.dy, lim);
        _dx = 0;
      }
    });
  }

  double _clampTo(double v, double lim) {
    if (lim >= 0) return v.clamp(0.0, lim);
    return v.clamp(lim, 0.0);
  }

  void _dragEnd(int s, double pw, double ph) {
    if (_dragSlot != s) return;
    final b = _blankAt;
    final br = b ~/ cols, bc = b % cols, sr = s ~/ cols, sc = s % cols;
    final progress = br == sr ? (_dx / ((bc - sc) * pw)) : (_dy / ((br - sr) * ph));
    if (progress.isFinite && progress > 0.5) {
      setState(() => _slideInto(s));
    } else {
      setState(() {
        _dragSlot = null;
        _dx = 0;
        _dy = 0;
      });
    }
  }

  Widget _tile(int slot, double w, double h, double pw, double ph) {
    final t = slots[slot];
    final tr = t ~/ cols, tc = t % cols;
    final isDrag = _dragSlot == slot;
    final left = (slot % cols) * pw + (isDrag ? _dx : 0);
    final top = (slot ~/ cols) * ph + (isDrag ? _dy : 0);
    return AnimatedPositioned(
      key: ValueKey(t),
      duration: isDrag ? Duration.zero : const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      left: left,
      top: top,
      width: pw,
      height: ph,
      child: GestureDetector(
        onTap: () => _tap(slot),
        onPanUpdate: (d) => _dragUpdate(slot, d, pw, ph),
        onPanEnd: (_) => _dragEnd(slot, pw, ph),
        onPanCancel: () => _dragEnd(slot, pw, ph),
        child: Container(
          // 칸 사이 선: 아주 가늘게
          foregroundDecoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 0.5)),
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -tc * pw,
                  top: -tr * ph,
                  width: w,
                  height: h,
                  child: Image.asset(_pics[pic].asset, fit: BoxFit.fill, cacheWidth: 900, gaplessPlayback: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = slots.where((t) => t != _blank && t == slots.indexOf(t)).length;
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
              solved ? '완성했어요!' : '$moves번 움직였어요 · $done / ${count - 1} 제자리',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4),
            ),
          ),
          funBtn(showOrig ? '원본 끄기' : '원본 보기', () => setState(() => showOrig = !showOrig)),
          const SizedBox(width: 6),
          funBtn('새 판', () => _restart(() {}), strong: true),
        ]),
        const SizedBox(height: 10),
        // 보드 (틀 안에 칸들이 정렬되어 있음)
        LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth, h = w * 2 / 3;
          final pw = w / cols, ph = h / rows;
          return SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(child: Container(color: const Color(0xFFF3F5F8))),
                if (showOrig)
                  Positioned.fill(
                    child: Opacity(opacity: 0.25, child: Image.asset(_pics[pic].asset, fit: BoxFit.fill, cacheWidth: 900)),
                  ),
                for (var s = 0; s < count; s++)
                  if (slots[s] != _blank) _tile(s, w, h, pw, ph),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),
        const Text('빈칸 옆의 조각을 누르거나 끌면 가로·세로로 밀려 들어가요. 한쪽 끝부터 그림을 맞춰 보세요.', style: T.small),
      ],
    );
  }
}
