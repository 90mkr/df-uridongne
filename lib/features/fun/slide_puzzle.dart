// 그림 맞추기 (재미 코너, 본부, 12-03): 4×4 칸을 빈칸으로 밀어서 색 그림을 완성.
// 칸 색은 제자리 순서대로 무지개 띠가 되어, 맞추면 하나의 그림이 나옵니다. 판은 항상 풀리게 섞음.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'common.dart';

const _n = 4;

class SlidePuzzleGame extends StatefulWidget {
  const SlidePuzzleGame({super.key});
  @override
  State<SlidePuzzleGame> createState() => _SlidePuzzleGameState();
}

class _SlidePuzzleGameState extends State<SlidePuzzleGame> {
  final _rnd = math.Random();
  late List<int> tiles = _make(); // 0 = 빈칸, 1..15 = 제자리 번호
  int moves = 0;

  List<int> _make() {
    final t = [for (var i = 1; i < _n * _n; i++) i]..add(0);
    var blank = _n * _n - 1;
    // 빈칸을 무작위로 움직여 섞기 → 항상 풀 수 있는 판
    for (var k = 0; k < 300; k++) {
      final nb = _neighbors(blank);
      final j = nb[_rnd.nextInt(nb.length)];
      t[blank] = t[j];
      t[j] = 0;
      blank = j;
    }
    if (_solved(t)) return _make();
    return t;
  }

  List<int> _neighbors(int i) {
    final r = i ~/ _n, c = i % _n;
    return [
      if (r > 0) i - _n,
      if (r < _n - 1) i + _n,
      if (c > 0) i - 1,
      if (c < _n - 1) i + 1,
    ];
  }

  bool _solved(List<int> t) {
    for (var i = 0; i < _n * _n - 1; i++) {
      if (t[i] != i + 1) return false;
    }
    return true;
  }

  bool get solved => _solved(tiles);

  void tap(int i) {
    if (solved) return;
    final b = tiles.indexOf(0);
    if (!_neighbors(b).contains(i)) return;
    setState(() {
      tiles[b] = tiles[i];
      tiles[i] = 0;
      moves++;
    });
    if (solved) toast(context, '완성했어요! $moves번 만에 그림이 나왔어요');
  }

  void reset() => setState(() {
        tiles = _make();
        moves = 0;
      });

  // 제자리 번호에 따라 무지개 색 (완성하면 그림이 됨)
  Color _colorOf(int v) => HSVColor.fromAHSV(1, (v - 1) / (_n * _n - 1) * 300, 0.5, 0.96).toColor();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 30),
      children: [
        Row(children: [
          Expanded(
            child: Text(
              solved ? '그림을 완성했어요!' : '$moves번 움직였어요',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4),
            ),
          ),
          funBtn('새 판', reset, strong: true),
        ]),
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: 1,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _n, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemCount: _n * _n,
            itemBuilder: (_, i) {
              final v = tiles[i];
              if (v == 0) {
                return Container(
                  decoration: BoxDecoration(color: const Color(0xFFF2F4F7), borderRadius: BorderRadius.circular(8)),
                );
              }
              final right = v == i + 1;
              return GestureDetector(
                onTap: () => tap(i),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _colorOf(v),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 2))],
                    border: Border.all(color: right ? kBlue.withValues(alpha: 0.5) : Colors.transparent, width: 1),
                  ),
                  child: Text('$v', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kInk.withValues(alpha: right ? 0.85 : 0.55))),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        const Text('빈칸 옆의 칸을 누르면 빈칸 자리로 옮겨가요. 순서대로 맞추면 한 장의 무지개 그림이 나와요.', style: T.small),
      ],
    );
  }
}
