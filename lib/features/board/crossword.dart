// 가로세로 낱말 맞추기 (재미코너, 대표님 12-03)
// - 30판 (crossword_data.dart). 날마다 「오늘의 판」이 바뀌고, 다른 판도 넘겨 풀 수 있음
// - 칸을 누르면 그 낱말의 단서가 뜨고, 아래 칸에 낱말을 통째로 적으면 한 글자씩 들어감 (휴대폰 한글 입력이 칸마다 끊기지 않게)
// - 맞히면 그 낱말이 초록으로 굳고 다음 낱말로. 힌트: 글자 하나 열기 · 틀린 칸 보기
// - 크림색 원고지 타일 + 나무 테두리 판, 다 풀면 꽃가루와 걸린 시간. 푼 것은 이 휴대폰에 저장
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'crossword_data.dart';

class _Word {
  final String w, clue;
  final int r, c, no;
  final bool across;
  _Word(this.w, this.clue, this.r, this.c, this.across, this.no);
  List<(int, int)> get cells => [for (var i = 0; i < w.length; i++) across ? (r, c + i) : (r + i, c)];
}

class CrosswordPage extends StatelessWidget {
  const CrosswordPage({super.key});
  @override
  Widget build(BuildContext context) => const DetailPage(title: '가로세로 낱말', body: _Cross());
}

int _todayIndex() {
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(2026, 1, 1)).inDays;
  return days % kCrossword.length;
}

class _Cross extends StatefulWidget {
  const _Cross();
  @override
  State<_Cross> createState() => _CrossState();
}

class _CrossState extends State<_Cross> with TickerProviderStateMixin {
  final today = _todayIndex();
  late int idx = today;
  late List<String> rows;
  late int n;
  late List<_Word> words;
  final Map<(int, int), int> numAt = {};
  final Map<(int, int), String> fill = {};
  final Set<(int, int)> locked = {}; // 맞힌 낱말·힌트로 연 칸
  final Set<(int, int)> wrong = {};
  final Set<int> solved = {};
  int sel = 0;
  int hints = 0;
  bool done = false;
  Duration took = Duration.zero;
  DateTime? started;
  Timer? clock;
  final input = TextEditingController();
  final focus = FocusNode();
  late final AnimationController shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final AnimationController party = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  int popWord = -1;

