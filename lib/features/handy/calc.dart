// 편의 도구 7번 — 공학 계산기 (12-13 대표님: 「일반 계산기 말고 공학 계산기」)
// 식을 그대로 적어 가며 계산(괄호·우선순위), 치는 동안 답을 옅게 미리 보여 줌, 2nd 로 역함수, DEG/RAD, Ans, 계산 기록.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

const _histKey = 'handy.calc.hist';

class CalcPage extends StatefulWidget {
  const CalcPage({super.key});
  @override
  State<CalcPage> createState() => _CalcPageState();
}

class _CalcPageState extends State<CalcPage> {
  final toks = <String>[]; // 식 조각 (지우기는 조각 단위)
  bool second = false, deg = true, done = false;
  double ans = 0;
  String? err;
  final hist = <(String, String)>[];

  @override
  void initState() {
    super.initState();
    prefGet(_histKey).then((s) {
      if (s == null || !mounted) return;
      try {
        setState(() => hist.addAll([for (final e in jsonDecode(s) as List) ('${e[0]}', '${e[1]}')]));
      } catch (_) {}
    });
    prefGet('handy.calc.deg').then((s) {
      if (s == 'rad' && mounted) setState(() => deg = false);
    });
  }

  String get expr => toks.join();

  static const _ops = {'+', '−', '×', '÷', '^'};

