// 단지 홈 맨 위 「날씨 하늘 띠」 (대표님 12-06)
//  ─ 휴대폰 날씨 앱 윗부분처럼, 지금 시각(해 뜨고 지는 시각 기준)과 날씨에 맞춰 하늘이 바뀐다.
//  ─ 그림은 앱이 직접 그림: 하늘색 → 해·달·별 → 말랑한 입체 구름 → 비·눈·번개 → 언덕과 불규칙한 나무.
//  ─ 12-06 밤 대표님: 하늘과 땅을 나눔. 하늘은 낮 흰색·밤 짙은 청록 두 가지,
//    땅은 단지 그림 10장(봄·여름·가을·겨울 낮밤 + 눈 온 날 낮밤, assets/icons/w/land_*.webp).
//    해·달·별·구름·비·눈·번개는 그 위에 앱이 그림. 그림을 못 읽으면 예전 언덕·나무로 그림.
//  ─ 위에 단지 이름 · 기온 옆 날씨 · 알림판 한 줄 · 작은 칩(미세먼지·자외선·일몰·강수).
//  ─ 움직임은 화면이 보일 때만, 초당 30장으로 가볍게.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/data.dart';
import 'api.dart';
import 'feature.dart' show weatherBrief;

// 확인용: 크롬 주소 뒤 ?hour=17.9 처럼 붙이면 그 시각 하늘로 (12-14 노을 확인)
final double? _testHour = double.tryParse(Uri.base.queryParameters['hour'] ?? '');

const kBandHeight = 246.0; // 12-06 대표님: 위 여백 넉넉히 (+34) · 단지 그림 자리 (+26)

// 12-12 대표님: 밤에 홈 머리 줄(흰 바탕)과 하늘 띠 사이 경계 → 하늘 맨 위 색과 글자 밝기를 머리 줄에 알려 줌
// (색, 밝은 하늘인지) — 하늘 띠가 없으면 null
final bandSky = ValueNotifier<(Color, bool)?>(null);

class WeatherBand extends StatefulWidget {
  final Complex c;
  final Widget place; // 단지 이름 줄 (누르면 단지 정보)
  final Widget message; // 알림판 한 줄 (돌아가며)
  final VoidCallback onOpen; // 날씨 화면 열기
  const WeatherBand({super.key, required this.c, required this.place, required this.message, required this.onOpen});
  @override
  State<WeatherBand> createState() => _WeatherBandState();
}

