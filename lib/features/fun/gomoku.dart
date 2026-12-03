// 오목 (재미 코너, 본부 방, 대표님 요청 12-03): 다른 방에서 만든 「오목」 웹 게임을 앱 안으로 옮김.
// 컴퓨터 대전 또는 둘이서, 쉬움·보통·어려움, 흑 쌍삼 금지 켜기·끄기, 무르기. 서버·저장 없음.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'games.dart' show funBtn;

const _n = 15;
const _dirs = [
  [1, 0],
  [0, 1],
  [1, 1],
  [1, -1],
];

class GomokuGame extends StatefulWidget {
  const GomokuGame({super.key});
  @override
  State<GomokuGame> createState() => _GomokuGameState();
}

class _GomokuGameState extends State<GomokuGame> {
  final _rnd = math.Random();
  List<int> board = List.filled(_n * _n, 0); // 0 빈칸, 1 흑, 2 백
  List<int> hist = [];
  int turn = 1;
  int over = 0; // 0 진행, 1 흑 승, 2 백 승, 3 비김
  List<int> winLine = [];
  bool ai = true; // 컴퓨터와 두기
  int me = 1; // 내 돌 (1 흑 먼저, 2 백)
  int lv = 2; // 1 쉬움, 2 보통, 3 어려움
  bool rule = true; // 흑 쌍삼 금지
  int wins1 = 0, wins2 = 0;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _aiTurn();
  }

  int _at(int x, int y) => (x < 0 || y < 0 || x >= _n || y >= _n) ? -1 : board[y * _n + x];

  // 한 방향으로 같은 색이 이어진 칸들 (지금 둔 칸 포함)
  List<int> _runOf(int i, int c, int dx, int dy) {
    final x = i % _n, y = i ~/ _n;
    final cells = [i];
    for (final s in [1, -1]) {
      var k = 1;
      while (_at(x + dx * k * s, y + dy * k * s) == c) {
        cells.add((y + dy * k * s) * _n + x + dx * k * s);
        k++;
      }
    }
    return cells;
  }

  // 한 방향 줄: [길이, 양 끝 중 빈 칸 수]
  List<int> _line(int i, int c, int dx, int dy) {
    final x = i % _n, y = i ~/ _n;
    var len = 1, open = 0;
    for (final s in [1, -1]) {
      var k = 1;
      while (_at(x + dx * k * s, y + dy * k * s) == c) {
        len++;
        k++;
      }
      if (_at(x + dx * k * s, y + dy * k * s) == 0) open++;
    }
    return [len, open];
  }

  List<int>? _fiveAt(int i, int c) {
    for (final d in _dirs) {
      final r = _runOf(i, c, d[0], d[1]);
      if (r.length == 5 || (r.length > 5 && (c == 2 || !rule))) return r;
    }
    return null;
  }

  bool _banned(int i, int c) {
    if (c != 1 || !rule) return false;
    board[i] = 1;
    final win = _fiveAt(i, 1) != null;
    var three = 0;
    for (final d in _dirs) {
      final l = _line(i, 1, d[0], d[1]);
      if (l[0] == 3 && l[1] == 2) three++;
    }
    board[i] = 0;
    return !win && three >= 2;
  }

  int _scoreLine(int len, int open) {
    if (len >= 5) return 100000;
    if (len == 4) return open == 2 ? 10000 : (open == 1 ? 1000 : 0);
    if (len == 3) return open == 2 ? 1000 : (open == 1 ? 100 : 0);
    if (len == 2) return open == 2 ? 100 : (open == 1 ? 10 : 0);
    return open == 2 ? 3 : 0;
  }

  // 그 자리에 c 가 둔다고 가정한 점수
  int _evalAt(int i, int c) {
    board[i] = c;
    var t = 0, big = 0;
    for (final d in _dirs) {
      final l = _line(i, c, d[0], d[1]);
      final s = _scoreLine(l[0], l[1]);
      t += s;
      if (s >= 1000) big++;
    }
    board[i] = 0;
    if (big >= 2) t += 5000;
    return t;
  }

  // 돌이 있는 칸 둘레 두 칸 안의 빈칸
  List<int> _cands() {
    final set = <int>{};
    for (var i = 0; i < board.length; i++) {
      if (board[i] == 0) continue;
      final x = i % _n, y = i ~/ _n;
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          if (_at(x + dx, y + dy) == 0) set.add((y + dy) * _n + x + dx);
        }
      }
    }
    return set.isEmpty ? [7 * _n + 7] : set.toList();
  }

  int _aiMove(int c) {
    final o = 3 - c;
    final factor = lv == 1 ? 0.55 : (lv == 2 ? 0.92 : 1.1);
    final noise = lv == 1 ? 900.0 : (lv == 2 ? 60.0 : 8.0);
    final list = <List<double>>[];
    for (final i in _cands()) {
      if (_banned(i, c)) continue;
      final a = _evalAt(i, c);
      if (a >= 100000) return i;
      final d = _evalAt(i, o);
      list.add([i.toDouble(), a + d * factor + _rnd.nextDouble() * noise]);
    }
    if (list.isEmpty) return _cands().first;
    list.sort((p, q) => q[1].compareTo(p[1]));
    return list.first[0].toInt();
  }

  void _aiTurn() {
    if (over != 0 || !ai || turn == me) return;
    busy = true;
    Future.delayed(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      busy = false;
      if (over == 0 && ai && turn != me) place(_aiMove(turn));
    });
  }

  void place(int i) {
    if (over != 0 || board[i] != 0) return;
    if (_banned(i, turn)) {
      toast(context, '흑은 쌍삼(열린 3을 둘)을 만들 수 없어요');
      return;
    }
    final c = turn;
    String? msg;
    setState(() {
      board[i] = c;
      hist.add(i);
      final f = _fiveAt(i, c);
      if (f != null) {
        over = c;
        winLine = f;
        if (c == 1) {
          wins1++;
        } else {
          wins2++;
        }
        msg = ai ? (c == me ? '이겼어요! 🎉' : '컴퓨터가 이겼어요') : '${c == 1 ? '흑' : '백'}이 이겼어요';
      } else if (hist.length == _n * _n) {
        over = 3;
      } else {
        turn = 3 - c;
      }
    });
    if (msg != null) toast(context, msg!);
    _aiTurn();
  }

  void undo() {
    if (hist.isEmpty || busy) return;
    setState(() {
      if (over == 1) wins1--;
      if (over == 2) wins2--;
      void pop() {
        final i = hist.removeLast();
        turn = board[i];
        board[i] = 0;
      }

      pop();
      if (ai) {
        while (hist.isNotEmpty && turn != me) {
          pop();
        }
      }
      over = 0;
      winLine = [];
    });
    _aiTurn();
  }

  void newGame() {
    setState(() {
      board = List.filled(_n * _n, 0);
      hist = [];
      turn = 1;
      over = 0;
      winLine = [];
      busy = false;
    });
    _aiTurn();
  }

  void _tap(Offset p, double w) {
    if (busy || over != 0) return;
    if (ai && turn != me) return;
    final pad = w * 0.04, step = (w - pad * 2) / (_n - 1);
    final x = ((p.dx - pad) / step).round(), y = ((p.dy - pad) / step).round();
    if (x < 0 || y < 0 || x >= _n || y >= _n) return;
    place(y * _n + x);
  }

  String get _status {
    if (over == 3) return '비겼어요';
    if (over != 0) return '${over == 1 ? '흑' : '백'} 승리';
    if (ai) return turn == me ? '내 차례예요' : '컴퓨터가 생각 중…';
    return '${turn == 1 ? '흑' : '백'} 차례예요';
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? kInk : Colors.white,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: on ? kInk : kCardLine),
          ),
          child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Colors.white : kInk)),
        ),
      );

  Widget _row(String label, List<Widget> chips) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(width: 92, child: Text(label, style: T.small.copyWith(fontSize: 13, color: kInk))),
          Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 30),
      children: [
        Row(children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.35, -0.4),
                colors: over == 0 && turn == 2 ? const [Colors.white, Color(0xFFB9B4A8)] : const [Color(0xFF6E7078), Color(0xFF0B0B0E)],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(_status, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4)),
          const Spacer(),
          Text('흑 $wins1  ·  백 $wins2', style: T.small),
        ]),
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(builder: (ctx, cons) {
            final w = cons.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition, w),
              child: CustomPaint(
                size: Size(w, w),
                painter: _BoardPainter(board, hist.isEmpty ? -1 : hist.last, winLine),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          funBtn('무르기', undo),
          const SizedBox(width: 10),
          funBtn('새 판', newGame, strong: true),
        ]),
        const SizedBox(height: 16),
        _row('상대', [
          _chip('컴퓨터', ai, () {
            if (ai) return;
            ai = true;
            newGame();
          }),
          _chip('둘이서', !ai, () {
            if (!ai) return;
            ai = false;
            newGame();
          }),
        ]),
        if (ai) ...[
          _row('내 돌', [
            _chip('흑 (먼저)', me == 1, () {
              if (me == 1) return;
              me = 1;
              newGame();
            }),
            _chip('백', me == 2, () {
              if (me == 2) return;
              me = 2;
              newGame();
            }),
          ]),
          _row('컴퓨터 실력', [
            _chip('쉬움', lv == 1, () => setState(() => lv = 1)),
            _chip('보통', lv == 2, () => setState(() => lv = 2)),
            _chip('어려움', lv == 3, () => setState(() => lv = 3)),
          ]),
        ],
        _row('흑 쌍삼 금지', [
          _chip('켜기', rule, () => setState(() => rule = true)),
          _chip('끄기', !rule, () => setState(() => rule = false)),
        ]),
        const SizedBox(height: 10),
        const Text('자리를 누르면 돌을 둬요. 다섯 알을 먼저 한 줄로 이으면 이겨요.', style: T.small),
      ],
    );
  }
}

