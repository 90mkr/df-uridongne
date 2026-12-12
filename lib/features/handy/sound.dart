// 편의 도구 5번 — 소음 측정기 (12-13 대표님)
// 마이크 소리 크기로 지금 몇 dB 쯤인지 어림한다. 소리는 휴대폰 안에서 크기만 재고 녹음·저장·전송하지 않는다.
// 참고 앱보다 낫게: 최근 흐름 그래프, 최소·평균·최대, 지금 칸이 어느 수준인지 표에서 짚어 줌, 층간소음 기준 한 줄.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../../core/theme.dart';

// 수준 표 (위에서부터)
const _levels = <(int, String, String)>[
  (30, '~30', '속삭임 · 아주 조용한 방'),
  (40, '30~40', '도서관 · 조용한 집'),
  (55, '40~55', '보통 대화 · 사무실'),
  (70, '55~70', '시끄러운 식당 · 청소기'),
  (85, '70~85', '큰 도로 · 지하철 안'),
  (200, '85~', '공사장 · 공연장 (오래 들으면 귀에 무리)'),
];

class SoundPage extends StatefulWidget {
  const SoundPage({super.key});
  @override
  State<SoundPage> createState() => _SoundPageState();
}

class _SoundPageState extends State<SoundPage> {
  final _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  Timer? _ui;
  bool on = false, denied = false, busy = false;
  double now = 0, shown = 0; // 걸러 낸 dB · 화면에 보이는 값
  double? mn, mx;
  double sum = 0;
  int cnt = 0;
  final hist = <double>[];