class _WeatherBandState extends State<WeatherBand> with SingleTickerProviderStateMixin {
  Weather? w;
  late final Ticker _ticker;
  final _clock = _Clock();
  final _sky = _SkyModel();
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    w = cachedWeather(widget.c);
    _apply();
    weatherFor(widget.c).then((v) {
      if (mounted && v != null) setState(() {
        w = v;
        _apply();
      });
    });
    _ticker = createTicker((e) => _clock.tick(e))..start();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(_apply);
    });
    _clock.addListener(_pub);
  }

  // 하늘 맨 위 색을 머리 줄로 (조금이라도 바뀌었을 때만)
  void _pub() {
    final (top, _) = _sky.skyColors();
    final col = _col(top);
    final lite = _sky.lite;
    final cur = bandSky.value;
    if (cur == null || cur.$2 != lite || (cur.$1.r - col.r).abs() > 0.004 || (cur.$1.g - col.g).abs() > 0.004 || (cur.$1.b - col.b).abs() > 0.004) {
      bandSky.value = (col, lite);
    }
  }

  void _apply() {
    final now = DateTime.now();
    final sun = sunTimes(widget.c.lat, widget.c.lng, now);
    _sky.sunrise = sun.$1;
    _sky.sunset = sun.$2;
    _sky.setHour(_testHour ?? now.hour + now.minute / 60);
    _sky.setWeather(w);
  }

  @override
  void dispose() {
    _clock.removeListener(_pub);
    bandSky.value = null;
    _ticker.dispose();
    _minute?.cancel();
    _clock.dispose();
    super.dispose();
  }

  InlineSpan _tip() {
    final x = w;
    // 12-19 수정 지시서 2-6: 위 줄(최고·최저 자리)에 이미 「날씨를 불러오고 있어요」가 나오니 여기선 비움 (두 번 겹치지 않게)
    if (x == null || x.temp == null) return const TextSpan(text: '');
    final b = weatherBrief(x, DateTime.now());
    // 12-06 대표님: 기온·날씨는 바로 위에 크게 나오니 한마디 앞 「12° 흐림」은 뺌
    final temp = RegExp(r'^-?\d+°');
    if (temp.hasMatch(b.bold.trim()) && b.hot == skyText(x.sky)) {
      final t = b.rest.replaceFirst(RegExp(r'^\s*·\s*'), '');
      return TextSpan(text: t.isNotEmpty ? t : b.sub.split(' · ').first);
    }
    final subs = b.sub.split(' · ').where((e) => e.isNotEmpty && !temp.hasMatch(e.trim())).toList();
    return TextSpan(children: [
      TextSpan(text: b.bold, style: const TextStyle(fontWeight: FontWeight.w700)),
      if (b.hot.isNotEmpty) TextSpan(text: b.hot, style: const TextStyle(fontWeight: FontWeight.w700)),
      TextSpan(text: b.rest.isNotEmpty ? b.rest : (subs.isNotEmpty ? ' · ${subs.first}' : '')),
    ]);
  }

  String _hm(double h) {
    final m = (h * 60).round() % 1440;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  List<(String, String)> _chips() {
    final x = w;
    if (x == null) return const [];
    const gt = ['', '좋음', '보통', '나쁨', '매우 나쁨'];
    final now = DateTime.now();
    final h = now.hour + now.minute / 60;
    final day = h >= _sky.sunrise && h < _sky.sunset;
    final out = <(String, String)>[];
    final g = x.dust?.worst ?? 0;
    if (g > 0) out.add(('미세먼지', gt[g]));
    if (day && x.uv != null) {
      final u = x.uv!;
      out.add(('자외선', u < 3 ? '낮음' : u < 6 ? '보통' : u < 8 ? '높음' : u < 11 ? '매우 높음' : '위험'));
    }
    if (!day) out.add(('일출', _hm(_sky.sunrise)));
    if (day && h < _sky.sunset) out.add(('일몰', _hm(_sky.sunset)));
    final tm = x.tomorrow;
    if (tm != null && tm.min != null && tm.max != null && (!day || out.length < 3)) out.add(('내일', '최고 ${tm.max!.round()}° · 최저 ${tm.min!.round()}°')); // 12-19 수정 지시서 2-9: 어느 쪽이 최고인지 알게
    final td = x.today;
    if (td != null) out.add(('강수', '${td.pop}%'));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final lite = _sky.lite;
    final ink = lite ? const Color(0xFF17324D) : Colors.white;
    final shadow = lite ? null : const [Shadow(color: Color(0x2E00304F), blurRadius: 8)];
    final x = w;
    final td = x?.today;
    final hl = x == null
        ? '날씨를 불러오고 있어요'
        : [
            if (td?.max != null) '최고 ${td!.max!.round()}°',
            if (td?.min != null) '최저 ${td!.min!.round()}°',
            if (x.feels != null) '체감 ${x.feels!.round()}°',
          ].join(' · ').replaceFirst('° · 최저', '° / 최저');
    final chipBg = lite ? Colors.white.withValues(alpha: 0.88) : const Color(0x33103A36);
    final chipLine = lite ? const Color(0x2417324D) : Colors.white.withValues(alpha: 0.35); // 흰 낮 하늘에선 옅은 회색 테두리
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onOpen,
      child: SizedBox(
        height: kBandHeight,
        child: Stack(children: [
          Positioned.fill(
            // 12-06 대표님: 구름이 띠 밖(머리 줄)으로 튀어나오던 것 — 띠 안으로 자름
            child: ClipRect(child: RepaintBoundary(child: CustomPaint(painter: _BandPainter(_sky, _clock)))),
          ),
          Positioned(
            left: 20,
            right: 20,
            top: 40, // 12-12 대표님: 위가 답답해 내렸던 것(48)이 칩과 겹쳐 → 40, 칩 줄은 내용 밑에 따라붙음 (12-11엔 칩이 아파트에 닿아 위로 올렸었음)
            child: DefaultTextStyle(
              style: TextStyle(color: ink, shadows: shadow, fontFamily: DefaultTextStyle.of(context).style.fontFamily),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Text(x?.temp == null ? '-°' : '${x!.temp!.round()}°',
                      style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w200, height: 1.0, letterSpacing: -2)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(x == null ? '' : skyText(x.sky), maxLines: 1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.2)),
                      Text(hl, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.3, color: ink.withValues(alpha: 0.9))),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                // 12-06 대표님: 우산·옷차림 같은 날씨 한마디 한 줄 (다른 소식은 아래 알림판)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0x8C1E2A40), borderRadius: BorderRadius.circular(6)),
                  child: Text.rich(_tip(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Colors.white, height: 1.3, letterSpacing: -0.3, shadows: [])),
                ),
                // 12-12 대표님(폴드7 겹침): 칩 줄을 고정 자리 말고 한마디 바로 밑에 붙임 — 어느 폰·글자 크기에서도 겹치지 않게
                const SizedBox(height: 8),
                SizedBox(
                  height: 24,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(children: [
                      for (final (k, v) in _chips())
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: chipLine)),
                          child: Text.rich(
                            TextSpan(children: [TextSpan(text: '$k '), TextSpan(text: v, style: const TextStyle(fontWeight: FontWeight.w700))]),
                            style: TextStyle(fontSize: 11, color: ink, height: 1.2, shadows: const []),
                          ),
                        ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------- 날씨 화면 맨 위 하늘 (홈 띠와 같은 하늘·땅) ----------------
// 12-07 대표님: 날씨 화면 위쪽도 홈처럼 시각·날씨·계절 따라 바뀌게
class SkyScene extends StatefulWidget {
  final Complex c;
  final Weather? w;
  final double height;
  final Widget Function(BuildContext context, bool lite) builder; // lite = 밝은 하늘(글자 진하게)
  const SkyScene({super.key, required this.c, required this.w, required this.height, required this.builder});
  @override
  State<SkyScene> createState() => _SkySceneState();
}

class _SkySceneState extends State<SkyScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _clock = _Clock();
  final _sky = _SkyModel();
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    _apply();
    _ticker = createTicker((e) => _clock.tick(e))..start();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(_apply);
    });
  }

  @override
  void didUpdateWidget(SkyScene old) {
    super.didUpdateWidget(old);
    if (old.w != widget.w) _apply();
  }

  void _apply() {
    final now = DateTime.now();
    final sun = sunTimes(widget.c.lat, widget.c.lng, now);
    _sky.sunrise = sun.$1;
    _sky.sunset = sun.$2;
    _sky.setHour(_testHour ?? now.hour + now.minute / 60);
    _sky.setWeather(widget.w);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _minute?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.height,
        child: Stack(children: [
          Positioned.fill(child: IgnorePointer(child: ClipRect(child: RepaintBoundary(child: CustomPaint(painter: _BandPainter(_sky, _clock)))))),
          Positioned.fill(child: widget.builder(context, _sky.lite)),
        ]),
      );
}

// ---------------- 해 뜨고 지는 시각 (한국 표준시, 시간 단위 소수) ----------------
(double, double) sunTimes(double lat, double lng, DateTime d) {
  final n = d.difference(DateTime(d.year, 1, 1)).inDays + 1;
  const rad = math.pi / 180;
  final decl = 23.44 * math.sin(2 * math.pi * (284 + n) / 365) * rad;
  final b = 2 * math.pi * (n - 81) / 364;
  final eot = 9.87 * math.sin(2 * b) - 7.53 * math.cos(b) - 1.5 * math.sin(b); // 분
  final noon = 12 - (lng - 135) / 15 - eot / 60;
  final la = lat * rad;
  var c = (math.sin(-0.833 * rad) - math.sin(la) * math.sin(decl)) / (math.cos(la) * math.cos(decl));
  c = c.clamp(-1.0, 1.0);
  final hh = math.acos(c) / rad / 15;
  return (noon - hh, noon + hh);
}

// ---------------- 움직임 시계 (초당 30장) ----------------
class _Clock extends ChangeNotifier {
  Duration last = Duration.zero;
  double t = 0, dt = 0;
  void tick(Duration e) {
    final d = (e - last).inMicroseconds / 1e6;
    if (d < 1 / 31) return;
    last = e;
    dt = math.min(0.05, d);
    t = e.inMicroseconds / 1e6;
    notifyListeners();
  }
}

// ---------------- 하늘 모양 (시각·날씨) ----------------
typedef _C = List<double>;
_C _mix(_C a, _C b, double t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
Color _col(_C c, [double a = 1]) => Color.fromRGBO(c[0].round().clamp(0, 255), c[1].round().clamp(0, 255), c[2].round().clamp(0, 255), a.clamp(0.0, 1.0));
double _cl(double x) => x.clamp(0.0, 1.0);
double _sm(double e0, double e1, double x) {
  final t = _cl((x - e0) / (e1 - e0));
  return t * t * (3 - 2 * t);
}

double _lum(_C c) => c[0] * 0.3 + c[1] * 0.59 + c[2] * 0.11;

class _Params {
  final double cl, gr, rain, snow, st;
  const _Params(this.cl, this.gr, this.rain, this.snow, this.st);
}

_Params _paramsFor(Weather? w) {
  if (w == null) return const _Params(3, 0.1, 0, 0, 0);
  final storm = w.alert != null && (w.alert!.kind.contains('뇌') || w.alert!.kind.contains('천둥')) ? 1.0 : 0.0;
  return switch (w.sky) {
    Sky.clear => const _Params(0.45, 0, 0, 0, 0),
    Sky.partly => const _Params(4, 0.05, 0, 0, 0),
    Sky.cloudy => const _Params(8, 0.34, 0, 0, 0),
    Sky.overcast => const _Params(10, 0.5, 0, 0, 0),
    Sky.rain => _Params(10, storm > 0 ? 0.68 : 0.55, storm > 0 ? 140 : 90, 0, storm),
    Sky.shower => _Params(10, 0.62, 130, 0, storm),
    Sky.snow => const _Params(9, 0.32, 0, 70, 0),
    Sky.sleet => const _Params(10, 0.45, 50, 35, 0),
  };
}

class _SkyModel {
  double sunrise = 6.6, sunset = 18.3;
  double hour = 12; // 실제 시각
  double canon = 12; // 기준 시각표 위 자리
  _Params target = const _Params(3, 0.1, 0, 0, 0);
  // 지금 값 (부드럽게 따라감)
  double cl = 3, gr = 0.1, rain = 0, snow = 0, st = 0;
  bool get snowLand => target.snow > 0; // 지금 눈(진눈깨비 포함)이 오면 눈 덮인 땅
  bool first = true;

  void setHour(double h) {
    hour = h;
    final sr = sunrise, ss = sunset;
    if (h < sr) {
      canon = h * (6.6 / sr);
    } else if (h < ss) {
      canon = 6.6 + (h - sr) * (18.3 - 6.6) / (ss - sr);
    } else {
      canon = 18.3 + (h - ss) * (24 - 18.3) / (24 - ss);
    }
  }

  void setWeather(Weather? w) {
    target = _paramsFor(w);
    if (first) {
      cl = target.cl;
      gr = target.gr;
      rain = target.rain;
      snow = target.snow;
      st = target.st;
      first = false;
    }
  }

  void step(double dt) {
    final k = math.min(1.0, dt * 2.2);
    cl += (target.cl - cl) * k;
    gr += (target.gr - gr) * k;
    rain += (target.rain - rain) * k;
    snow += (target.snow - snow) * k;
    st += (target.st - st) * k;
  }

  double get dl => _sm(6.1, 7.1, canon) * (1 - _sm(17.8, 18.8, canon)); // 낮 정도 0~1 (해 뜨고 질 때 앞뒤 30분쯤 바뀜)
  double get ss => (math.max(0.0, 1 - (canon - 18.2).abs() / 1.1) + math.max(0.0, 1 - (canon - 6.4).abs()) * 0.7) * (1 - gr);

  (_C, _C) skyColors() {
    // 12-06 대표님: 낮은 흰 하늘, 밤은 짙은 청록 (흐리면 낮엔 아주 옅은 회색, 밤엔 회청록)
    final d = dl;
    // 12-11 대표님: 낮엔 위쪽이 머리 줄과 똑같은 흰색이라 경계가 안 생기고, 땅(지평선) 쪽으로 내려올수록
    //  아주 옅은 하늘색이 살짝 (디자인필에서 회색 대신 쓰던 연한 하늘색 느낌) — 흐린 날도 위는 흰색, 아래만 조금 잿빛 하늘색
    const dayTop = <double>[255, 255, 255];
    final dayBot = _mix(<double>[234, 243, 251], <double>[232, 237, 243], gr);
    final nightTop = _mix(<double>[13, 43, 46], <double>[34, 46, 50], gr);
    final nightBot = _mix(<double>[29, 74, 68], <double>[56, 70, 70], gr);
    var top = _mix(nightTop, dayTop, d), bot = _mix(nightBot, dayBot, d);
    // 12-14 대표님: 해가 질 때 해만 움직이지 말고 하늘이 노을로 벌겋게 — 해 질 녘엔 지평선이 주황·다홍, 위는 복숭아빛,
    //  해가 넘어가면 위부터 보랏빛으로 식어 감. 아침(해 뜰 녘)은 더 옅은 분홍·살구빛. 흐리면 약하게(ss 에 이미 반영)
    final s = _cl(ss);
    if (s > 0.01) {
      final eve = canon > 12;
      final late = eve ? _sm(18.2, 19.0, canon) : 0.0; // 해가 넘어간 뒤
      final sTop = eve ? _mix(<double>[255, 212, 184], <double>[118, 96, 150], late) : <double>[255, 226, 214];
      final sBot = eve ? _mix(<double>[255, 146, 88], <double>[220, 96, 96], late) : <double>[255, 196, 160];
      // 12-14 대표님: 왼쪽은 평소 하늘 그대로, 해 지는 오른쪽만 붉게 → 하늘 전체엔 아주 옅게만 (오른쪽은 그리기에서 따로)
      top = _mix(top, sTop, s * (eve ? 0.12 : 0.1));
      bot = _mix(bot, sBot, s * (eve ? 0.18 : 0.15));
    }
    return (top, bot);
  }

  // 하늘이 밝으면 글자를 남색으로
  bool get lite {
    final (t, b) = skyColors();
    final mid = _mix(t, b, 0.45);
    return _lum(mid) > 168;
  }
}

// ---------------- 그림 ----------------
class _Tree {
  final double x, y, rx, ry;
  final int c;
  final bool bush;
  const _Tree(this.x, this.y, this.rx, this.ry, this.c, {this.bush = false});
}

class _Cloud {
  double x;
  final double y, s, v, d; // d = 깊이 (0 멀리 · 1 가까이)
  final int k, rank; // rank = 구름이 적은 날 먼저 나오는 순서
  _Cloud(this.x, this.y, this.s, this.v, this.k, this.d, this.rank);
}

class _Drop {
  double x, y;
  final double s, v;
  _Drop(this.x, this.y, this.s, this.v);
}

class _Flake {
  double x, y;
  final double r, v, p;
  _Flake(this.x, this.y, this.r, this.v, this.p);
}

class _Star {
  final double x, y, r, p;
  const _Star(this.x, this.y, this.r, this.p);
}

class _Scene {
  final double w, h;
  final List<_Cloud> clouds;
  final List<_Star> stars;
  final List<_Drop> drops;
  final List<_Flake> flakes;
  final List<_Tree> back, front;
  _Scene(this.w, this.h, this.clouds, this.stars, this.drops, this.flakes, this.back, this.front);

  factory _Scene.make(double w, double h) {
    final r = math.Random(7);
    final clouds = <_Cloud>[];
    // 12-11 대표님: 스티커처럼 똑같이 떠 있지 말고 실제 하늘처럼 — 멀리(작고 옅고 느리게)·가까이(크고 진하게) 겹쳐 흘러감
    for (var i = 0; i < 12; i++) {
      final d = (i * 0.618 + r.nextDouble() * 0.2) % 1.0;
      final cs = 0.26 + d * 0.36 + r.nextDouble() * 0.12;
      // 구름 윗부분이 띠 위 경계에서 잘리지 않게 (12-06) — 먼 구름은 조금 위, 가까운 구름은 조금 아래
      final y = 8 + 36 * cs + (1 - d) * 6 + r.nextDouble() * 42;
      clouds.add(_Cloud(r.nextDouble() * (w + 200) - 100, y, cs, 2.5 + d * 8 + r.nextDouble() * 2, i % _CloudArt.kinds, d, i));
    }
    clouds.sort((a, b) => a.d.compareTo(b.d)); // 먼 것부터 그려 가까운 것이 위로 겹침
    final stars = [for (var i = 0; i < (w / 6.5).round(); i++) _Star(r.nextDouble() * w, r.nextDouble() * h * 0.55, 0.6 + r.nextDouble() * 1.1, r.nextDouble() * 6)];
    final drops = [for (var i = 0; i < 140; i++) _Drop(r.nextDouble() * w * 1.2, r.nextDouble() * h, 0.8 + r.nextDouble() * 0.5, 300 + r.nextDouble() * 140)];
    final flakes = [for (var i = 0; i < 70; i++) _Flake(r.nextDouble() * w, r.nextDouble() * h, 1.6 + r.nextDouble() * 2, 20 + r.nextDouble() * 24, r.nextDouble() * 6)];
    // 나무: 띄엄띄엄·몰려 있게, 크기·모양·색 제각각 (대표님 12-06 「너무 일정하다」)
    final q = math.Random(23);
    final back = <_Tree>[], front = <_Tree>[];
    for (var x = -8.0; x < w + 10;) {
      final n = q.nextDouble() < 0.35 ? 2 + q.nextInt(2) : 1;
      for (var k = 0; k < n; k++) {
        final s = 4.5 + q.nextDouble() * 4.5;
        back.add(_Tree(x + k * s * 1.4, -q.nextDouble() * 5, s, s * (q.nextDouble() < 0.3 ? 1.5 : 1 + q.nextDouble() * 0.15), q.nextInt(3)));
      }
      x += 26 + q.nextDouble() * 58;
    }
    for (var x = -14.0; x < w + 14;) {
      final tall = q.nextDouble() < 0.22;
      final s = tall ? 5 + q.nextDouble() * 1.5 : 6 + q.nextDouble() * 5;
      front.add(_Tree(x, q.nextDouble() * 5, s, tall ? s * 1.9 : s * (0.9 + q.nextDouble() * 0.2), q.nextInt(3)));
      if (q.nextDouble() < 0.4) {
        final b = 4 + q.nextDouble() * 3;
        front.add(_Tree(x + s + b * 0.6, 3 + q.nextDouble() * 3, b * 1.3, b, q.nextInt(3), bush: true));
      }
      x += s + 14 + q.nextDouble() * 52;
    }
    return _Scene(w, h, clouds, stars, drops, flakes, back, front);
  }
}

// 구름 그림 (색이 바뀔 때만 새로 그려 둠)
class _CloudArt {
  String key = '';
  List<ui.Image> imgs = [];
  bool busy = false;

  void ensure(_C top, _C bot, VoidCallback done) {
    final k = [...top, ...bot].map((v) => (v / 6).round()).join(',');
    if (k == key || busy) return;
    busy = true;
    _make(top, bot).then((list) {
      for (final i in imgs) {
        i.dispose();
      }
      imgs = list;
      key = k;
      busy = false;
      done();
    }).catchError((_) {
      busy = false;
    });
  }

  static const kinds = 6; // 0~3 뭉게구름 · 4~5 작은 뭉게구름

  // 12-11 대표님: 가장자리가 딱 잘린 스티커 구름 → 솜처럼 번지는 가장자리, 아래 그림자 없이 공기 속에 녹아드는 구름
  static Future<List<ui.Image>> _make(_C top, _C bot) async {
    const sc = 2.0;
    final out = <ui.Image>[];
    for (var n = 0; n < kinds; n++) {
      final q = math.Random(n * 131 + 11);
      final small = n >= 4;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(sc);
      final p = Path();
      // 12-11 대표님 「동그라미 모양이 인위적」: 큰 동그라미 몇 개 대신 크기 제각각 작은 솜뭉치 수십 개를
      // 돔 모양 안에 흩뿌리고 크게 번지게 → 테두리가 들쭉날쭉한 실제 구름처럼
      final peak = 0.3 + q.nextDouble() * 0.4; // 가장 높이 솟은 자리 (좌우 비대칭)
      final sz = small ? 0.75 : 1.0;
      final x0 = 60 * sz + 30, wid = 150 * sz;
      for (var i = 0; i < 34; i++) {
        final t = q.nextDouble();
        final dome = math.exp(-math.pow((t - peak) / 0.3, 2)) * 0.85 + 0.15 + (q.nextDouble() - 0.5) * 0.25;
        final y = 100 - q.nextDouble() * dome * 58 * sz;
        final rad = (5 + q.nextDouble() * 12) * sz * (0.6 + dome * 0.6);
        p.addOval(Rect.fromCircle(center: Offset(x0 + t * wid, y), radius: rad));
      }
      p.addOval(Rect.fromCenter(center: Offset(x0 + wid / 2, 98), width: wid * 0.92, height: 14));

      final grad = ui.Gradient.linear(const Offset(0, 30), const Offset(0, 112), [_col(top), _col(top), _col(bot)], [0, 0.45, 1]);
      // 1) 넓게 번지는 엷은 테두리 (공기에 녹아드는 가장자리)
      c.drawPath(p, Paint()
        ..shader = grad
        ..color = const Color(0x66000000) // 40%
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4));
      // 2) 몸통 (가장자리를 부드럽게 흐림)
      c.saveLayer(const Rect.fromLTWH(0, 0, 270, 150), Paint());
      c.drawPath(p, Paint()
        ..shader = grad
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5));
      // 3) 햇빛 받는 윗부분 은은한 밝음
      c.drawRect(
          const Rect.fromLTWH(0, 0, 270, 150),
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = ui.Gradient.radial(Offset(50 + peak * 170, 46), 90, [const Color(0x66FFFFFF), const Color(0x00FFFFFF)]));
      c.restore();
      final pic = rec.endRecording();
      out.add(await pic.toImage((270 * sc).round(), (150 * sc).round()));
      pic.dispose();
    }
    return out;
  }
}

