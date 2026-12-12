// 편의 도구 3번 — 화면 자 (12-13 대표님)
// 화면에 자 눈금을 그려 작은 물건 길이를 잰다. 휴대폰마다 화면 크기가 달라 처음 값은 어림 → 「자 맞추기」로 카드·동전에 맞춰 정확하게.
// 참고 앱보다 낫게: 끌어서 재는 손잡이(길이가 크게 나옴), cm·인치 바꾸기, 신용카드·100원·500원 동전으로 맞추기, 맞춘 값 기억.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/theme.dart';

const _key = 'handy.ruler';

// 화면 1mm 가 몇 점인지 (논리 점) — 안드로이드는 1점이 1/160인치, 웹은 1/96인치로 어림
double get _guess => (kIsWeb ? 96 : 160) / 25.4;

class RulerPage extends StatefulWidget {
  const RulerPage({super.key});
  @override
  State<RulerPage> createState() => _RulerPageState();
}

class _RulerPageState extends State<RulerPage> {
  double pxMm = _guess;
  bool tuned = false; // 직접 맞췄는지
  int mode = 0; // 0 세로 · 1 가로
  bool inch = false;
  double mark = 50; // 재는 손잡이 위치(mm)

  @override
  void initState() {
    super.initState();
    prefGet(_key).then((s) {
      final v = double.tryParse(s ?? '');
      if (v != null && v > 1 && mounted) {
        setState(() {
          pxMm = v;
          tuned = true;
        });
      }
    });
  }

  String _len(double mm) => inch ? '${(mm / 25.4).toStringAsFixed(2)} in' : (mm >= 10 ? '${(mm / 10).toStringAsFixed(1)} cm' : '${mm.toStringAsFixed(0)} mm');

  Future<void> _tune() async {
    final v = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(11))),
      builder: (_) => _Tune(pxMm: pxMm),
    );
    if (v == null) return;
    if (v == 0) {
      prefSet(_key, '');
      setState(() {
        pxMm = _guess;
        tuned = false;
      });
      return;
    }
    prefSet(_key, v.toStringAsFixed(4));
    setState(() {
      pxMm = v;
      tuned = true;
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 0),
          child: BoxTabs(labels: const ['세로 자', '가로 자'], on: mode, height: 38, fontSize: 13, onTap: (i) => setState(() => mode = i)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 8),
          child: Row(children: [
            Expanded(
              child: Text(
                tuned ? '내 휴대폰에 맞춘 눈금이에요' : '어림 눈금이에요 · 정확히 재려면 「자 맞추기」',
                style: TextStyle(fontSize: 11.5, color: tuned ? kSub : const Color(0xFFD9822B), height: 1.3),
              ),
            ),
            _chip(inch ? 'cm로' : '인치로', () => setState(() => inch = !inch)),
            const SizedBox(width: 6),
            _chip('자 맞추기', _tune, on: !tuned),
          ]),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final vert = mode == 0;
            final span = (vert ? box.maxHeight : box.maxWidth) - 2;
            final maxMm = span / pxMm;
            if (mark > maxMm) mark = maxMm * 0.6;
            final at = mark * pxMm;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => setState(() => mark = ((vert ? d.localPosition.dy : d.localPosition.dx) / pxMm).clamp(0, maxMm)),
              onPanUpdate: (d) => setState(() => mark = ((vert ? d.localPosition.dy : d.localPosition.dx) / pxMm).clamp(0, maxMm)),
              child: Stack(children: [
                // 잰 부분 옅게
                Positioned(
                  left: 0,
                  top: 0,
                  width: vert ? box.maxWidth : at,
                  height: vert ? at : box.maxHeight,
                  child: Container(color: const Color(0xFFEFF8F2)),
                ),
                Positioned.fill(child: CustomPaint(painter: _Ticks(pxMm: pxMm, vert: vert, inch: inch))),
                // 손잡이 선
                Positioned(
                  left: vert ? 0 : at - 1,
                  top: vert ? at - 1 : 0,
                  width: vert ? box.maxWidth : 2,
                  height: vert ? 2 : box.maxHeight,
                  child: Container(color: kBlue),
                ),
                // 잰 길이 — 크게
                Positioned(
                  left: vert ? 110 : (at + 12).clamp(0, box.maxWidth - 150),
                  top: vert ? (at - 46).clamp(0, box.maxHeight - 60) : box.maxHeight * 0.55,
                  child: IgnorePointer(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_len(mark), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: kInk, fontFeatures: [FontFeature.tabularFigures()])),
                      Text(vert ? '아래 선을 끌어 길이를 재요' : '선을 옆으로 끌어 길이를 재요', style: const TextStyle(fontSize: 11, color: kMute)),
                    ]),
                  ),
                ),
              ]),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 12),
          child: Text(mode == 0 ? '물건 한쪽 끝을 눈금 0(맨 위)에 맞춰 화면에 올려 두세요.' : '물건 한쪽 끝을 눈금 0(맨 왼쪽)에 맞춰 화면에 올려 두세요.', style: const TextStyle(fontSize: 11.5, color: kMute)),
        ),
      ]);

  Widget _chip(String t, VoidCallback onTap, {bool on = false}) => Material(
        color: on ? kBlue : const Color(0xFFF3F5F4),
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : kInk)),
          ),
        ),
      );
}