  void _tap(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      err = null;
      final isNum = RegExp(r'^[0-9.]$').hasMatch(k);
      // = 뒤: 숫자·함수면 새로, 연산자면 앞 답에 이어서
      if (done) {
        done = false;
        if (_ops.contains(k) || k == '!' || k == '%' || k == '²' || k == '³') {
          toks
            ..clear()
            ..add('Ans');
        } else {
          toks.clear();
        }
      }
      if (_ops.contains(k) && k != '−' && toks.isNotEmpty && _ops.contains(toks.last)) {
        toks.removeLast(); // 연산자 바꾸기
      }
      if (isNum && toks.isNotEmpty && RegExp(r'^[0-9.]+$').hasMatch(toks.last)) {
        if (k == '.' && toks.last.contains('.')) return;
        toks[toks.length - 1] = toks.last + k; // 숫자 이어 붙이기
      } else {
        toks.add(k == '.' ? '0.' : k);
      }
      if (second) second = false;
    });
  }

  void _back() => setState(() {
        done = false;
        err = null;
        if (toks.isEmpty) return;
        final l = toks.last;
        if (RegExp(r'^[0-9.]{2,}$').hasMatch(l)) {
          toks[toks.length - 1] = l.substring(0, l.length - 1);
        } else {
          toks.removeLast();
        }
      });

  void _clear() => setState(() {
        toks.clear();
        done = false;
        err = null;
      });

  double? _eval() {
    if (toks.isEmpty) return null;
    try {
      final v = _Parser(expr, deg: deg, ans: ans).parse();
      if (v.isNaN || v.isInfinite) return null;
      return v;
    } catch (_) {
      return null;
    }
  }

  void _equal() {
    if (toks.isEmpty) return;
    final v = _eval();
    setState(() {
      if (v == null) {
        err = '계산할 수 없는 식이에요';
        return;
      }
      final e = expr;
      ans = v;
      hist.insert(0, (e, fmtNum(v)));
      if (hist.length > 40) hist.removeLast();
      prefSet(_histKey, jsonEncode([for (final h in hist) [h.$1, h.$2]]));
      done = true;
    });
  }

  void _showHist() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(11))),
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(kPad, 16, 10, 6),
              child: Row(children: [
                const Text('계산 기록', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const Spacer(),
                if (hist.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(hist.clear);
                      prefSet(_histKey, '[]');
                      Navigator.pop(ctx);
                    },
                    child: const Text('모두 지우기', style: TextStyle(fontSize: 12.5, color: kSub)),
                  ),
              ]),
            ),
            if (hist.isEmpty)
              const Padding(padding: EdgeInsets.all(30), child: Text('아직 기록이 없어요', textAlign: TextAlign.center, style: TextStyle(color: kMute, fontSize: 13)))
            else
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
                  for (final h in hist)
                    InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          toks
                            ..clear()
                            ..add(h.$2.replaceAll(',', ''));
                          done = false;
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: kPad, vertical: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(h.$1, style: const TextStyle(fontSize: 12.5, color: kSub)),
                          Text('= ${h.$2}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                ]),
              ),
            const Padding(padding: EdgeInsets.fromLTRB(kPad, 0, kPad, 10), child: Text('누르면 그 답으로 이어서 계산해요', style: TextStyle(fontSize: 11, color: kMute))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pre = done ? null : _eval();
    final shownExpr = expr.isEmpty ? ' ' : expr;

    // 액정 (12-13 대표님: 계산기 모양처럼) — 옅은 회녹색 액정 + 안쪽 그림자, 글자는 짙은 먹색
    const lcdInk = Color(0xFF1E2A22);
    final lcd = Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB9C7B4), Color(0xFFD3DECD)]),
        border: Border.all(color: const Color(0xFF0E1012), width: 1),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 0, spreadRadius: 3)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _tag(deg ? 'DEG' : 'RAD', () {
            setState(() => deg = !deg);
            prefSet('handy.calc.deg', deg ? 'deg' : 'rad');
          }),
          const SizedBox(width: 6),
          if (second) _tag('2nd', () => setState(() => second = false), on: true),
          const Spacer(),
          GestureDetector(
            onTap: _showHist,
            child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.history_rounded, size: 19, color: Color(0xAA1E2A22))),
          ),
        ]),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Text(shownExpr, style: TextStyle(fontSize: done ? 15 : 21, fontWeight: FontWeight.w600, color: lcdInk.withValues(alpha: done ? 0.65 : 1), letterSpacing: -0.2)),
          ),
        ),
        const SizedBox(height: 2),
        GestureDetector(
          onLongPress: () {
            final v = done ? fmtNum(ans) : (pre == null ? null : fmtNum(pre));
            if (v == null) return;
            Clipboard.setData(ClipboardData(text: v.replaceAll(',', '')));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$v 복사했어요'), duration: const Duration(seconds: 1)));
          },
          child: SizedBox(
            height: 46,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  err ?? (done ? fmtNum(ans) : (pre == null || toks.length < 2 ? (toks.isEmpty ? '0' : ' ') : fmtNum(pre))),
                  style: TextStyle(
                    fontSize: err != null ? 18 : (done ? 40 : 24),
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: err != null ? const Color(0xFFB3261E) : lcdInk.withValues(alpha: done || toks.isEmpty ? 1 : 0.45),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );

    // 공학 단추 — 위 작은 노란 글씨가 2nd 를 누르면 되는 것 (진짜 계산기처럼)
    final s = second;
    final sci = <(String, String, VoidCallback)>[
      ('2nd', '', () => setState(() => second = !second)),
      ('sin', 'sin⁻¹', () => _tap(s ? 'asin(' : 'sin(')),
      ('cos', 'cos⁻¹', () => _tap(s ? 'acos(' : 'cos(')),
      ('tan', 'tan⁻¹', () => _tap(s ? 'atan(' : 'tan(')),
      ('ln', 'eˣ', () => _tap(s ? 'e^(' : 'ln(')),
      ('x²', 'x³', () => _tap(s ? '³' : '²')),
      ('xʸ', '', () => _tap('^')),
      ('√', '∛', () => _tap(s ? '∛(' : '√(')),
      ('log', '10ˣ', () => _tap(s ? '10^(' : 'log(')),
      ('n!', '', () => _tap('!')),
      ('(', '', () => _tap('(')),
      (')', '', () => _tap(')')),
      ('π', 'e', () => _tap(s ? 'e' : 'π')),
      ('1/x', '', () => _tap('^(−1)')),
      ('Ans', '', () => _tap('Ans')),
    ];
    final pad = <(String, VoidCallback, int)>[
      ('AC', _clear, 2), ('⌫', _back, 2), ('%', () => _tap('%'), 1), ('÷', () => _tap('÷'), 1),
      ('7', () => _tap('7'), 0), ('8', () => _tap('8'), 0), ('9', () => _tap('9'), 0), ('×', () => _tap('×'), 1),
      ('4', () => _tap('4'), 0), ('5', () => _tap('5'), 0), ('6', () => _tap('6'), 0), ('−', () => _tap('−'), 1),
      ('1', () => _tap('1'), 0), ('2', () => _tap('2'), 0), ('3', () => _tap('3'), 0), ('+', () => _tap('+'), 1),
      ('EXP', () => _tap('×10^('), 1), ('0', () => _tap('0'), 0), ('.', () => _tap('.'), 0), ('=', _equal, 3),
    ];

    // 12-13 대표님 화면: 몸체 테두리(1점씩)만큼 자리가 모자라 단추가 한 줄씩 밀리고 아래가 잘림
    // → 몸체 안쪽에서 실제 남은 너비·높이를 재서 단추 크기를 정함
    const gap = 7.0, inner = 12.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kPad, 2, kPad, 12),
      child: Container(
        // 몸체: 짙은 먹색 플라스틱 + 둥근 모서리 + 테두리 빛
        padding: const EdgeInsets.fromLTRB(inner, 10, inner, inner),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A3F45), Color(0xFF24282C)]),
          border: Border.all(color: const Color(0xFF50565D), width: 1),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16)],
        ),
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final sw = ((w - gap * 4) / 5).floorToDouble();
          final nw = ((w - gap * 3) / 4).floorToDouble();
          // 이름표 26 + 6 + 액정 약 120 + 위아래 여백 → 남은 높이로 단추 높이
          final avail = box.maxHeight - 26 - 6 - 124 - 12 - 10;
          final sh = ((avail - gap * 7) * 0.36 / 3).clamp(30.0, 46.0).floorToDouble();
          final nh = ((avail - gap * 7 - sh * 3) / 5).clamp(34.0, 62.0).floorToDouble();
          return Column(children: [
            // 이름표 + 태양 전지판
            SizedBox(
              height: 26,
              child: Row(children: [
                const Text('NEEDZKOK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: Color(0xFFD9DEE3))),
                const SizedBox(width: 6),
                const Text('공학 계산기', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Color(0xFF9AA2AA))),
                const Spacer(),
                Container(
                  width: 74,
                  height: 16,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: const Color(0xFF15171A), borderRadius: BorderRadius.circular(3)),
                  child: Row(children: [
                    for (var k = 0; k < 4; k++) ...[
                      if (k > 0) const SizedBox(width: 2),
                      Expanded(child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(1), gradient: const LinearGradient(colors: [Color(0xFF3B2F2A), Color(0xFF55443B)])))),
                    ],
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            lcd,
            const Spacer(),
            Wrap(spacing: gap, runSpacing: gap, children: [
              for (final b in sci) _Key(b.$1, b.$3, w: sw, h: sh, kind: b.$1 == '2nd' ? (second ? 5 : 4) : 4, alt: b.$2),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: gap, runSpacing: gap, children: [
              for (final b in pad) _Key(b.$1, b.$2, w: nw, h: nh, kind: b.$3),
            ]),
          ]);
        }),
      ),
    );
  }

  Widget _tag(String t, VoidCallback f, {bool on = false}) => GestureDetector(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: on ? const Color(0xFF1E2A22) : Colors.transparent, borderRadius: BorderRadius.circular(3), border: Border.all(color: const Color(0x991E2A22))),
          child: Text(t, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5, color: on ? const Color(0xFFD3DECD) : const Color(0xFF1E2A22))),
        ),
      );
}