// ignore: unused_element
final _cloudArt = _CloudArt();

// 12-12 입체 구름 그림 (assets/icons/w/cloud_3d.webp) — 한 번만 읽어 둠
class _Cloud3D {
  ui.Image? img;
  bool busy = false;
  ui.Image? get() {
    if (img == null && !busy) {
      busy = true;
      rootBundle.load('assets/icons/w/cloud_3d.webp').then((b) => ui.instantiateImageCodec(b.buffer.asUint8List())).then((c) => c.getNextFrame()).then((f) {
        img = f.image;
      }).catchError((_) {});
    }
    return img;
  }
}

final _cloud3d = _Cloud3D();

// 땅 그림 (12-06 대표님) — 계절·낮밤·눈에 맞는 그림을 그때그때 읽어 둠
class _LandArt {
  static const aspect = 1344 / 336; // 위쪽 빈 하늘을 잘라 낸 그림 비율
  final Map<String, ui.Image?> imgs = {};
  final Set<String> busy = {};

  static String season(DateTime d) => switch (d.month) {
        3 || 4 || 5 => 'spring',
        6 || 7 || 8 => 'summer',
        9 || 10 || 11 => 'autumn',
        _ => 'winter',
      };

  bool failed(String name) => imgs.containsKey(name) && imgs[name] == null;

