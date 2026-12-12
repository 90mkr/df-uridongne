// 편의 도구 4번 — 수평계 (12-13 대표님)
// 휴대폰 기울기 센서로 바닥에 눕히면 둥근 물방울, 세우면(액자·선반 옆면) 수평선이 나온다 — 놓는 모양을 저절로 알아챔.
// 참고 앱보다 낫게: 세워서 재기, 수평이 맞으면 녹색 + 짧은 진동, 「영점 맞추기」(케이스·바닥 기울기 빼기), 센서 없는 기기 안내.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

const _key = 'handy.level';

class LevelPage extends StatefulWidget {
  const LevelPage({super.key});
  @override
  State<LevelPage> createState() => _LevelPageState();
}

class _LevelPageState extends State<LevelPage> {
  StreamSubscription<AccelerometerEvent>? _sub;
  double x = 0, y = 0, z = 9.8; // 걸러 낸 값
  bool got = false, none = false, wasOk = false;
  double ox = 0, oy = 0, oe = 0; // 영점 (바닥 좌우·앞뒤, 세웠을 때)
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    prefGet(_key).then((s) {
      final p = (s ?? '').split(',');
      if (p.length == 3 && mounted) {
        setState(() {
          ox = double.tryParse(p[0]) ?? 0;
          oy = double.tryParse(p[1]) ?? 0;
          oe = double.tryParse(p[2]) ?? 0;
        });
      }
    });
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
        const k = 0.18; // 떨림 걸러 내기
        if (!got) {
          x = e.x;
          y = e.y;
          z = e.z;
        }
        x += (e.x - x) * k;
        y += (e.y - y) * k;
        z += (e.z - z) * k;
        if (mounted) setState(() => got = true);
      }, onError: (_) {
        if (mounted) setState(() => none = true);
      }, cancelOnError: true);
    } catch (_) {
      none = true;
    }
    _wait = Timer(const Duration(seconds: 3), () {
      if (!got && mounted) setState(() => none = true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _wait?.cancel();
    super.dispose();
  }

  static double _deg(double r) => r * 180 / math.pi;

  bool get flat => z.abs() > 7.0; // 눕힘
  double get roll => _deg(math.atan2(x, z.abs())) - ox; // 좌우
  double get pitch => _deg(math.atan2(y, z.abs())) - oy; // 앞뒤
  // 세웠을 때: 화면 안에서 중력 방향 각도 (가장 가까운 0·90·180·270도에서 얼마나 벗어났나)
  double get edgeRaw {
    final a = _deg(math.atan2(x, y));
    final near = (a / 90).round() * 90;
    return a - near;
  }

  double get edge => edgeRaw - oe;

  void _zero() {
    setState(() {
      if (flat) {
        ox = _deg(math.atan2(x, z.abs()));
        oy = _deg(math.atan2(y, z.abs()));
      } else {
        oe = edgeRaw;
      }
    });
    prefSet(_key, '$ox,$oy,$oe');
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('지금 기울기를 0으로 맞췄어요'), duration: Duration(seconds: 2)));
  }

  void _clear() {
    setState(() => ox = oy = oe = 0);
    prefSet(_key, '0,0,0');
  }

  @override
  Widget build(BuildContext context) {
    if (none) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Text('이 기기에서는 기울기 센서를 쓸 수 없어요.\n휴대폰 앱에서 열어 주세요.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: kSub, height: 1.5)),
        ),
      );
    }
    if (!got) return const Center(child: CircularProgressIndicator(color: kBlue, strokeWidth: 2));
    final f = flat;
    final ok = f ? (roll.abs() < 0.5 && pitch.abs() < 0.5) : edge.abs() < 0.5;
    if (ok && !wasOk) HapticFeedback.mediumImpact();
    wasOk = ok;
    final col = ok ? kBlue : kInk;
    final zeroed = ox != 0 || oy != 0 || oe != 0;
    return ListView(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 30), children: [
      Text(f ? '바닥에 눕혀 재는 중' : '세워서 재는 중 (액자·선반 옆면)', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: kMute)),
      const SizedBox(height: 16),
      AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(painter: f ? _Bubble(roll, pitch, ok) : _Horizon(edge, ok)),
      ),
      const SizedBox(height: 18),
      Text(ok ? '수평이에요' : '기울어졌어요', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: col)),
      const SizedBox(height: 14),
      if (f)
        Row(children: [
          Expanded(child: _val('좌우', roll)),
          const SizedBox(width: 10),
          Expanded(child: _val('앞뒤', pitch)),
        ])
      else
        _val('기울기', edge),
      const SizedBox(height: 18),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        OutlinedButton(
          onPressed: _zero,
          style: OutlinedButton.styleFrom(side: const BorderSide(color: kCardLine), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11)),
          child: const Text('영점 맞추기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
        ),
        if (zeroed) ...[
          const SizedBox(width: 10),
          TextButton(onPressed: _clear, child: const Text('영점 지우기', style: TextStyle(fontSize: 13, color: kSub))),
        ],
      ]),
      const SizedBox(height: 10),
      const Text('케이스나 카메라 볼록이 때문에 조금 기울어 나오면, 평평한 곳에 두고 「영점 맞추기」를 눌러 주세요.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: kMute, height: 1.45)),
    ]);
  }

  Widget _val(String t, double v) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
        child: Column(children: [
          Text(t, style: const TextStyle(fontSize: 12, color: kSub)),
          const SizedBox(height: 2),
          Text('${v >= 0 ? '' : '−'}${v.abs().toStringAsFixed(1)}°', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      );
}

// 바닥에 눕혔을 때: 둥근 물방울 (높은 쪽으로 감)
class _Bubble extends CustomPainter {
  final double roll, pitch;
  final bool ok;
  _Bubble(this.roll, this.pitch, this.ok);
  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2 - 2;
    final o = Offset(s.width / 2, s.height / 2);
    c.drawCircle(o, r, Paint()..color = ok ? const Color(0xFFEAF7EF) : const Color(0xFFF5F7F6));
    final line = Paint()
      ..color = const Color(0xFFD5DDD8)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    c.drawCircle(o, r, line..color = ok ? kBlue : const Color(0xFFC4D3CA));
    line.color = const Color(0xFFD5DDD8);
    c.drawCircle(o, r * 0.5, line);
    c.drawCircle(o, r * 0.12, line);
    c.drawLine(Offset(o.dx - r, o.dy), Offset(o.dx + r, o.dy), line);
    c.drawLine(Offset(o.dx, o.dy - r), Offset(o.dx, o.dy + r), line);
    // 10도 기울면 가장자리까지
    var d = Offset(roll / 10, -pitch / 10); // 오른쪽이 내려가면 x·좌우가 음수 → 물방울은 높은 왼쪽으로
    if (d.distance > 1) d = d / d.distance;
    final b = o + d * (r - r * 0.13);
    c.drawCircle(b, r * 0.13, Paint()..color = ok ? kBlue : const Color(0xFF3B4A42));
    c.drawCircle(b - Offset(r * 0.04, r * 0.04), r * 0.035, Paint()..color = Colors.white.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(_Bubble o) => o.roll != roll || o.pitch != pitch || o.ok != ok;
}

// 세웠을 때: 화면 안에 진짜 수평선을 그림 (휴대폰이 기울면 선이 반대로 기움)
class _Horizon extends CustomPainter {
  final double deg;
  final bool ok;
  _Horizon(this.deg, this.ok);
  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width / 2, s.height / 2);
    final box = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(kRadius));
    c.drawRRect(box, Paint()..color = ok ? const Color(0xFFEAF7EF) : const Color(0xFFF5F7F6));
    c.drawRRect(box, Paint()
      ..color = ok ? kBlue : const Color(0xFFC4D3CA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);
    // 휴대폰 기준 가운데 십자 (옅게)
    final faint = Paint()
      ..color = const Color(0xFFD5DDD8)
      ..strokeWidth = 1;
    c.drawLine(Offset(16, o.dy), Offset(s.width - 16, o.dy), faint);
    c.drawLine(Offset(o.dx, 16), Offset(o.dx, s.height - 16), faint);
    // 진짜 수평선
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(deg * math.pi / 180); // 휴대폰이 시계 방향으로 돌면 각도가 음수 → 선은 반시계로
    final w = s.width * 0.42;
    c.drawLine(Offset(-w, 0), Offset(w, 0), Paint()
      ..color = ok ? kBlue : const Color(0xFF3B4A42)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);
    c.drawCircle(Offset.zero, 5, Paint()..color = ok ? kBlue : const Color(0xFF3B4A42));
    c.restore();
  }

  @override
  bool shouldRepaint(_Horizon o) => o.deg != deg || o.ok != ok;
}
