// 비구름 레이더 화면 — 최근 2시간 기상청 레이더를 10분 간격으로 재생
//  앱: 우리 지도(오픈스트리트맵) 위에 빗방울 칸만 반투명으로 다시 그림 + 우리 단지 표시
//  웹 미리보기: 영상 서버가 글자 읽기를 막아 기상청 영상을 우리 단지 둘레로 잘라 보여 줌
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'api.dart';
import '../../core/back_nav.dart';

String _hm(DateTime t) {
  final h = t.hour, m = t.minute.toString().padLeft(2, '0');
  return '${h < 12 ? '오전' : '오후'} ${h % 12 == 0 ? 12 : h % 12}:$m';
}

/// 날씨 상세 안의 레이더 칸 (누르면 크게)
class RadarCard extends StatelessWidget {
  final Complex c;
  final bool wet; // 비 오는 날은 조금 더 크게
  const RadarCard({super.key, required this.c, this.wet = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: floatBox(),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
          child: Row(children: [
            const MixTitle('비구름', '레이더', size: 14),
            const Spacer(),
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RadarPage(c: c))),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(children: [
                  Text('크게 보기', style: TextStyle(fontSize: 12, color: kSub)),
                  Icon(Icons.chevron_right, size: 16, color: kSub),
                ]),
              ),
            ),
          ]),
        ),
        SizedBox(height: wet ? 300 : 230, child: RadarView(c: c, interactive: false, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RadarPage(c: c))))),
      ]),
    );
  }
}

/// 전체 화면 레이더
class RadarPage extends StatelessWidget {
  final Complex c;
  const RadarPage({super.key, required this.c});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        foregroundColor: kInk,
        automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('비구름 레이더'),
      ),
      body: RadarView(c: c, interactive: true),
    );
  }
}

class RadarView extends StatefulWidget {
  final Complex c;
  final bool interactive;
  final VoidCallback? onTap;
  const RadarView({super.key, required this.c, this.interactive = true, this.onTap});
  @override
  State<RadarView> createState() => _RadarViewState();
}

class _RadarViewState extends State<RadarView> {
  List<RadarFrame> frames = [];
  final Map<int, RadarDots?> dots = {};
  int i = 0;
  bool playing = true, loading = true, failed = false;
  Timer? timer;
  int hold = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final f = await radarFrames();
    if (!mounted) return;
    if (f.isEmpty) {
      setState(() {
        loading = false;
        failed = true;
      });
      return;
    }
    setState(() {
      frames = f;
      i = f.length - 1;
    });
    if (!kIsWeb) {
      // 최신 먼저, 나머지는 차례로
      dots[i] = await radarDots(f[i], widget.c.lat, widget.c.lng);
      if (!mounted) return;
      setState(() => loading = false);
      for (var k = 0; k < f.length - 1; k++) {
        dots[k] = await radarDots(f[k], widget.c.lat, widget.c.lng);
        if (!mounted) return;
      }
      if (dots.values.every((d) => d == null)) setState(() => failed = true);
    } else {
      setState(() => loading = false);
    }
    _start();
  }

  void _start() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 550), (_) {
      if (!playing || frames.length < 2) return;
      if (i == frames.length - 1 && hold < 3) {
        hold++; // 지금 화면에서 잠깐 멈춤
        return;
      }
      hold = 0;
      setState(() => i = (i + 1) % frames.length);
    });
  }

  bool get _anyRainNear {
    final d = dots[frames.length - 1];
    if (d == null) return false;
    const dist = Distance();
    final me = LatLng(widget.c.lat, widget.c.lng);
    for (var k = 0; k < d.length; k += 3) {
      if (dist.as(LengthUnit.Kilometer, me, LatLng(d.lat[k], d.lng[k])) < 60) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final me = LatLng(widget.c.lat, widget.c.lng);
    Widget map;
    if (kIsWeb) {
      map = frames.isEmpty ? const SizedBox() : _WebRaw(frames: frames, index: i, me: me);
    } else {
      map = FlutterMap(
        options: MapOptions(
          initialCenter: me,
          initialZoom: widget.interactive ? 8.6 : 8.0,
          minZoom: 6,
          maxZoom: 11,
          interactionOptions: InteractionOptions(
              flags: widget.interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
          onTap: widget.onTap == null ? null : (_, __) => widget.onTap!(),
        ),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'kr.designfeel.dongne'),
          if (frames.isNotEmpty) _DotsLayer(dots: dots[i] ?? dots[frames.length - 1]),
          MarkerLayer(markers: [
            Marker(point: me, width: 90, height: 44, alignment: Alignment.topCenter, child: _Me(widget.c.mine)),
          ]),
          const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap · 기상청')]),
        ],
      );
    }

    return Stack(children: [
      Positioned.fill(child: map),
      if (loading) const Positioned.fill(child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))),
      if (!loading && failed)
        const Positioned.fill(child: Center(child: Text('기상청 레이더 서버가 잠시 응답하지 않아요', style: TextStyle(fontSize: 13, color: kSub)))),
      if (!loading && !failed && !kIsWeb && frames.isNotEmpty && dots.containsKey(frames.length - 1) && !_anyRainNear)
        Positioned(
          top: 10,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(99), boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 8)]),
              child: const Text('우리 동네 가까이엔 비구름이 없어요', style: TextStyle(fontSize: 12.5, color: kInk, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      if (frames.isNotEmpty) Positioned(left: 10, right: 10, bottom: 10, child: _bar()),
    ]);
  }

  Widget _bar() {
    final now = i == frames.length - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10)]),
      child: Row(children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          iconSize: 22,
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: kInk),
          onPressed: () => setState(() => playing = !playing),
        ),
        SizedBox(
          width: 62,
          child: Text(now ? '지금' : _hm(frames[i].t),
              style: TextStyle(fontSize: 12, fontWeight: now ? FontWeight.w800 : FontWeight.w600, color: now ? kBlue : kInk, letterSpacing: -0.3)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: kInk,
              inactiveTrackColor: kLine,
              thumbColor: kInk,
            ),
            child: Slider(
              value: i.toDouble(),
              min: 0,
              max: (frames.length - 1).toDouble().clamp(1, 999),
              onChanged: (v) => setState(() {
                playing = false;
                i = v.round().clamp(0, frames.length - 1);
              }),
            ),
          ),
        ),
        const SizedBox(width: 8),
        const _Legend(),
      ]),
    );
  }
}