  ui.Image? get(String name) {
    if (imgs.containsKey(name)) return imgs[name];
    if (busy.add(name)) {
      rootBundle.load('assets/icons/w/land_$name.webp').then((b) => ui.instantiateImageCodec(b.buffer.asUint8List())).then((c) => c.getNextFrame()).then((f) {
        imgs[name] = f.image;
      }).catchError((_) {
        imgs[name] = null;
      });
    }
    return null;
  }
}

final _landArt = _LandArt();

class _BandPainter extends CustomPainter {
  final _SkyModel m;
  final _Clock clock;
  _BandPainter(this.m, this.clock) : super(repaint: clock);

  static _Scene? _scene;
  static double _flash = 0, _nextF = 2, _bolt = 0, _boltX = 150;
  // 12-12 새·유성 (0 없음 · 1 새 · 2 유성)
  static int _fxKind = 0, _fxDir = 1, _fxN = 4;
  static double _nextFx = -1, _fxStart = 0, _fxDur = 1, _fxX = 0, _fxY = 0;
  static final _rnd = math.Random();

  @override
  void paint(Canvas canvas, Size size) {
    final W = size.width, H = size.height;
    if (_scene == null || _scene!.w != W || _scene!.h != H) _scene = _Scene.make(W, H);
    final sc = _scene!;
    final dt = clock.dt, now = clock.t;
    m.step(dt);
    final dl = m.dl, ss = m.ss, g = m.gr, nt = 1 - dl;
    final (st, sb) = m.skyColors();
    final full = Offset.zero & size;
    canvas.clipRect(full); // 띠 밖으로는 아무것도 그리지 않음

    // 1. 하늘
    // 낮: 위 20%는 흰색 그대로 → 머리 줄과 이어짐, 지평선(아래 80%) 쪽에서 가장 하늘색 (밤은 예전처럼 위아래 두 색)
    canvas.drawRect(full,
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, H), [_col(st), _col(st), _col(sb), _col(sb)], [0, 0.2 * dl, 0.8, 1]));
    // 별
    final sa = nt * _cl(1 - g * 1.6);
    if (sa > 0.01) {
      final p = Paint();
      for (final s in sc.stars) {
        p.color = Color.fromRGBO(255, 250, 225, sa * (0.5 + 0.5 * math.sin(now * 1.54 + s.p)));
        canvas.drawCircle(Offset(s.x, s.y), s.r, p);
      }
    }
    // 2. 해 (기준 시각표 위 자리로 하늘을 가로지름)
    final pr = _cl((m.canon - 6.3) / (18.5 - 6.3));
    final sx = 36 + pr * (W - 72), sy = H * 0.62 - math.sin(pr * math.pi) * H * 0.5, vis = _cl(1 - g * 1.5);
    if (ss > 0.02) {
      // 12-14 대표님: 해 있는 쪽(저녁엔 오른쪽)만 하늘이 붉게 물듦 — 왼쪽은 평소 하늘, 지평선 쪽일수록 진하게
      final s = _cl(ss);
      final eve = m.canon > 12;
      final late = eve ? _sm(18.2, 19.0, m.canon) : 0.0;
      final warmC = eve ? _mix([255, 118, 66], [208, 88, 112], late) : <double>[255, 178, 150];
      final side = eve ? 1.0 : 0.0; // 저녁 오른쪽 · 아침 왼쪽(해 뜨는 쪽)
      final a0 = (eve ? 0.62 : 0.38) * s;
      canvas.saveLayer(full, Paint());
      canvas.drawRect(
          full,
          Paint()
            ..shader = ui.Gradient.linear(Offset(W * (1 - side), 0), Offset(W * side, 0), [
              _col(warmC, 0),
              _col(warmC, 0),
              _col(warmC, a0 * 0.55),
              _col(warmC, a0),
            ], [0, 0.35, 0.72, 1]));
      canvas.drawRect(
          full,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(Offset.zero, Offset(0, H), [const Color(0x00000000), const Color(0x00000000), const Color(0xB3000000), const Color(0xFF000000)], [0, 0.16, 0.55, 1])); // 맨 위는 머리 줄과 이음매 없게 0
      canvas.restore();
      canvas.drawRect(
          full,
          Paint()
            ..shader = ui.Gradient.radial(Offset(sx, H * 0.82), W * 0.55, [
              Color.fromRGBO(255, 120, 70, 0.42 * s),
              Color.fromRGBO(255, 170, 110, 0.2 * s),
              const Color(0x00FFAA6E),
            ], [0, 0.45, 1]));
    }
    // 12-15 대표님 「해가 졌는데 해가 떠 있고, 해하고 달이 같이 떠 있다」: 해는 해 뜬 시각~해 진 시각 사이에만 보이고
    //  (해 지는 순간 지평선으로 내려가며 사라짐), 달은 해가 완전히 진 뒤부터 해 뜨기 전까지만 — 둘이 함께 있는 때가 없음
    final sunUp = _sm(6.6, 6.9, m.canon) * (1 - _sm(18.0, 18.3, m.canon));
    if (sunUp > 0.02 && vis > 0.02) {
      final a = sunUp * vis;
      final warm = _cl(ss) > 0.3;
      canvas.drawRect(full, Paint()..shader = ui.Gradient.radial(Offset(sx, sy), 38 + 30 * _cl(ss), [warm ? Color.fromRGBO(255, 150, 90, 0.6 * a) : Color.fromRGBO(255, 236, 170, 0.5 * a), const Color(0x00FFECAA)]));
      canvas.drawCircle(
          Offset(sx, sy),
          8.5 + 2.5 * _cl(ss), // 12-11 대표님: 해가 커서 달 같다 → 반 크기 · 12-14 지는 해는 조금 크고 붉게
          Paint()
            ..shader = ui.Gradient.radial(Offset(sx - 3, sy - 3), 11, [
              Color.fromRGBO(255, 251, 224, a),
              warm ? Color.fromRGBO(255, 170, 100, a) : Color.fromRGBO(255, 224, 122, a),
              warm ? Color.fromRGBO(236, 96, 60, a) : Color.fromRGBO(246, 183, 60, a),
            ], [0, 0.45, 1]));
    }
    // 달 (오른쪽 하늘에서만 — 글자와 겹치지 않게)
    final moonUp = m.canon >= 12 ? _sm(18.4, 19.0, m.canon) : 1 - _sm(5.9, 6.4, m.canon);
    final ma = moonUp * nt * _cl(1 - g * 1.4);
    if (ma > 0.02) {
      final hh = m.canon < 12 ? m.canon + 24 : m.canon;
      final mp = _cl((hh - 18.8) / 11.4);
      final mx = W - 110 + mp * 80, my = 60 - math.sin(mp * math.pi) * 32;
      canvas.drawCircle(Offset(mx, my), 50, Paint()..shader = ui.Gradient.radial(Offset(mx, my), 50, [Color.fromRGBO(255, 245, 210, 0.3 * ma), const Color(0x00FFF5D2)]));
      canvas.saveLayer(Rect.fromCircle(center: Offset(mx, my), radius: 16), Paint()..color = Color.fromRGBO(0, 0, 0, ma));
      canvas.drawCircle(Offset(mx, my), 14, Paint()..shader = ui.Gradient.radial(Offset(mx - 6, my - 8), 18, [const Color(0xFFFFFBEA), const Color(0xFFECD9A2)]));
      canvas.drawCircle(Offset(mx + 7, my - 5), 12, Paint()..blendMode = BlendMode.dstOut);
      canvas.restore();
    }
    // 3. 구름 (말랑한 입체)
    // 12-06 대표님: 흰 낮 하늘에서도 보이게 낮 구름은 연회색 그림자, 밤 구름은 청록 하늘에 맞춘 회청록
    var ct = _mix([92, 118, 120], [238, 242, 247], dl) /* 12-11: 흰 하늘에서도 윗부분이 보이게 아주 옅은 하늘빛 */, cb = _mix([46, 72, 74], [196, 205, 216], dl);
    ct = _mix(ct, [255, 238, 228], _cl(ss) * 0.4);
    cb = _mix(cb, [236, 190, 184], _cl(ss) * 0.35);
    ct = _mix(ct, _mix([84, 98, 102], [222, 227, 233], dl), g * 0.7);
    cb = _mix(cb, _mix([44, 56, 60], [150, 160, 174], dl), g * 0.75);
    // 12-12 대표님 「구름이 평면 같다」「색종이 같으면 안 됨, 실제 같은」: 코드로 뭉친 구름 대신 힉스필드로 뽑은 사진풍 구름 한 장(흰색)을
    // 낮·밤·흐림 색으로 곱해서 씀 — 아랫면 그늘이 살아 있어 입체로 보임. 홀수 번째는 좌우 뒤집어 모양을 바꿈
    final cimg = _cloud3d.get();
    if (cimg != null) {
      // 낮엔 흰 하늘에서 그늘이 탁해 보이지 않게 밝게 들어 올림 (밤은 그대로 곱함)
      final tc = _mix(ct, cb, 0.25 * (1 - dl));
      final k = 1 - 0.45 * dl;
      final cf = ColorFilter.matrix(<double>[
        tc[0] / 255 * k, 0, 0, 0, tc[0] * (1 - k), //
        0, tc[1] / 255 * k, 0, 0, tc[1] * (1 - k), //
        0, 0, tc[2] / 255 * k, 0, tc[2] * (1 - k), //
        0, 0, 0, 1, 0,
      ]);
      final src = Rect.fromLTWH(0, 0, cimg.width.toDouble(), cimg.height.toDouble());
      for (final c in sc.clouds) {
        c.x += c.v * dt * (1 + g);
        if (c.x > W + 30) c.x = -280 * c.s;
        final a = _cl(m.cl - c.rank);
        if (a < 0.01) continue;
        final op = a * (0.6 + c.d * 0.3 + g * 0.1).clamp(0.0, 0.95);
        final w = 210 * c.s * (c.k >= 4 ? 0.7 : 1.0);
        final h = w * cimg.height / cimg.width;
        final dst = Rect.fromLTWH(c.x, c.y - h * 0.75, w, h);
        final paint = Paint()
          ..color = Color.fromRGBO(255, 255, 255, op)
          ..colorFilter = cf
          ..filterQuality = FilterQuality.medium;
        if (c.k.isOdd) {
          canvas.save();
          canvas.translate(dst.center.dx, 0);
          canvas.scale(-1, 1);
          canvas.translate(-dst.center.dx, 0);
          canvas.drawImageRect(cimg, src, dst, paint);
          canvas.restore();
        } else {
          canvas.drawImageRect(cimg, src, dst, paint);
        }
      }
    }
    // 3-1. 12-12 대표님: 풍경처럼 아주 가끔 — 맑은 낮엔 먼 하늘을 지나가는 새 몇 마리(새라는 느낌만 날 만큼 작고 옅게),
    //      맑은 밤엔 가늘고 짧게 스치는 유성. 비·눈·흐린 날엔 없음. 처음 열고 몇 초 뒤 한 번, 그 뒤로 1~2분에 한 번.
    final clear = g < 0.35 && m.rain < 1 && m.snow < 1;
    if (_nextFx < 0) _nextFx = now + 3 + _rnd.nextDouble() * 3;
    if (_fxKind == 0 && now >= _nextFx && clear) {
      if (dl > 0.6) {
        _fxKind = 1; // 새
        _fxStart = now;
        _fxDir = _rnd.nextBool() ? 1 : -1;
        _fxY = H * (0.3 + _rnd.nextDouble() * 0.18);
        _fxN = 3 + _rnd.nextInt(3);
        _fxDur = 22 + _rnd.nextDouble() * 6;
      } else if (nt > 0.7) {
        _fxKind = 2; // 유성
        _fxStart = now;
        _fxX = W * (0.3 + _rnd.nextDouble() * 0.5);
        _fxY = H * (0.06 + _rnd.nextDouble() * 0.16);
        _fxDur = 0.9;
      } else {
        _nextFx = now + 20; // 해 뜨고 질 무렵은 건너뜀
      }
    }
    if (_fxKind != 0) {
      final p = (now - _fxStart) / _fxDur;
      if (p >= 1 || p < 0) {
        _fxKind = 0;
        _nextFx = now + 60 + _rnd.nextDouble() * 60;
      } else if (_fxKind == 1) {
        // 새: 먼 산 위를 느리게 가로지르는 깨알 같은 「ˇ」 — 하늘보다 조금 짙은 단색, 아주 옅게
        final fade = _cl(p * 6) * _cl((1 - p) * 6) * dl;
        final bc = _mix(sb, [96, 112, 128], 0.5);
        final bp = Paint()
          ..color = _col(bc, 0.5 * fade)
          ..strokeWidth = 0.9
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final lead = _fxDir > 0 ? -30 + p * (W + 60) : W + 30 - p * (W + 60);
        for (var i = 0; i < _fxN; i++) {
          final bx = lead - _fxDir * (i * 9.0 + (i.isOdd ? 3 : 0));
          final by = _fxY + (i.isOdd ? 4.0 : -1.0) * ((i + 1) ~/ 2) + math.sin(now * 0.8 + i) * 1.2;
          final w = 2.4 + (i % 2) * 0.4; // 날개 한쪽 길이 (새 한 마리 폭 5px 안팎)
          final f = math.sin(now * 7 + i * 1.7) * 1.1; // 날갯짓
          final path = Path()
            ..moveTo(bx - w, by - 0.6 - f)
            ..quadraticBezierTo(bx - w * 0.4, by - 0.2, bx, by + 0.6)
            ..quadraticBezierTo(bx + w * 0.4, by - 0.2, bx + w, by - 0.6 - f);
          canvas.drawPath(path, bp);
        }
      } else {
        // 유성: 왼쪽 아래로 비스듬히 짧게 스침 (흰빛 머리 + 옅은 노랑 꼬리)
        final a = math.sin(p * math.pi) * nt * _cl(1 - g * 1.6);
        final hx = _fxX - p * 110, hy = _fxY + p * 46;
        const tl = 46.0;
        final tx = hx + tl * 0.92, ty = hy - tl * 0.38;
        canvas.drawLine(
            Offset(tx, ty),
            Offset(hx, hy),
            Paint()
              ..strokeWidth = 1.2
              ..strokeCap = StrokeCap.round
              ..shader = ui.Gradient.linear(Offset(tx, ty), Offset(hx, hy), [Color.fromRGBO(255, 236, 170, 0), Color.fromRGBO(255, 250, 230, 0.85 * a)]));
        canvas.drawCircle(Offset(hx, hy), 1.3, Paint()..color = Color.fromRGBO(255, 255, 245, a));
      }
    }
    // 4. 언덕과 나무 (밤엔 푸르스름하게, 흐리면 색이 빠짐)
    _C tint(_C c) {
      final o = _mix(c, [52, 66, 110], nt * 0.62);
      final l = _lum(o);
      return _mix(o, [l, l, l], g * 0.4);
    }

    const pal = [
      ([176.0, 228.0, 140.0], [86.0, 164.0, 92.0]),
      ([150.0, 214.0, 120.0], [64.0, 140.0, 80.0]),
      ([196.0, 232.0, 150.0], [110.0, 176.0, 96.0]),
    ];
    final trunk = tint([150, 110, 80]);
    void tree(_Tree t, double base, {bool far = false}) {
      final x = t.x, y = base + t.y;
      if (!t.bush) {
        canvas.drawRRect(RRect.fromLTRBR(x - 1.8, y - t.ry * 0.5, x + 1.8, y + t.ry * 0.1, const Radius.circular(1.8)), Paint()..color = _col(trunk));
      }
      final cy = t.bush ? y - t.ry * 0.7 : y - t.ry * 0.5 - t.ry * 0.85;
      var c1 = tint(pal[t.c].$1), c2 = tint(pal[t.c].$2);
      if (far) {
        c1 = _mix(c1, sb, 0.22);
        c2 = _mix(c2, sb, 0.22);
      }
      final rect = Rect.fromCenter(center: Offset(x, cy), width: t.rx * 2, height: t.ry * 2);
      canvas.drawOval(rect, Paint()..shader = ui.Gradient.radial(Offset(x - t.rx * 0.35, cy - t.ry * 0.45), math.max(t.rx, t.ry) * 1.15, [_col(c1), _col(c2)]));
    }

    // 땅 그림: 계절·낮밤·눈 (낮↔밤은 겹쳐서 부드럽게)
    final kind = m.snowLand ? 'snow' : _LandArt.season(DateTime.now());
    final dayImg = dl > 0.01 ? _landArt.get('${kind}_day') : null;
    final nightImg = nt > 0.01 ? _landArt.get('${kind}_night') : null;
    final ready = (dl <= 0.01 || dayImg != null) && (nt <= 0.01 || nightImg != null);
    final broken = _landArt.failed('${kind}_day') || _landArt.failed('${kind}_night');
    if (ready && !broken) {
      // 휴대폰 폭에선 단지가 너무 작아 1.3배로 키우고 양 끝을 조금 잘라 냄 (가운데 기준)
      final iw = W * 1.3, ih = iw / _LandArt.aspect;
      // 아래 흰 번짐 10px은 잘라 냄 — 그림이 띠 밖으로 나가 아래 경계에 회색 선이 생기던 것 (대표님 12-06)
      const cut = 10.0;
      final dst = Rect.fromLTWH(W - iw, H - ih + cut, iw, ih - cut); // 12-07: 아파트가 오른쪽에 모여 있어 오른쪽 기준으로 (잘리지 않게)
      void land(ui.Image img, double a) {
        canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height * (ih - cut) / ih), dst,
            Paint()
              ..color = Color.fromRGBO(0, 0, 0, a)
              ..filterQuality = FilterQuality.medium);
      }

      // 12-20 대표님 「노을 있는 데 위아래로 선이 살짝 간다」: 붉은 물들임을 그림 네모(dst) 전체에 곱하다 보니
      //  그림 위쪽 빈 하늘까지 네모로 어두워져 경계선이 생겼음 → 따로 겹을 만들어 그림이 있는 곳에만 물들게 함
      final tintOn = ss > 0.05;
      if (tintOn) canvas.saveLayer(dst, Paint());
      if (nightImg != null) land(nightImg, 1);
      if (dayImg != null) land(dayImg, nightImg == null ? 1 : dl);
      // 12-14: 노을 때는 단지 그림에도 붉은 햇빛이 살짝 물듦
      if (tintOn) {
        // 해 있는 쪽만 물들게 (반대쪽은 흰색을 곱해 그대로)
        final k = 0.55 * _cl(ss), right = m.canon > 12;
        final warm = Color.fromRGBO((255 - (255 - 255) * k).round(), (255 - (255 - 190) * k).round(), (255 - (255 - 150) * k).round(), 1);
        canvas.drawRect(dst, Paint()
          ..blendMode = BlendMode.multiply
          ..shader = ui.Gradient.linear(Offset(right ? 0 : W, 0), Offset(right ? W : 0, 0), [Colors.white, Colors.white, warm], [0, 0.4, 1]));
        // 그림 모양(투명한 하늘 부분 제외)으로 다시 오려 냄 — 빈 하늘엔 아무것도 남지 않음
        final mask = dayImg ?? nightImg!;
        canvas.drawImageRect(mask, Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height * (ih - cut) / ih), dst,
            Paint()
              ..blendMode = BlendMode.dstIn
              ..filterQuality = FilterQuality.medium);
        canvas.restore();
      }
    } else if (broken) {
      // 그림을 못 읽었을 때만 예전 언덕·나무 (읽는 중엔 잠깐 비워 둠 — 번쩍임 없이)
      final base = H - 18; // 나무 뿌리 줄 (그 아래는 잔디 → 흰 바탕으로 스며듦)
      for (final t in sc.back) {
        tree(t, base - 1, far: true);
      }
      final hill = Path()
        ..moveTo(0, base - 2)
        ..quadraticBezierTo(W * 0.3, base - 12, W * 0.55, base - 3)
        ..quadraticBezierTo(W * 0.8, base + 5, W, base - 6)
        ..lineTo(W, H)
        ..lineTo(0, H)
        ..close();
      canvas.drawPath(hill, Paint()..shader = ui.Gradient.linear(Offset(0, base - 8), Offset(0, H), [_col(tint([150, 210, 120])), _col(tint([104, 178, 98]))]));
      for (final t in sc.front) {
        tree(t, base + 2);
      }
    }
    // 아래 끝은 흰 바탕으로 스며들게 (이음매 없이, 대표님 11-25 기준)
    // 12-06 대표님: 맨 아래 경계에 회색 선이 비치던 것 — 번짐을 길게, 마지막 몇 줄은 완전 흰색으로 덮음
    canvas.drawRect(Rect.fromLTWH(0, H - 26, W, 22), Paint()..shader = ui.Gradient.linear(Offset(0, H - 26), Offset(0, H - 4), [const Color(0x00FFFFFF), const Color(0xFFFFFFFF)]));
    canvas.drawRect(Rect.fromLTWH(0, H - 4, W, 8), Paint()..color = Colors.white);
    // 5. 비 (둥근 물방울) · 눈 (동글동글)
    final nr = m.rain.floor();
    if (nr > 0) {
      final p = Paint()..color = Color.lerp(const Color(0xD9BEE0FA), const Color(0xB3809DB5), dl)!; // 흰 낮 하늘에서도 보이게
      for (var i = 0; i < nr && i < sc.drops.length; i++) {
        final d = sc.drops[i];
        d.y += d.v * dt;
        d.x -= d.v * dt * 0.12;
        if (d.y > H) {
          d.y = -10;
          d.x = math.Random().nextDouble() * W * 1.2;
        }
        final s = d.s * 2.4;
        final path = Path()
          ..moveTo(d.x, d.y - s * 2.6)
          ..quadraticBezierTo(d.x + s, d.y - s * 0.4, d.x, d.y + s * 0.2)
          ..quadraticBezierTo(d.x - s, d.y - s * 0.4, d.x, d.y - s * 2.6)
          ..close();
        canvas.drawPath(path, p);
      }
    }
    final ns = m.snow.floor();
    for (var i = 0; i < ns && i < sc.flakes.length; i++) {
      final f = sc.flakes[i];
      f.y += f.v * dt;
      f.x += math.sin(now * 1.1 + f.p) * 0.35;
      if (f.y > H) {
        f.y = -5;
        f.x = math.Random().nextDouble() * W;
      }
      canvas.drawCircle(Offset(f.x, f.y), f.r, Paint()..shader = ui.Gradient.radial(Offset(f.x - f.r * 0.4, f.y - f.r * 0.4), f.r * 1.4, [const Color(0xFFFFFFFF), Color.lerp(const Color(0xFFDFE8F4), const Color(0xFFB9C7D6), dl)!]));
    }
    // 번개 (노란 번개 모양, 가끔 번쩍)
    if (m.st > 0.5) {
      _nextF -= dt;
      if (_nextF < 0) {
        _flash = 1;
        _bolt = 0.5;
        _boltX = 80 + math.Random().nextDouble() * math.max(1.0, W - 160);
        _nextF = 2.8 + math.Random().nextDouble() * 4;
      }
    }
    if (_flash > 0) {
      canvas.drawRect(full, Paint()..color = Color.fromRGBO(240, 244, 255, _flash * 0.35));
      _flash -= dt * 2.6;
    }
    if (_bolt > 0) {
      final x = _boltX, y = 40.0;
      final bolt = Path()
        ..moveTo(x + 6, y)
        ..lineTo(x + 16, y)
        ..lineTo(x + 10, y + 22)
        ..lineTo(x + 20, y + 22)
        ..lineTo(x + 2, y + 58)
        ..lineTo(x + 7, y + 30)
        ..lineTo(x - 2, y + 30)
        ..close();
      canvas.drawPath(bolt, Paint()
        ..color = const Color(0xCCFFDC5A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawPath(bolt, Paint()..shader = ui.Gradient.linear(Offset(x, y), Offset(x + 10, y + 60), [const Color(0xFFFFF3A6), const Color(0xFFF6C22E)]));
      _bolt -= dt;
    }
  }

  @override
  bool shouldRepaint(covariant _BandPainter old) => old.m != m;
}