  @override
  void initState() {
    super.initState();
    _load(idx);
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !done && started != null) setState(() {});
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    input.dispose();
    focus.dispose();
    shake.dispose();
    party.dispose();
    pop.dispose();
    super.dispose();
  }

  String get _key => 'board.fun.cw.$idx';

  void _load(int i) {
    idx = i;
    final (r, clues) = kCrossword[i];
    rows = r;
    n = rows.length;
    bool open(int rr, int cc) => rr >= 0 && cc >= 0 && rr < n && cc < n && rows[rr][cc] != '#';
    numAt.clear();
    words = [];
    var no = 0;
    for (var rr = 0; rr < n; rr++) {
      for (var cc = 0; cc < n; cc++) {
        if (!open(rr, cc)) continue;
        final a = !open(rr, cc - 1) && open(rr, cc + 1);
        final d = !open(rr - 1, cc) && open(rr + 1, cc);
        if (!a && !d) continue;
        no++;
        numAt[(rr, cc)] = no;
        for (final across in [if (a) true, if (d) false]) {
          var w = '';
          var k = 0;
          while (across ? open(rr, cc + k) : open(rr + k, cc)) {
            w += across ? rows[rr][cc + k] : rows[rr + k][cc];
            k++;
          }
          words.add(_Word(w, clues[w] ?? '', rr, cc, across, no));
        }
      }
    }
    words.sort((a, b) => a.across == b.across ? a.no.compareTo(b.no) : (a.across ? -1 : 1));
    fill.clear();
    locked.clear();
    wrong.clear();
    solved.clear();
    hints = 0;
    done = false;
    took = Duration.zero;
    started = null;
    sel = 0;
    party.value = 0;
    input.clear();
    // 저장해 둔 것
    () async {
      final raw = await prefGet(_key);
      if (raw == null || raw.isEmpty || !mounted || idx != i) return;
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        setState(() {
          for (final e in (m['f'] as Map<String, dynamic>).entries) {
            final p = e.key.split(',');
            fill[(int.parse(p[0]), int.parse(p[1]))] = '${e.value}';
          }
          for (final s in (m['l'] as List)) {
            final p = '$s'.split(',');
            locked.add((int.parse(p[0]), int.parse(p[1])));
          }
          hints = (m['h'] as num?)?.toInt() ?? 0;
          took = Duration(seconds: (m['t'] as num?)?.toInt() ?? 0);
          for (var k = 0; k < words.length; k++) {
            if (_right(k)) solved.add(k);
          }
          done = m['d'] == true;
          if (!done) started = DateTime.now().subtract(took);
          sel = _nextOpen(0);
          _syncInput();
        });
      } catch (_) {}
    }();
  }

  void _save() {
    prefSet(_key, jsonEncode({
      'f': {for (final e in fill.entries) '${e.key.$1},${e.key.$2}': e.value},
      'l': [for (final p in locked) '${p.$1},${p.$2}'],
      'h': hints,
      't': _elapsed.inSeconds,
      'd': done,
    }));
  }

  Duration get _elapsed => done ? took : (started == null ? took : DateTime.now().difference(started!));

  bool _right(int k) => words[k].cells.asMap().entries.every((e) => fill[e.value] == words[k].w[e.key]);

  int _nextOpen(int from) {
    for (var s = 0; s < words.length; s++) {
      final k = (from + s) % words.length;
      if (!solved.contains(k)) return k;
    }
    return from;
  }

  void _syncInput() {
    final w = words[sel];
    var t = '';
    for (final p in w.cells) {
      final f = fill[p];
      if (f == null || f.isEmpty) break;
      t += f;
    }
    input.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  void _select(int k, {bool keyboard = true}) {
    setState(() {
      sel = k;
      wrong.clear();
      _syncInput();
    });
    if (keyboard && !done) focus.requestFocus();
  }

  void _tapCell(int r, int c) {
    final at = [for (var k = 0; k < words.length; k++) if (words[k].cells.contains((r, c))) k];
    if (at.isEmpty) return;
    HapticFeedback.selectionClick();
    // 같은 칸을 또 누르면 가로 ↔ 세로
    final k = at.contains(sel) && at.length > 1 ? at.firstWhere((x) => x != sel) : at.first;
    _select(k);
  }

  void _typed(String text) {
    if (done) return;
    started ??= DateTime.now();
    final w = words[sel];
    final chars = text.replaceAll(' ', '').split('');
    setState(() {
      wrong.clear();
      for (var i = 0; i < w.w.length; i++) {
        final p = w.cells[i];
        if (locked.contains(p)) continue;
        if (i < chars.length) {
          fill[p] = chars[i];
        } else {
          fill.remove(p);
        }
      }
    });
    final composing = input.value.composing.isValid && !input.value.composing.isCollapsed;
    if (chars.length >= w.w.length && !composing) _checkWord();
    _save();
  }

  void _checkWord() {
    final k = sel;
    if (_right(k)) {
      HapticFeedback.mediumImpact();
      setState(() {
        locked.addAll(words[k].cells);
        // 이걸로 같이 맞게 된 낱말도
        for (var j = 0; j < words.length; j++) {
          if (_right(j)) {
            solved.add(j);
            locked.addAll(words[j].cells);
          }
        }
        popWord = k;
      });
      pop.forward(from: 0);
      if (solved.length == words.length) {
        _finish();
      } else {
        Future.delayed(const Duration(milliseconds: 380), () {
          if (mounted) _select(_nextOpen(k + 1));
        });
      }
    } else {
      HapticFeedback.heavyImpact();
      shake.forward(from: 0);
    }
  }

  void _finish() {
    took = _elapsed;
    done = true;
    focus.unfocus();
    party.forward(from: 0);
    _save();
    setState(() {});
  }

  void _hint() {
    if (done) return;
    started ??= DateTime.now();
    final w = words[sel];
    final open = [for (var i = 0; i < w.w.length; i++) if (fill[w.cells[i]] != w.w[i]) i];
    if (open.isEmpty) return;
    final i = open.first;
    HapticFeedback.lightImpact();
    setState(() {
      fill[w.cells[i]] = w.w[i];
      locked.add(w.cells[i]);
      hints++;
      _syncInput();
    });
    for (var j = 0; j < words.length; j++) {
      if (!solved.contains(j) && _right(j)) {
        sel = j;
        _checkWord();
        return;
      }
    }
    _save();
  }

  void _check() {
    setState(() {
      wrong
        ..clear()
        ..addAll([
          for (final w in words)
            for (var i = 0; i < w.w.length; i++)
              if ((fill[w.cells[i]] ?? '').isNotEmpty && fill[w.cells[i]] != w.w[i]) w.cells[i]
        ]);
    });
    if (wrong.isEmpty) toast(context, '틀린 칸이 없어요');
  }

  void _reset() {
    prefSet(_key, '');
    setState(() => _load(idx));
  }

  String _mmss(Duration d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final w = words[sel];
    final selCells = w.cells.toSet();
    return Stack(children: [
      // 바탕: 따뜻한 종이 + 옅은 점
      const Positioned.fill(child: CustomPaint(painter: _PaperPainter())),
      ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 40), children: [
        // 머리: 판 번호 · 시간 · 진행
        Row(children: [
          _arrow(Icons.chevron_left_rounded, () => setState(() => _load((idx - 1 + kCrossword.length) % kCrossword.length))),
          Expanded(
            child: Column(children: [
              Text(idx == today ? '오늘의 판' : '${idx + 1}번째 판', style: const TextStyle(fontSize: 11.5, color: Color(0xFF8A6A3A), fontWeight: FontWeight.w700, letterSpacing: 1)),
              const SizedBox(height: 1),
              Text.rich(TextSpan(children: [
                const TextSpan(text: '가로세로 ', style: TextStyle(fontWeight: FontWeight.w300)),
                TextSpan(text: '낱말 ${idx + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ]), style: const TextStyle(fontSize: 19, color: kInk, letterSpacing: -0.6)),
            ]),
          ),
          _arrow(Icons.chevron_right_rounded, () => setState(() => _load((idx + 1) % kCrossword.length))),
        ]),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _pill(Icons.timer_outlined, _mmss(_elapsed)),
          const SizedBox(width: 8),
          _pill(Icons.check_rounded, '${solved.length} / ${words.length}'),
          if (hints > 0) ...[const SizedBox(width: 8), _pill(Icons.lightbulb_outline_rounded, '힌트 $hints')],
        ]),
        const SizedBox(height: 14),
        // 판
        Center(
          child: LayoutBuilder(builder: (context, box) {
            final side = math.min(box.maxWidth, 420.0);
            final cell = (side - 20) / n;
            return Container(
              width: side,
              height: side,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kRadius),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFC99766), Color(0xFF9E6B3C), Color(0xFFB98552)]),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 4))],
              ),
              child: AnimatedBuilder(
                animation: Listenable.merge([pop, party]),
                builder: (context, _) => Stack(children: [
                  for (var r = 0; r < n; r++)
                    for (var c = 0; c < n; c++)
                      Positioned(
                        left: c * cell,
                        top: r * cell,
                        width: cell,
                        height: cell,
                        child: rows[r][c] == '#' ? _block(cell) : _tile(r, c, cell, selCells),
                      ),
                ]),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),
        // 단서 + 적는 칸
        if (!done)
          AnimatedBuilder(
            animation: shake,
            builder: (context, child) => Transform.translate(offset: Offset(math.sin(shake.value * math.pi * 6) * 8 * (1 - shake.value), 0), child: child),
            child: Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
              padding: const EdgeInsets.fromLTRB(6, 10, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _arrow(Icons.chevron_left_rounded, () => _select((sel - 1 + words.length) % words.length), small: true),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '${w.across ? '가로' : '세로'} ${w.no}  ', style: const TextStyle(fontWeight: FontWeight.w800, color: kBlue)),
                        TextSpan(text: w.clue),
                        TextSpan(text: '  (${w.w.length}글자)', style: const TextStyle(color: kMute, fontSize: 12)),
                      ]), style: const TextStyle(fontSize: 14.5, color: kInk, height: 1.35)),
                    ),
                  ),
                  _arrow(Icons.chevron_right_rounded, () => _select((sel + 1) % words.length), small: true),
                ]),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: TextField(
                          controller: input,
                          focusNode: focus,
                          enabled: !solved.contains(sel),
                          onChanged: _typed,
                          onSubmitted: (_) => _checkWord(),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 2),
                          decoration: InputDecoration(
                            hintText: solved.contains(sel) ? '맞혔어요!' : '여기에 낱말을 적어요',
                            hintStyle: const TextStyle(fontSize: 13.5, color: kMute, fontWeight: FontWeight.w400, letterSpacing: 0),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                            filled: true,
                            fillColor: const Color(0xFFFFFBEF),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: Color(0xFFE5D6B8))),
                            disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: Color(0xFFE5D6B8))),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kBlue)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(width: 64, child: Btn('확인', h: 44, primary: true, onTap: solved.contains(sel) ? null : _checkWord)),
                  ]),
                ),
              ]),
            ),
          ),
        if (done) _doneCard(),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Btn('글자 하나 열기', h: 40, onTap: done ? null : _hint)),
          const SizedBox(width: 8),
          Expanded(child: Btn('틀린 칸 보기', h: 40, onTap: done ? null : _check)),
          const SizedBox(width: 8),
          SizedBox(width: 74, child: Btn('처음부터', h: 40, onTap: _reset)),
        ]),
        const SizedBox(height: 18),
        // 단서 목록
        for (final across in [true, false]) ...[
          MixTitle(across ? '가로' : '세로', '열쇠', size: 14.5),
          const SizedBox(height: 6),
          for (var k = 0; k < words.length; k++)
            if (words[k].across == across)
              InkWell(
                onTap: () => _select(k),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  decoration: BoxDecoration(color: k == sel && !done ? const Color(0xFFFFF3C8) : Colors.transparent, borderRadius: BorderRadius.circular(5)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 22, child: Text('${words[k].no}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF8A6A3A)))),
                    Expanded(
                      child: Text(words[k].clue,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: solved.contains(k) ? kMute : kInk,
                            decoration: solved.contains(k) ? TextDecoration.lineThrough : null,
                            decorationColor: kMute,
                          )),
                    ),
                    if (solved.contains(k)) Text(words[k].w, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue)),
                  ]),
                ),
              ),
          const SizedBox(height: 14),
        ],
      ]),
      if (party.isAnimating) Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: party, builder: (_, __) => CustomPaint(painter: _Confetti(party.value))))),
    ]);
  }

  Widget _doneCard() => Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF6D8), Color(0xFFFFE9A8)]),
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: const Color(0xFFE8C46A)),
          boxShadow: kShadow,
        ),
        child: Column(children: [
          const Text('다 풀었어요!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF6A4300), letterSpacing: -0.6)),
          const SizedBox(height: 4),
          Text('걸린 시간 ${_mmss(took)}${hints > 0 ? ' · 힌트 $hints번' : ' · 힌트 없이!'}', style: const TextStyle(fontSize: 13.5, color: Color(0xFF8A6A3A))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: Btn('결과 복사', h: 42, onTap: () {
                Clipboard.setData(ClipboardData(text: '[니즈콕 가로세로 낱말 ${idx + 1}] ${_mmss(took)} 만에 풀었어요${hints > 0 ? ' (힌트 $hints번)' : ' (힌트 없이)'} 🧩'));
                toast(context, '복사했어요. 단톡방에 자랑해 보세요');
              }),
            ),
            const SizedBox(width: 8),
            Expanded(child: Btn('다음 판', h: 42, primary: true, onTap: () => setState(() => _load((idx + 1) % kCrossword.length)))),
          ]),
        ]),
      );

  Widget _block(double cell) => Padding(
        padding: const EdgeInsets.all(1.2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2E4A3C), Color(0xFF1C2F26)]),
          ),
          child: Center(child: Container(width: cell * 0.16, height: cell * 0.16, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), shape: BoxShape.circle))),
        ),
      );

  Widget _tile(int r, int c, double cell, Set<(int, int)> selCells) {
    final p = (r, c);
    final isSel = selCells.contains(p) && !done;
    final isCur = isSel && _curCell() == p;
    final isLocked = locked.contains(p);
    final isWrong = wrong.contains(p);
    final letter = done ? rows[r][c] : (fill[p] ?? '');
    final inPop = popWord >= 0 && popWord < words.length && words[popWord].cells.contains(p) && pop.isAnimating;
    final s = inPop ? 1 + 0.12 * math.sin(pop.value * math.pi) : 1.0;
    Color bg = const Color(0xFFFFFBEF);
    if (isSel) bg = const Color(0xFFDDF3E6);
    if (isCur) bg = const Color(0xFFFFE58A);
    if (isWrong) bg = const Color(0xFFFFD6D6);
    if (done) bg = Color.lerp(const Color(0xFFFFFBEF), const Color(0xFFFFE9A8), (math.sin(party.value * math.pi * 6 + r + c) + 1) / 2 * (party.isAnimating ? 1 : 0))!;
    return GestureDetector(
      onTap: () => _tapCell(r, c),
      child: Transform.scale(
        scale: s,
        child: Padding(
          padding: const EdgeInsets.all(1.2),
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(3),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 1.5, offset: Offset(0, 1.2))],
            ),
            child: Stack(children: [
              if (numAt[p] != null) Positioned(left: 3, top: 1, child: Text('${numAt[p]}', style: TextStyle(fontSize: math.max(8, cell * 0.2), fontWeight: FontWeight.w700, color: const Color(0xFF9C7A48)))),
              Center(
                child: Text(letter,
                    style: TextStyle(
                      fontSize: cell * 0.46,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      color: isWrong ? const Color(0xFFD03030) : (isLocked || done ? const Color(0xFF17924F) : kInk),
                    )),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  (int, int)? _curCell() {
    final w = words[sel];
    for (final p in w.cells) {
      if ((fill[p] ?? '').isEmpty) return p;
    }
    return null;
  }

  Widget _pill(IconData ic, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE5D6B8))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, size: 14, color: const Color(0xFF8A6A3A)),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
        ]),
      );

  Widget _arrow(IconData ic, VoidCallback onTap, {bool small = false}) => InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: SizedBox(width: small ? 32 : 40, height: small ? 32 : 40, child: Icon(ic, size: small ? 22 : 28, color: const Color(0xFF8A6A3A))),
      );
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter();
  @override
  void paint(Canvas cv, Size s) {
    final r = Offset.zero & s;
    cv.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF4DC), Color(0xFFFBF7EE)]).createShader(r));
    final dot = Paint()..color = const Color(0x14A07840);
    for (var y = 10.0; y < s.height; y += 18) {
      for (var x = 10.0; x < s.width; x += 18) {
        cv.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class _Confetti extends CustomPainter {
  final double t;
  _Confetti(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(5);
    const cols = [Color(0xFFFFC24B), Color(0xFF5ED39A), Color(0xFF5AB2F2), Color(0xFFFF8FA3), Color(0xFFB38CF5)];
    for (var i = 0; i < 90; i++) {
      final x0 = r.nextDouble() * size.width;
      final sp = 0.6 + r.nextDouble() * 0.8;
      final y = -20 + (size.height + 40) * (t * sp) + r.nextDouble() * 60 - 60;
      final x = x0 + math.sin(t * 10 + i) * 18;
      final paint = Paint()..color = cols[i % cols.length].withValues(alpha: (1 - t).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 12 + i);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3.2, paint);
      } else {
        canvas.drawRect(const Rect.fromLTWH(-5, -2.2, 10, 4.4), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Confetti o) => o.t != t;
}