// 우리 단지 점 + 이름
class _Me extends StatelessWidget {
  final String t;
  const _Me(this.t);
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: kInk, borderRadius: BorderRadius.circular(99)),
          child: Text(t, style: const TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 3),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: kBlue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)]),
        ),
      ]);
}

// 약 ─ 강 작은 띠 (기상청 색)
class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const Text('약', style: TextStyle(fontSize: 10, color: kSub)),
        const SizedBox(width: 4),
        Container(
          width: 46,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: const LinearGradient(colors: [Color(0xFF00C8FF), Color(0xFF004AF5), Color(0xFF00BE00), Color(0xFFFFDC1F), Color(0xFFD20000), Color(0xFF9300E4)]),
          ),
        ),
        const SizedBox(width: 4),
        const Text('강', style: TextStyle(fontSize: 10, color: kSub)),
      ]);
}

// 빗방울 칸 그리기 (색마다 한 번에)
class _DotsLayer extends StatelessWidget {
  final RadarDots? dots;
  const _DotsLayer({required this.dots});
  @override
  Widget build(BuildContext context) {
    final cam = MapCamera.of(context);
    return IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _DotsPainter(dots, cam)));
  }
}

class _DotsPainter extends CustomPainter {
  final RadarDots? d;
  final MapCamera cam;
  _DotsPainter(this.d, this.cam);

  @override
  void paint(Canvas canvas, Size size) {
    final d = this.d;
    if (d == null || d.length == 0) return;
    // 칸 하나(1.71km)가 화면에서 몇 점인지
    final a = cam.latLngToScreenOffset(cam.center);
    final b = cam.latLngToScreenOffset(LatLng(cam.center.latitude + 1.71 / 111.0, cam.center.longitude));
    final cell = (a - b).distance * 1.12;
    final groups = <int, List<double>>{};
    for (var k = 0; k < d.length; k++) {
      final o = cam.latLngToScreenOffset(LatLng(d.lat[k], d.lng[k]));
      if (o.dx < -cell || o.dy < -cell || o.dx > size.width + cell || o.dy > size.height + cell) continue;
      (groups[d.argb[k]] ??= []).addAll([o.dx, o.dy]);
    }
    for (final e in groups.entries) {
      final p = Paint()
        ..color = Color(e.key).withValues(alpha: 0.62)
        ..strokeWidth = cell
        ..strokeCap = StrokeCap.square;
      canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(e.value), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) => old.d != d || old.cam != cam;
}

// 웹 미리보기: 기상청 영상을 우리 단지 둘레(약 400km)로 잘라 보여 줌
// 12-07 대표님: 재생해도 지도가 고정 — 웹에서는 주소만 바꾸면 그림이 안 바뀌어서,
// 모든 시각 영상을 미리 겹쳐 놓고 지금 시각 한 장만 보이게 함
class _WebRaw extends StatelessWidget {
  final List<RadarFrame> frames;
  final int index;
  final LatLng me;
  const _WebRaw({required this.frames, required this.index, required this.me});
  @override
  Widget build(BuildContext context) {
    final (px, py) = radarPx(me.latitude, me.longitude);
    return LayoutBuilder(builder: (_, box) {
      const span = 320.0; // 영상 칸 수(가로)
      final s = box.maxWidth / span;
      final left = -(px - span / 2) * s, top = -(py - box.maxHeight / s / 2) * s;
      return ClipRect(
        child: Stack(children: [
          for (var k = 0; k < frames.length; k++)
            Positioned(
              key: ValueKey(frames[k].url),
              left: left,
              top: top,
              width: 635 * s,
              height: 620 * s,
              child: Visibility(
                visible: k == index,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: Image.network(frames[k].url, fit: BoxFit.fill, webHtmlElementStrategy: WebHtmlElementStrategy.prefer, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
            ),
          Positioned(left: box.maxWidth / 2 - 45, top: box.maxHeight / 2 - 38, width: 90, height: 44, child: _Me(complex.value?.mine ?? '우리 집')),
        ]),
      );
    });
  }
}