class _BoardPainter extends CustomPainter {
  final List<int> board;
  final int last;
  final List<int> win;
  _BoardPainter(this.board, this.last, this.win);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, pad = w * 0.04, step = (w - pad * 2) / (_n - 1);
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: [Color(0xFFF1CB86), Color(0xFFDFAE62), Color(0xFFC98F45)],
        ).createShader(rect),
    );
    final line = Paint()
      ..color = const Color(0xFF4A3216)
      ..strokeWidth = 1;
    for (var k = 0; k < _n; k++) {
      final p = pad + k * step;
      canvas.drawLine(Offset(pad, p), Offset(w - pad, p), line);
      canvas.drawLine(Offset(p, pad), Offset(p, w - pad), line);
    }
    final dot = Paint()..color = const Color(0xFF3A2610);
    for (final s in const [
      [3, 3],
      [3, 11],
      [11, 3],
      [11, 11],
      [7, 7],
    ]) {
      canvas.drawCircle(Offset(pad + s[0] * step, pad + s[1] * step), step * 0.12, dot);
    }

    final r = step * 0.46;
    for (var i = 0; i < board.length; i++) {
      final v = board[i];
      if (v == 0) continue;
      final c = Offset(pad + (i % _n) * step, pad + (i ~/ _n) * step);
      canvas.drawCircle(c.translate(1, 2.5), r, Paint()..color = const Color(0x59000000));
      final box = Rect.fromCircle(center: c, radius: r);
      final shader = v == 1
          ? const RadialGradient(
              center: Alignment(-0.35, -0.4),
              radius: 0.9,
              colors: [Color(0xFF6E7078), Color(0xFF2A2B30), Color(0xFF0B0B0E)],
            ).createShader(box)
          : const RadialGradient(
              center: Alignment(-0.35, -0.4),
              radius: 0.9,
              colors: [Colors.white, Color(0xFFF4F2EC), Color(0xFFB9B4A8)],
            ).createShader(box);
      canvas.drawCircle(c, r, Paint()..shader = shader);
      if (i == last) {
        canvas.drawCircle(c, r * 0.22, Paint()..color = const Color(0xFFE8483F));
      }
    }
    final hi = Paint()
      ..color = kBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final i in win) {
      final c = Offset(pad + (i % _n) * step, pad + (i ~/ _n) * step);
      canvas.drawCircle(c, r + 1.5, hi);
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
