// 그림 맞추기 (재미 코너, 대표님 12-03 · 12-04 고침): 사진을 바둑판처럼 칸으로 자르고 섞어 둔 퍼즐. 빈칸 없음.
// 어느 칸이든 가로·세로로 끌면 옆 칸과 자리를 바꾸고, 두 칸을 차례로 눌러도 서로 바뀜. 모두 맞추면 한 장의 풍경.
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

class JigsawGame extends StatefulWidget {
  const JigsawGame({super.key});
  @override
  State<JigsawGame> createState() => _JigsawGameState();
}

class _JigsawGameState extends State<JigsawGame> {
  final _rnd = math.Random();
  int pic = 0, lvl = 0;
  // 자리 번호 → 들어 있는 조각 번호(제자리 번호). 빈칸 없음 — 모든 칸이 움직임 (12-04 대표님)
  late List<int> slots;
  int moves = 0;
  bool showOrig = false;
  int? _picked; // 눌러서 고른 칸 (다른 칸을 누르면 둘이 자리 바꿈)

  // 끌기: 끌고 있는 칸, 방향(가로/세로), 끌린 거리
  int? _dragSlot;
  bool? _dragHoriz;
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
    for (var i = 0; i < count; i++) {
      if (slots[i] != i) return false;
    }
    return true;
  }

  void _newGame() {
    slots = [for (var i = 0; i < count; i++) i]..shuffle(_rnd);
    // 처음부터 제자리인 칸이 너무 많지 않게
    for (var i = 0; i < count; i++) {
      if (slots[i] == i) {
        final j = (i + 1 + _rnd.nextInt(count - 1)) % count;
        final t = slots[i];
        slots[i] = slots[j];
        slots[j] = t;
      }
    }
    if (solved) return _newGame();
    moves = 0;
    _picked = null;
    _dragSlot = null;
    _dragHoriz = null;
    _dragAmt = 0;
  }

  void _swap(int a, int b) {
    final t = slots[a];
    slots[a] = slots[b];
    slots[b] = t;
    moves++;
    _picked = null;
    _dragSlot = null;
    _dragHoriz = null;
    _dragAmt = 0;
    HapticFeedback.selectionClick();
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
    setState(() {
      if (_picked == null) {
        _picked = s;
      } else if (_picked == s) {
        _picked = null;
      } else {
        _swap(_picked!, s);
      }
    });
  }

  // 끈 방향의 이웃 칸 (없으면 null)
  int? _neighbor(int s, bool horiz, double amt) {
    final r = s ~/ cols, c = s % cols;
    if (horiz) {
      final nc = c + (amt > 0 ? 1 : -1);
      return (nc < 0 || nc >= cols) ? null : r * cols + nc;
    }
    final nr = r + (amt > 0 ? 1 : -1);
    return (nr < 0 || nr >= rows) ? null : nr * cols + c;
  }

  void _dragUpdate(int s, DragUpdateDetails d, double pw, double ph) {
    if (solved) return;
    setState(() {
      _picked = null;
      _dragSlot = s;
      _dragHoriz ??= d.delta.dx.abs() >= d.delta.dy.abs();
      final horiz = _dragHoriz!;
      final cell = horiz ? pw : ph;
      var v = _dragAmt + (horiz ? d.delta.dx : d.delta.dy);
      v = v.clamp(-cell, cell);
      if (v != 0 && _neighbor(s, horiz, v) == null) v = 0; // 판 밖으로는 못 감
      _dragAmt = v;
    });
  }

  void _dragEnd(int s, double pw, double ph) {
    if (_dragSlot != s || _dragHoriz == null) return;
    final cell = _dragHoriz! ? pw : ph;
    final n = _neighbor(s, _dragHoriz!, _dragAmt);
    setState(() {
      if (n != null && _dragAmt.abs() > cell * 0.35) {
        _swap(s, n);
      } else {
        _dragSlot = null;
        _dragHoriz = null;
        _dragAmt = 0;
      }
    });
  }

  // 끌 때: 끄는 칸은 손을 따라가고, 이웃 칸은 반대쪽으로 같은 만큼
  Offset _offsetOf(int slot) {
    final s = _dragSlot;
    if (s == null || _dragHoriz == null || _dragAmt == 0) return Offset.zero;
    final n = _neighbor(s, _dragHoriz!, _dragAmt);
    double v;
    if (slot == s) {
      v = _dragAmt;
    } else if (slot == n) {
      v = -_dragAmt;
    } else {
      return Offset.zero;
    }
    return _dragHoriz! ? Offset(v, 0) : Offset(0, v);
  }

  Widget _tile(int slot, double w, double h, double pw, double ph) {
    final t = slots[slot];
    final tr = t ~/ cols, tc = t % cols;
    final off = _offsetOf(slot);
    final moving = off != Offset.zero;
    final picked = _picked == slot;
    return AnimatedPositioned(
      key: ValueKey(t),
      duration: moving ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      left: (slot % cols) * pw + off.dx,
      top: (slot ~/ cols) * ph + off.dy,
      width: pw,
      height: ph,
      child: GestureDetector(
        onTap: () => _tap(slot),
        onPanUpdate: (d) => _dragUpdate(slot, d, pw, ph),
        onPanEnd: (_) => _dragEnd(slot, pw, ph),
        onPanCancel: () => _dragEnd(slot, pw, ph),
        child: Container(
          // 칸 사이 선: 아주 가늘게 · 고른 칸은 녹색 테두리
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: picked ? kBlue : Colors.white.withValues(alpha: 0.7), width: picked ? 1 : 0.5),
            color: picked ? kBlue.withValues(alpha: 0.18) : null,
          ),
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
              solved ? '완성했어요!' : '$moves번 움직였어요 · $placed / $count 제자리',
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
                // 끄는 칸이 이웃 칸 위로 보이게 맨 나중에 그림
                for (var s = 0; s < count; s++)
                  if (s != _dragSlot) _tile(s, w, h, pw, ph),
                if (_dragSlot != null) _tile(_dragSlot!, w, h, pw, ph),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),
        const Text('어느 칸이든 가로·세로로 끌면 옆 칸과 자리를 바꿔요. 두 칸을 차례로 눌러도 서로 바뀌어요.', style: T.small),
      ],
    );
  }
}
