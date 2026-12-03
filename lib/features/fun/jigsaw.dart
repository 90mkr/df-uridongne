// 그림 맞추기 (재미 코너, 대표님 12-03): 사진을 바둑판처럼 칸으로 자르고, 빈칸 하나를 두고 섞어 둔 퍼즐.
// 빈칸과 같은 가로줄(또는 세로줄)의 칸을 누르거나 끌면, 그 칸부터 빈칸 사이의 칸들이 한꺼번에 한 칸씩 밀리고
// 빈칸은 누른 자리로 옮겨갑니다. 그 밖의 칸은 제자리에 고정. 한쪽 끝부터 그림이 맞춰지면 한 장의 풍경이 나옵니다.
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
  // 자리 번호 → 들어 있는 조각 번호(제자리 번호). 빈칸은 _blank.
  late List<int> slots;
  int moves = 0;
  bool showOrig = false;

  // 끌고 있는 칸(시작 자리)과 끌린 거리(픽셀, 빈칸 쪽 방향이 +)
  int? _dragSlot;
  bool _dragHoriz = true;
  double _dragAmt = 0;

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

  int get _blankAt => slots.indexOf(_blank);

  bool _sameRow(int a, int b) => a ~/ cols == b ~/ cols;
  bool _sameCol(int a, int b) => a % cols == b % cols;
  bool _inLine(int s, int b) => s != b && (_sameRow(s, b) || _sameCol(s, b));

  // 섞기: solved 판에서 빈칸 줄을 무작위로 밀기 → 항상 풀 수 있는 판
  void _newGame() {
    slots = [for (var i = 0; i < count - 1; i++) i]..add(_blank);
    for (var k = 0; k < 300; k++) {
      final b = _blankAt;
      final cands = [for (var s = 0; s < count; s++) if (_inLine(s, b)) s];
      _shiftRaw(cands[_rnd.nextInt(cands.length)]);
    }
    if (solved) return _newGame();
    moves = 0;
    _dragSlot = null;
    _dragAmt = 0;
  }

  // 빈칸과 s 사이의 칸들을 한 칸씩 빈칸 쪽으로 밀고, 빈칸을 s 로 옮김
  void _shiftRaw(int s) {
    final b = _blankAt;
    final step = _sameRow(s, b) ? (s > b ? 1 : -1) : (s > b ? cols : -cols);
    for (var i = b; i != s; i += step) {
      slots[i] = slots[i + step];
    }
    slots[s] = _blank;
  }

  void _shift(int s) {
    _shiftRaw(s);
    moves++;
    _dragSlot = null;
    _dragAmt = 0;
    if (solved) {
      toast(context, '완성했어요! $moves번 만에 한 장의 풍경이 나왔어요');
      HapticFeedback.lightImpact();
    }
  }

  void _restart(VoidCallback change) => setState(() {
        change();
        _newGame();
      });

  void _tap(int s) {
    if (solved) return;
    if (!_inLine(s, _blankAt)) return;
    setState(() => _shift(s));
  }

  void _dragUpdate(int s, DragUpdateDetails d, double pw, double ph) {
    if (solved) return;
    final b = _blankAt;
    if (!_inLine(s, b)) return;
    final horiz = _sameRow(s, b);
    final cell = horiz ? pw : ph;
    final dir = b > s ? 1.0 : -1.0; // 빈칸 쪽 방향
    setState(() {
      _dragSlot = s;
      _dragHoriz = horiz;
      final raw = horiz ? d.delta.dx : d.delta.dy;
      final v = _dragAmt + raw;
      final lim = dir * cell;
      _dragAmt = lim >= 0 ? v.clamp(0.0, lim) : v.clamp(lim, 0.0);
    });
  }

  void _dragEnd(int s, double pw, double ph) {
    if (_dragSlot != s) return;
    final cell = _dragHoriz ? pw : ph;
    if (_dragAmt.abs() > cell * 0.5) {
      setState(() => _shift(s));
    } else {
      setState(() {
        _dragSlot = null;
        _dragAmt = 0;
      });
    }
  }

  // 끌림 중 함께 움직이는 칸: 시작 칸부터 빈칸 바로 앞까지 같은 줄의 칸들
  bool _inDragSegment(int slot) {
    if (_dragSlot == null) return false;
    final s = _dragSlot!;
    final b = _blankAt;
    if (slot == b) return false;
    final lo = s < b ? s : b, hi = s < b ? b : s;
    if (slot < lo || slot > hi) return false;
    return _dragHoriz ? _sameRow(slot, s) : _sameCol(slot, s);
  }

  Widget _tile(int slot, double w, double h, double pw, double ph) {
    final t = slots[slot];
    final tr = t ~/ cols, tc = t % cols;
    final moving = _inDragSegment(slot);
    final ox = moving && _dragHoriz ? _dragAmt : 0.0;
    final oy = moving && !_dragHoriz ? _dragAmt : 0.0;
    return AnimatedPositioned(
      key: ValueKey(t),
      duration: moving ? Duration.zero : const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      left: (slot % cols) * pw + ox,
      top: (slot ~/ cols) * ph + oy,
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
    var placed = 0;
    for (var i = 0; i < count; i++) {
      if (slots[i] == i) placed++;
    }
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
              solved ? '완성했어요!' : '$moves번 움직였어요 · $placed / ${count - 1} 제자리',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4),
            ),
          ),
          funBtn(showOrig ? '원본 끄기' : '원본 보기', () => setState(() => showOrig = !showOrig)),
          const SizedBox(width: 6),
          funBtn('새 판', () => _restart(() {}), strong: true),
        ]),
        const SizedBox(height: 10),
        // 보드 (칸들은 틀 안의 정해진 자리에 정렬)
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
        const Text('빈칸과 같은 줄의 칸을 누르거나 끌면, 그 줄의 칸들이 한꺼번에 밀려요. 나머지 칸은 그대로예요.', style: T.small),
      ],
    );
  }
}