  @override
  void dispose() {
    _stop();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (!await _rec.hasPermission()) {
        setState(() {
          denied = true;
          busy = false;
        });
        return;
      }
      final st = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
      _sub = st.listen(_feed);
      _ui = Timer.periodic(const Duration(milliseconds: 150), (_) {
        if (!mounted) return;
        setState(() {
          shown = now;
          hist.add(now);
          if (hist.length > 120) hist.removeAt(0);
          if (now > 0) {
            mn = mn == null ? now : math.min(mn!, now);
            mx = mx == null ? now : math.max(mx!, now);
            sum += now;
            cnt++;
          }
        });
      });
      setState(() {
        on = true;
        denied = false;
      });
    } catch (_) {
      if (mounted) setState(() => denied = true);
    }
    if (mounted) setState(() => busy = false);
  }

  void _feed(Uint8List b) {
    final n = b.length ~/ 2;
    if (n == 0) return;
    final bd = ByteData.sublistView(b);
    var s = 0.0;
    for (var i = 0; i < n; i++) {
      final v = bd.getInt16(i * 2, Endian.little).toDouble();
      s += v * v;
    }
    final rms = math.sqrt(s / n);
    // 마이크 최대치 기준 dB(0 이하) → 어림 소리 크기. 휴대폰 마이크는 조용한 방에서 대략 -60 안팎이라 90을 더함
    final dbfs = rms < 1 ? -90.0 : 20 * math.log(rms / 32768) / math.ln10;
    final db = (dbfs + 90).clamp(0.0, 120.0);
    now += (db - now) * 0.3;
  }

  Future<void> _stop() async {
    _ui?.cancel();
    _ui = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _rec.stop();
    } catch (_) {}
    if (mounted) setState(() => on = false);
  }

  void _reset() => setState(() {
        mn = mx = null;
        sum = 0;
        cnt = 0;
        hist.clear();
      });

  int get _lv {
    for (var i = 0; i < _levels.length; i++) {
      if (shown < _levels[i].$1) return i;
    }
    return _levels.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final lv = _lv;
    final loud = shown >= 85;
    return ListView(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 30), children: [
      // 큰 숫자 + 반원 눈금
      SizedBox(
        height: 190,
        child: CustomPaint(
          painter: _Gauge(on ? shown : 0, loud),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 34),
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(on ? shown.toStringAsFixed(0) : '--', style: TextStyle(fontSize: 58, fontWeight: FontWeight.w800, letterSpacing: -2, height: 1, color: loud ? const Color(0xFFE5483D) : kInk, fontFeatures: const [FontFeature.tabularFigures()])),
                const Padding(padding: EdgeInsets.only(left: 4, bottom: 8), child: Text('dB', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kSub))),
              ]),
            ),
          ),
        ),
      ),
      Text(on ? _levels[lv].$3 : (denied ? '마이크를 허용해야 잴 수 있어요' : '「재기 시작」을 누르세요'), textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: denied ? const Color(0xFFE5483D) : kSub)),
      const SizedBox(height: 16),
      // 최근 흐름
      Container(
        height: 70,
        decoration: BoxDecoration(color: const Color(0xFFF6F8F7), borderRadius: BorderRadius.circular(kRadius)),
        child: CustomPaint(painter: _Graph(List.of(hist))),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _stat('최소', mn)),
        Expanded(child: _stat('평균', cnt == 0 ? null : sum / cnt)),
        Expanded(child: _stat('최대', mx)),
      ]),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: busy ? null : (on ? _stop : _start),
              style: FilledButton.styleFrom(backgroundColor: on ? kInk : kBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius))),
              child: Text(on ? '멈추기' : '재기 시작', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 50,
          child: OutlinedButton(
            onPressed: _reset,
            style: OutlinedButton.styleFrom(side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)), padding: const EdgeInsets.symmetric(horizontal: 18)),
            child: const Text('지우기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
          ),
        ),
      ]),
      const SizedBox(height: 18),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
        child: Column(children: [
          for (final (i, l) in _levels.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: kLine, indent: 14, endIndent: 14),
            Container(
              color: on && i == lv ? const Color(0xFFEFF8F2) : null,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                SizedBox(width: 62, child: Text('${l.$2}dB', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: on && i == lv ? kBlue : kInk))),
                Expanded(child: Text(l.$3, style: TextStyle(fontSize: 12.5, color: on && i == lv ? kInk : kSub, fontWeight: on && i == lv ? FontWeight.w700 : FontWeight.w400))),
              ]),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      const Text(
        '휴대폰 마이크로 어림한 값이라 실제 소음계와 몇 dB 차이가 날 수 있어요. 녹음하거나 저장하지 않아요.\n참고: 아파트 층간소음 기준은 낮 39dB·밤 34dB(1분 평균)이에요.',
        style: TextStyle(fontSize: 11.5, color: kMute, height: 1.5),
      ),
    ]);
  }

  Widget _stat(String t, double? v) => Column(children: [
        Text(t, style: const TextStyle(fontSize: 11.5, color: kMute)),
        const SizedBox(height: 2),
        Text(v == null ? '--' : v.toStringAsFixed(0), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
      ]);
}

// 반원 눈금 (0~120dB)
class _Gauge extends CustomPainter {
  final double db;
  final bool loud;
  _Gauge(this.db, this.loud);
  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width / 2, s.height) - 12;
    final o = Offset(s.width / 2, s.height - 6);
    final rect = Rect.fromCircle(center: o, radius: r);
    final bg = Paint()
      ..color = const Color(0xFFEDF0EE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    c.drawArc(rect, math.pi, math.pi, false, bg);
    final f = (db / 120).clamp(0.0, 1.0);
    if (f > 0) {
      c.drawArc(rect, math.pi, math.pi * f, false, bg..color = loud ? const Color(0xFFE5483D) : kBlue);
    }
  }

  @override
  bool shouldRepaint(_Gauge o) => o.db != db || o.loud != loud;
}

class _Graph extends CustomPainter {
  final List<double> v;
  _Graph(this.v);
  @override
  void paint(Canvas c, Size s) {
    if (v.length < 2) return;
    final p = Path();
    for (var i = 0; i < v.length; i++) {
      final x = s.width * (i + 120 - v.length) / 119;
      final y = s.height - 6 - (s.height - 12) * (v[i] / 120).clamp(0.0, 1.0);
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    c.drawPath(p, Paint()
      ..color = kBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Graph o) => true;
}