class _Ticks extends CustomPainter {
  final double pxMm;
  final bool vert, inch;
  _Ticks({required this.pxMm, required this.vert, required this.inch});

  @override
  void paint(Canvas c, Size s) {
    final line = Paint()
      ..color = kInk
      ..strokeWidth = 1;
    final len = vert ? s.height : s.width;
    final step = inch ? 25.4 / 16 : 1.0; // 인치는 1/16, cm 는 1mm
    final n = (len / (pxMm * step)).floor();
    for (var i = 0; i <= n; i++) {
      final p = i * step * pxMm + 0.5;
      double t;
      String? label;
      if (inch) {
        t = i % 16 == 0 ? 34 : i % 8 == 0 ? 24 : i % 4 == 0 ? 17 : i % 2 == 0 ? 12 : 8;
        if (i % 16 == 0) label = '${i ~/ 16}';
      } else {
        t = i % 10 == 0 ? 34 : i % 5 == 0 ? 22 : 12;
        if (i % 10 == 0) label = '${i ~/ 10}';
      }
      if (vert) {
        c.drawLine(Offset(0, p), Offset(t, p), line);
      } else {
        c.drawLine(Offset(p, 0), Offset(p, t), line);
      }
      if (label != null) {
        final tp = TextPainter(
          text: TextSpan(text: label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          textDirection: TextDirection.ltr,
        )..layout();
        if (vert) {
          tp.paint(c, Offset(t + 5, (p - tp.height / 2).clamp(0, s.height - tp.height)));
        } else {
          tp.paint(c, Offset((p - tp.width / 2).clamp(0, s.width - tp.width), t + 3));
        }
      }
    }
    // 0 쪽 가장자리 선
    final edge = Paint()
      ..color = kInk
      ..strokeWidth = 2;
    if (vert) {
      c.drawLine(Offset.zero, Offset(0, s.height), edge);
    } else {
      c.drawLine(Offset.zero, Offset(s.width, 0), edge);
    }
  }

  @override
  bool shouldRepaint(_Ticks o) => o.pxMm != pxMm || o.vert != vert || o.inch != inch;
}

// ---------------- 자 맞추기: 카드·동전 모양을 실제 물건 크기에 맞춤 ----------------
class _Tune extends StatefulWidget {
  final double pxMm;
  const _Tune({required this.pxMm});
  @override
  State<_Tune> createState() => _TuneState();
}

class _TuneState extends State<_Tune> {
  late double v = widget.pxMm;
  int what = 0; // 0 카드 · 1 100원 · 2 500원
  static const _items = [('신용카드', 53.98), ('100원 동전', 24.0), ('500원 동전', 26.5)]; // 카드는 짧은 쪽(가로) 너비로 맞춤 — 긴 쪽은 화면에 안 들어감

  void _nudge(double d) {
    HapticFeedback.selectionClick();
    setState(() => v = (v + d).clamp(2.0, 20.0));
  }

  @override
  Widget build(BuildContext context) {
    final (name, mm) = _items[what];
    final card = what == 0;
    final w = mm * v;
    final h = card ? 150.0 : w; // 카드는 위쪽 일부만 (너비만 맞추면 됨)
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('자 맞추기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('$name${card ? '를' : '을'} 화면의 모양 위에 올려 보고, 크기가 딱 같아질 때까지 − + 를 눌러 맞춰 주세요.', style: const TextStyle(fontSize: 12.5, color: kSub, height: 1.4)),
          const SizedBox(height: 12),
          BoxTabs(labels: [for (final i in _items) i.$1], on: what, height: 36, fontSize: 12.5, onTap: (i) => setState(() => what = i)),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: Center(
              child: OverflowBox(
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Container(
                  width: w,
                  height: h,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF8F2),
                    border: Border.all(color: kBlue, width: 1),
                    borderRadius: card ? BorderRadius.circular(3.2 * v) : null,
                    shape: card ? BoxShape.rectangle : BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(card ? '카드를 세워 대고\n좌우 너비를 맞춰요' : '${mm}mm', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: kBlue, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _btn('−−', () => _nudge(-0.1)),
            _btn('−', () => _nudge(-0.02)),
            const SizedBox(width: 10),
            _btn('+', () => _nudge(0.02)),
            _btn('++', () => _nudge(0.1)),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            TextButton(onPressed: () => Navigator.pop(context, 0.0), child: const Text('처음 값으로', style: TextStyle(color: kSub, fontSize: 13))),
            const Spacer(),
            FilledButton(
              onPressed: () => Navigator.pop(context, v),
              style: FilledButton.styleFrom(backgroundColor: kBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)), padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12)),
              child: const Text('이대로 저장', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _btn(String t, VoidCallback f) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: SizedBox(
          width: 58,
          height: 44,
          child: OutlinedButton(
            onPressed: f,
            style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius))),
            child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk)),
          ),
        ),
      );
}