/// 계산기 단추 한 개 — 위는 밝고 아래로 어두운 입체 + 아래 그림자, 누르면 쑥 들어감
/// kind: 0 숫자 · 1 연산자 · 2 지우기(주황) · 3 = (녹색) · 4 공학(짙은 회색) · 5 켜진 2nd(노랑)
class _Key extends StatefulWidget {
  final String t, alt;
  final VoidCallback onTap;
  final double w, h;
  final int kind;
  const _Key(this.t, this.onTap, {required this.w, required this.h, this.kind = 0, this.alt = ''});
  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool down = false;

  @override
  Widget build(BuildContext context) {
    final (top, bot, edge, fg) = switch (widget.kind) {
      0 => (const Color(0xFFF7F8F9), const Color(0xFFDDE1E5), const Color(0xFF9EA5AC), const Color(0xFF1C1F22)),
      1 => (const Color(0xFF6B737B), const Color(0xFF545B62), const Color(0xFF2E3236), Colors.white),
      2 => (const Color(0xFFF59A52), const Color(0xFFE07B2E), const Color(0xFF8E4A15), Colors.white),
      3 => (const Color(0xFF2DB86A), kBlue, const Color(0xFF0D5A30), Colors.white),
      5 => (const Color(0xFFFFD86B), const Color(0xFFF2C140), const Color(0xFF8C6A12), const Color(0xFF2A2210)),
      _ => (const Color(0xFF4A5057), const Color(0xFF3A3F45), const Color(0xFF15171A), const Color(0xFFF1F3F5)),
    };
    final lift = down ? 1.0 : 3.0;
    final small = widget.kind >= 4;
    return GestureDetector(
      onTapDown: (_) => setState(() => down = true),
      onTapCancel: () => setState(() => down = false),
      onTapUp: (_) {
        setState(() => down = false);
        widget.onTap();
      },
      child: SizedBox(
        width: widget.w,
        height: widget.h,
        child: Stack(children: [
          // 단추 옆면(두께)
          Positioned(left: 0, right: 0, top: 3, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(8)))),
          // 단추 윗면
          AnimatedPositioned(
            duration: const Duration(milliseconds: 60),
            left: 0,
            right: 0,
            top: 3 - lift + (down ? 2 : 0),
            bottom: lift - (down ? 0 : 0),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: down ? [bot, bot] : [top, bot]),
              ),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (widget.alt.isNotEmpty)
                  Text(widget.alt, style: const TextStyle(fontSize: 8.5, height: 1, fontWeight: FontWeight.w700, color: Color(0xFFF2C140))),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(widget.t, style: TextStyle(fontSize: small ? 14 : (widget.kind == 0 ? 22 : 20), height: 1.15, fontWeight: widget.kind == 0 ? FontWeight.w600 : FontWeight.w700, color: fg)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 보기 좋은 숫자: 유효숫자 12자리, 천 단위 쉼표, 아주 크거나 작으면 ×10^
String fmtNum(double v) {
  if (v == 0) return '0';
  final a = v.abs();
  if (a >= 1e15 || a < 1e-9) {
    final s = v.toStringAsExponential(8);
    final p = s.split('e');
    final m = p[0].contains('.') ? p[0].replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '') : p[0];
    return '$m×10^${int.parse(p[1])}';
  }
  var s = double.parse(v.toStringAsPrecision(12)).toString();
  if (s.contains('e')) s = v.toStringAsFixed(12);
  if (s.contains('.')) s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  final neg = s.startsWith('-');
  if (neg) s = s.substring(1);
  final parts = s.split('.');
  final i = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${neg ? '-' : ''}$i${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// 식 읽기 (재귀 하강) — 덧뺄셈 < 곱나눗셈(생략된 곱셈 포함) < 부호 < 거듭제곱 < 뒤붙이(! % ² ³)
class _Parser {
  final String s;
  final bool deg;
  final double ans;
  int i = 0;
  _Parser(this.s, {required this.deg, required this.ans});

  static const _funcs = ['asin(', 'acos(', 'atan(', 'sin(', 'cos(', 'tan(', 'ln(', 'log(', '√(', '∛('];

  double parse() {
    final v = _sum();
    if (i < s.length) throw const FormatException('남은 글자');
    return v;
  }

  bool _eat(String t) {
    if (s.startsWith(t, i)) {
      i += t.length;
      return true;
    }
    return false;
  }

  double _sum() {
    var v = _prod();
    while (i < s.length) {
      if (_eat('+')) {
        v += _prod();
      } else if (_eat('−')) {
        v -= _prod();
      } else {
        break;
      }
    }
    return v;
  }

  bool _startsValue() {
    if (i >= s.length) return false;
    final c = s[i];
    return RegExp(r'[0-9.(πe√∛]').hasMatch(c) || s.startsWith('Ans', i) || _funcs.any((f) => s.startsWith(f, i));
  }

  double _prod() {
    var v = _unary();
    while (i < s.length) {
      if (_eat('×')) {
        v *= _unary();
      } else if (_eat('÷')) {
        final d = _unary();
        if (d == 0) throw const FormatException('0으로 나눔');
        v /= d;
      } else if (_startsValue()) {
        v *= _unary(); // 2π, 3(4), 2sin(30) 처럼 곱하기 생략
      } else {
        break;
      }
    }
    return v;
  }

  double _unary() {
    if (_eat('−')) return -_unary();
    if (_eat('+')) return _unary();
    return _pow();
  }

  double _pow() {
    final b = _post();
    if (_eat('^')) {
      final e = _unary(); // 오른쪽부터 (2^3^2 = 2^9)
      return math.pow(b, e).toDouble();
    }
    return b;
  }

  double _post() {
    var v = _prim();
    while (i < s.length) {
      if (_eat('!')) {
        v = _fact(v);
      } else if (_eat('%')) {
        v /= 100;
      } else if (_eat('²')) {
        v = v * v;
      } else if (_eat('³')) {
        v = v * v * v;
      } else {
        break;
      }
    }
    return v;
  }

  // 닫는 괄호가 빠졌으면 끝에서 저절로 닫아 줌
  double _group() {
    final v = _sum();
    _eat(')');
    return v;
  }

  double _rad(double x) => deg ? x * math.pi / 180 : x;
  double _back(double x) => deg ? x * 180 / math.pi : x;

  double _prim() {
    final m = RegExp(r'[0-9]*\.?[0-9]+|[0-9]+\.').matchAsPrefix(s, i);
    if (m != null) {
      i = m.end;
      return double.parse(m.group(0)!);
    }
    if (_eat('(')) return _group();
    if (_eat('π')) return math.pi;
    if (_eat('Ans')) return ans;
    if (_eat('asin(')) return _back(math.asin(_group()));
    if (_eat('acos(')) return _back(math.acos(_group()));
    if (_eat('atan(')) return _back(math.atan(_group()));
    if (_eat('sin(')) return _clean(math.sin(_rad(_group())));
    if (_eat('cos(')) return _clean(math.cos(_rad(_group())));
    if (_eat('tan(')) {
      final a = _rad(_group());
      if (_clean(math.cos(a)) == 0) throw const FormatException('tan 90');
      return _clean(math.tan(a));
    }
    if (_eat('ln(')) return math.log(_group());
    if (_eat('log(')) return math.log(_group()) / math.ln10;
    if (_eat('√(')) return math.sqrt(_group());
    if (_eat('∛(')) {
      final v = _group();
      return v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();
    }
    if (_eat('e')) return math.e;
    throw FormatException('모르는 글자', s, i);
  }

  // sin(180) 이 1.2e-16 처럼 나오는 것 정리
  static double _clean(double v) => v.abs() < 1e-12 ? 0 : v;

  static double _fact(double v) {
    if (v < 0 || v != v.roundToDouble() || v > 170) throw const FormatException('계승');
    var r = 1.0;
    for (var k = 2; k <= v; k++) {
      r *= k;
    }
    return r;
  }
}
