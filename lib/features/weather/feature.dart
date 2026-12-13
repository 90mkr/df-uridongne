// 날씨·미세먼지 (이 폴더는 날씨 담당 방만 고침)
//  ─ 단지 홈 머리 줄: 하늘 그림 · 기온 · 미세먼지 등급 (누르면 상세)
//  ─ 상세: 지금 날씨 → 미세먼지 → 오늘 생활 안내 → 시간별 → 내일·모레
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/home_layout.dart';
import '../../core/icons.dart';
import '../../core/kk.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'api.dart';
import 'band.dart';
import 'radar_view.dart';
import 'sky.dart';

part 'life.dart';
part 'dust.dart';
part 'days.dart';
part 'places.dart';

class WeatherFeature extends Feature {
  @override
  String get id => 'weather';
  @override
  String get name => '날씨·미세먼지';
  @override
  String get icon => 'weather';
  @override
  Slot get slot => Slot.header;
  @override
  int get order => 10;
  @override
  String get version => '0.9.6';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftYellow;

  @override
  Widget? homeCard(BuildContext context, Complex c) => _HeadChip(key: ValueKey('wx_${c.id}'), c: c, onTap: () => openFeature(context, this));

  // 12-06 대표님: 단지 홈 맨 위 고정 칸 = 날씨 하늘 띠 (「오늘 날씨」 카드 대신)
  @override
  Widget? homeTop(BuildContext context, Complex c, {required Widget place, required Widget message}) =>
      WeatherBand(key: ValueKey('band_${c.id}'), c: c, place: place, message: message, onOpen: () => openFeature(context, this));

  @override
  Widget page(BuildContext context, Complex c) => _WeatherPage(c: c);

  // 「지금 우리 단지」 카드: 그날 날씨를 사람 말 한 줄로 (대표님 11-28)
  //  특보 > 지금 비·눈 > 곧 비 > 미세먼지 > 강추위·무더위 > 큰 일교차 > 좋은 날 > 기본
  @override
  Future<Brief?> brief(Complex c, DateTime now) async {
    final w = await weatherQuick(c);
    if (w == null || w.temp == null) return null;
    return weatherBrief(w, now);
  }
}

Brief weatherBrief(Weather w, DateTime now) {
  const k = '오늘의 날씨 한마디';
  const gt = ['', '좋음', '보통', '나쁨', '매우 나쁨'];
  final t = '${w.temp!.round()}°';
  final feels = w.feels ?? w.temp!;
  final td = w.today;
  final today = w.dustDays.isEmpty ? null : w.dustDays.first;
  final g = [w.dust?.worst ?? 0, today?.g10 ?? 0, today?.g25 ?? 0].reduce(math.max);
  final dustTail = g > 0 ? ' · 미세먼지 ${gt[g]}' : '';
  final day = w.hours.where((h) => h.t.day == w.at.day && h.t.hour >= w.at.hour && h.t.hour <= 22).toList();
  final vy = vsYesterdayText(w);
  final yTail = vy == null ? '' : ' · $vy';

  // 1. 특보
  final al = w.alert;
  if (al != null) {
    return Brief(icon: 'weather', kicker: k, hot: al.name, rest: ' 발효 중', sub: _alertTip(al), score: 95);
  }
  // 2. 지금 비·눈
  if (isWet(w.sky)) {
    final snow = w.sky == Sky.snow || w.sky == Sky.sleet;
    final stop = rainStop(w);
    return Brief(icon: 'weather', kicker: k, bold: '지금 ', hot: snow ? '눈' : '비', rest: snow ? '이 내려요' : '가 와요', sub: '${stop == null ? '' : '$stop · '}${snow ? '길 미끄러움 조심' : '우산 꼭 챙기세요'} · $t', score: 92);
  }
  // 3. 오늘 안에 비·눈 소식
  final wet = day.where((h) => isWet(h.sky) || (h.pop ?? 0) >= 60).firstOrNull;
  if (wet != null) {
    final snow = wet.sky == Sky.snow || wet.sky == Sky.sleet;
    return Brief(icon: 'weather', kicker: k, bold: '${_when(wet.t)}부터 ', hot: snow ? '눈' : '비', rest: ' 소식', sub: '나갈 때 우산 꼭 챙기세요 · 지금 $t', score: 88);
  }
  // 3-1. 어제와 기온 차이가 크면 그게 오늘의 한마디 (대표님 12-05 「어제보다 5도」)
  final dy = w.vsYesterday;
  if (dy != null && dy.abs() >= 4 && g < 3) {
    final cold = dy < 0;
    final c = _clothes(feels);
    return Brief(icon: 'weather', kicker: k, bold: '어제보다 ', hot: '${dy.abs().round()}° ${cold ? '추워요' : '따뜻해요'}', sub: '$t ${skyText(w.sky)} · ${cold ? '${c.$1} 챙기세요' : '${c.$1}면 충분해요'}', score: 76);
  }
  // 4. 미세먼지
  if (g >= 3) {
    return Brief(icon: 'weather', kicker: k, bold: '미세먼지가 ', hot: gt[g] == '나쁨' ? '나빠요' : '매우 나빠요', sub: '마스크 챙기고 창문은 닫아 두세요 · $t$yTail', score: 82);
  }
  // 5. 강추위·무더위
  if (feels <= -5 || (td?.min ?? 99) <= -10) {
    return Brief(icon: 'weather', kicker: k, bold: '오늘은 ', hot: '많이 추워요', rest: ' (체감 ${feels.round()}°)', sub: '두꺼운 패딩·목도리 챙기세요${(td?.min ?? 0) <= -10 ? ' · 수도 동파 조심' : ''}', score: 72);
  }
  if ((td?.max ?? 0) >= 33) {
    return Brief(icon: 'weather', kicker: k, bold: '오늘은 ', hot: '무더워요', rest: ' (최고 ${(td?.max ?? 33).round()}°)', sub: '한낮 바깥 활동은 줄이고 물 자주 드세요', score: 72);
  }
  // 6. 큰 일교차
  final lo = td?.min, hi = td?.max;
  if (lo != null && hi != null && hi - lo >= 10) {
    return Brief(icon: 'weather', kicker: k, hot: '일교차가 커요', rest: ' (${lo.round()}°~${hi.round()}°)', sub: '아침저녁엔 겉옷 하나 더 챙기세요${vy != null ? yTail : dustTail}', score: now.hour < 10 ? 62 : 45);
  }
  // 7. 좋은 날 — 계절 기준으로 포근하거나 선선하고 맑음
  final clear = w.sky == Sky.clear || w.sky == Sky.partly;
  final m = now.month;
  final winter = m == 12 || m <= 2 || m == 11;
  final mild = winter ? (td?.max ?? w.temp!) >= 9 : (feels >= 15 && feels <= 26);
  if (clear && mild && g <= 2) {
    final how = winter ? '날이 포근해서' : '맑고 선선해서';
    return Brief(icon: 'weather', kicker: k, bold: '$how ', hot: '외출하기 좋아요', sub: '$t ${skyText(w.sky)}${vy != null ? yTail : g == 1 ? ' · 공기도 깨끗해요' : dustTail}', score: now.hour < 10 ? 60 : 42);
  }
  // 8. 기본: 옷차림 한마디
  final c = _clothes(feels);
  return Brief(icon: 'weather', kicker: k, bold: '$t ', hot: skyText(w.sky), rest: ' · ${c.$1} 추천', sub: '${vy ?? c.$2}$dustTail', score: now.hour < 10 ? 58 : 35);
}

String _deg(double? t) => t == null ? '-' : '${t.round()}°';

// 「어제보다 5° 낮아요」 (반올림 0이면 「어제와 비슷해요」)
String? vsYesterdayText(Weather w) {
  final d = w.vsYesterday;
  if (d == null) return null;
  final n = d.round();
  if (n == 0) return '어제와 비슷해요';
  return '어제보다 ${n.abs()}° ${n < 0 ? '낮아요' : '높아요'}';
}

double _mm(String r) {
  if (r.isEmpty) return 0;
  if (r.contains('미만')) return 0.5;
  return double.tryParse(RegExp(r'[0-9.]+').firstMatch(r)?.group(0) ?? '') ?? 0;
}

bool _wetH(Hour h) => isWet(h.sky) || _mm(h.rain) > 0;

// 비가 오는 중이면 언제 그치는지 (시간별에서 처음 마른 시각)
String? rainStop(Weather w) {
  final hs = w.hours.skip(1).take(12).toList();
  final dry = hs.where((h) => !_wetH(h)).firstOrNull;
  if (dry == null) return hs.length >= 6 ? '밤늦게까지 이어져요' : null;
  return '${_when(dry.t)}쯤 그쳐요';
}

// ---------------- 머리 줄 작은 표시 ----------------

class _HeadChip extends StatefulWidget {
  final Complex c;
  final VoidCallback onTap;
  const _HeadChip({super.key, required this.c, required this.onTap});
  @override
  State<_HeadChip> createState() => _HeadChipState();
}

class _HeadChipState extends State<_HeadChip> {
  Weather? w;
  @override
  void initState() {
    super.initState();
    w = cachedWeather(widget.c);
    weatherFor(widget.c).then((v) {
      if (mounted && v != null) setState(() => w = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = w?.dust;
    final al = w?.alert;
    final ac = al == null ? null : alertColor(al);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: widget.onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: ac?.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ac?.withValues(alpha: 0.45) ?? kLine),
          ),
          child: w == null
              ? const Row(mainAxisSize: MainAxisSize.min, children: [
                  LineIcon('weather', size: 17, line: kMute, fill: kSoftYellow),
                  SizedBox(width: 5),
                  Text('날씨', style: TextStyle(fontSize: 11, color: kMute)),
                ])
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  SkyIcon(w!.sky, size: 24, night: isNightHour(w!.at)),
                  const SizedBox(width: 3),
                  Text(_deg(w!.temp), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                  if (al != null) ...[
                    Container(width: 1, height: 11, margin: const EdgeInsets.symmetric(horizontal: 7), color: ac!.withValues(alpha: 0.35)),
                    Text(al.name, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ac)),
                  ] else if (d != null && d.worst > 0) ...[
                    Container(width: 1, height: 11, margin: const EdgeInsets.symmetric(horizontal: 7), color: kLine),
                    const Text('미세 ', style: TextStyle(fontSize: 11, color: kSub)),
                    Text(gradeText[d.worst], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: gradeColor(d.worst))),
                  ],
                ]),
        ),
      ),
    );
  }
}

// ---------------- 상세 화면 ----------------

class _WeatherPage extends StatefulWidget {
  final Complex c;
  const _WeatherPage({required this.c});
  @override
  State<_WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<_WeatherPage> {
  Weather? w;
  bool loading = true;
  // 12-10 대표님: 다른 지역도 골라 보고, 저장한 지역끼리 눌러서 왔다 갔다
  Complex? alt; // null 이면 우리 단지(앱 기준 위치)
  List<Complex> saved = [];
  int _ask = 0; // 빨리 바꿔 누를 때 늦게 온 옛 지역 날씨가 덮지 않게

  Complex get cur => alt ?? widget.c;

  @override
  void initState() {
    super.initState();
    w = cachedWeather(widget.c);
    _load();
    _loadPlaces().then((v) {
      if (mounted) setState(() => saved = v);
    });
  }

  @override
  void didUpdateWidget(covariant _WeatherPage old) {
    super.didUpdateWidget(old);
    if (old.c.id != widget.c.id && alt == null) {
      w = cachedWeather(widget.c);
      _load();
    }
  }

  Future<void> _load({bool force = false}) async {
    final n = ++_ask;
    final at = cur;
    setState(() => loading = true);
    final v = await weatherFor(at, force: force);
    if (!mounted || n != _ask) return;
    setState(() {
      w = v ?? cachedWeather(at);
      loading = false;
    });
  }

  void _go(Complex? p) {
    if ((p?.id) == (alt?.id)) return;
    setState(() {
      alt = p;
      w = cachedWeather(cur);
    });
    _load();
  }

  Future<void> _add() async {
    final p = await _pickPlace(context, widget.c.pos);
    if (p == null || !mounted) return;
    final have = saved.where((x) => x.id == p.id || x.name == p.name).firstOrNull;
    if (have == null) {
      final list = [...saved, p];
      if (list.length > _kPlaceMax) list.removeAt(0);
      setState(() => saved = list);
      await _savePlaces(list);
    }
    _go(have ?? p);
  }

  Future<void> _remove(Complex p) async {
    final list = saved.where((x) => x.id != p.id).toList();
    setState(() => saved = list);
    await _savePlaces(list);
    if (!mounted) return;
    if (alt?.id == p.id) _go(null);
    toast(context, '「${p.name}」을(를) 뺐어요');
  }

  Widget get _tabs => _PlaceTabs(home: widget.c, saved: saved, on: alt, onPick: _go, onAdd: _add, onRemove: _remove);

  @override
  Widget build(BuildContext context) {
    return DetailPage(
      title: '날씨·미세먼지',
      icon: 'weather',
      white: false,
      actions: [
        IconButton(
          tooltip: '새로 받기',
          onPressed: loading ? null : () => _load(force: true),
          icon: loading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 1.6))
              : const Icon(Icons.refresh_rounded, size: 22),
        ),
      ],
      body: w == null
          ? Column(children: [
              const SizedBox(height: 12),
              _tabs,
              Expanded(
                child: Center(
              child: loading
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : Padding(
                      padding: const EdgeInsets.all(30),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const SkyIcon(Sky.partly, size: 72),
                        const SizedBox(height: 14),
                        const Text('기상청 서버가 응답하지 않아요', style: T.h2),
                        const SizedBox(height: 6),
                        Text(lastWeatherError.isEmpty ? '니즈콕 오류가 아니라 기상청 쪽 사정이에요.\n잠시 뒤 다시 눌러 주세요.' : '니즈콕 오류가 아니라 기상청 쪽 사정이에요.\n잠시 뒤 다시 눌러 주세요.\n($lastWeatherError)', textAlign: TextAlign.center, style: T.small),
                        const SizedBox(height: 16),
                        SizedBox(width: 160, child: Btn('다시 받기', onTap: () => _load(force: true))),
                      ]),
                    ),
                ),
              ),
            ])
          : RefreshIndicator(
              onRefresh: () => _load(force: true),
              child: ListView(
                padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
                children: [
                  // 12-07 대표님: 맨 위 하늘은 홈 띠와 똑같이 (시각·날씨·계절 따라 하늘·단지 그림이 바뀜)
                  SkyScene(
                    key: ValueKey('wxp_${cur.id}'),
                    c: cur,
                    w: w,
                    height: kWxHeroHeight,
                    builder: (context, lite) => Padding(
                      padding: const EdgeInsets.fromLTRB(kPad, 40, kPad, 0),
                      child: _Now(w: w!, c: cur, lite: lite),
                    ),
                  ),
                  // 12-10 대표님: 지역 칸 — 우리 단지 · 저장한 지역 · 지역 추가 (옆으로 밀기)
                  const SizedBox(height: 10),
                  _tabs,
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: kPad),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // 12-07 대표님: 반려동물처럼 홈 맨 위 날씨 하늘을 켜고 끄기 — 켜면 늘 맨 위, 끄면 아파트 단지 그림 한 장면
                      const _HomeTopToggle(),
                      const SizedBox(height: 6),
                      if (w!.alert != null) ...[_AlertBar(a: w!.alert!), const SizedBox(height: 14)],
                      // 12-05 대표님: 생활 지수를 위로 — 홈 알림판처럼 한마디 + 지수
                      _LifeBoard(w: w!),
                      const SizedBox(height: 12),
                      if (w!.hours.isNotEmpty) ...[_HoursCard(hours: _withNow(w!)), const SizedBox(height: 12)],
                      if (w!.dust != null || w!.dustDays.isNotEmpty) ...[_DustCard(d: w!.dust, days: w!.dustDays), const SizedBox(height: 12)],
                      if (w!.days.length > 1) ...[_DaysCard(days: w!.days, nowTemp: w!.temp), const SizedBox(height: 12)],
                      // 레이더는 맨 아래 (12-05 대표님)
                      RadarCard(key: ValueKey('wxr_${cur.id}'), c: cur, wet: _rainSoon(w!)),
                      const SizedBox(height: 12),
                      const _AlarmCard(),
                      const SizedBox(height: 14),
                      Text(
                        '${w!.source == '기상청' ? '날씨·특보·생활지수 기상청 · 미세먼지 에어코리아' : '날씨·미세먼지 ${w!.source}'}'
                        ' · ${_2(w!.at.hour)}:${_2(w!.at.minute)} 받음\n실시간 측정값은 확정 전 자료라 나중에 바뀔 수 있어요.',
                        style: T.tiny,
                      ),
                    ]),
                  ),
                ],
              ),
            ),
    );
  }
}

const kWxHeroHeight = 300.0; // 날씨 화면 맨 위 하늘 높이 (글 아래에 단지 그림 자리)

String _2(int v) => v.toString().padLeft(2, '0');

// 시간별 첫 칸(지금)은 예보 대신 지금 관측값으로 — 위 큰 숫자와 어긋나지 않게
List<Hour> _withNow(Weather w) {
  final h = w.hours.first;
  return [Hour(h.t, temp: w.temp ?? h.temp, sky: w.sky, pop: h.pop, rain: h.rain, hum: w.hum, wind: w.wind), ...w.hours.skip(1)];
}

// 지금 날씨 (상자 없이 바탕 위에 크게)
class _Now extends StatelessWidget {
  final Weather w;
  final Complex c;
  final bool lite; // 밝은 하늘이면 진한 글자, 밤 하늘이면 흰 글자
  const _Now({required this.w, required this.c, this.lite = true});

  @override
  Widget build(BuildContext context) {
    final td = w.today;
    final feels = w.feels;
    final stats = <(String, String)>[
      if (feels != null) ('체감', _deg(feels)),
      if (w.hum != null) ('습도', '${w.hum}%'),
      if (w.wind != null) ('바람', '${w.wind!.toStringAsFixed(1)}m/s'),
      ('강수', (w.rain1h ?? 0) > 0 ? '${w.rain1h!.toStringAsFixed(w.rain1h! < 1 ? 1 : 0)}mm' : '없음'),
    ];
    final ink = lite ? kInk : Colors.white;
    final sub = lite ? kSub : Colors.white.withValues(alpha: 0.82);
    final line = lite ? kLine : Colors.white.withValues(alpha: 0.3);
    final shadow = lite ? null : const [Shadow(color: Color(0x2E00304F), blurRadius: 8)];
    return DefaultTextStyle.merge(
      style: TextStyle(color: ink, shadows: shadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${c.town.isNotEmpty ? '${c.town} · ' : ''}${c.name} 기준', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny.copyWith(color: sub)),
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: w.temp == null ? '-' : '${w.temp!.round()}', style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w300, letterSpacing: -2, height: 1)),
              const TextSpan(text: '°', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w300, height: 1)),
              TextSpan(text: '  ${skyText(w.sky)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
            ])),
            if (w.vsYesterday != null) ...[
              const SizedBox(height: 7),
              _Yesterday(d: w.vsYesterday!, lite: lite),
            ],
            const SizedBox(height: 5),
            if (td != null)
              Text.rich(TextSpan(style: TextStyle(fontSize: 12.5, color: sub), children: [
                const TextSpan(text: '최저 '),
                TextSpan(text: _deg(td.min), style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                const TextSpan(text: '   최고 '),
                TextSpan(text: _deg(td.max), style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                if (td.min != null && td.max != null && td.max! - td.min! >= 10) const TextSpan(text: '   일교차 커요'),
              ])),
          ]),
        ),
        // 12-07: 오른쪽 큰 날씨 그림은 뺌 — 하늘 자체가 지금 날씨를 보여 줌
      ]),
      const SizedBox(height: 12),
      // 습도·바람·강수 한 줄 (상자 대신 가는 칸막이)
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) Container(width: 1, height: 12, margin: const EdgeInsets.symmetric(horizontal: 12), color: line),
            Text(stats[i].$1, style: TextStyle(fontSize: 11.5, color: sub)),
            const SizedBox(width: 5),
            Text(stats[i].$2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
    ]),
    );
  }
}

// 「어제보다 5° 낮아요」 — 숫자만 굵게, 낮으면 파랑·높으면 주황
class _Yesterday extends StatelessWidget {
  final double d;
  final bool lite;
  const _Yesterday({required this.d, this.lite = true});
  @override
  Widget build(BuildContext context) {
    final n = d.round();
    final cold = lite ? const Color(0xFF2F7DD1) : const Color(0xFF9CCBFF), warm = lite ? const Color(0xFFE8743B) : const Color(0xFFFFB98A); // 밤 하늘에선 밝은 색
    if (n == 0) return Text('어제와 비슷해요', style: TextStyle(fontSize: 13.5, color: lite ? kSub : Colors.white70, letterSpacing: -0.3));
    final c = n < 0 ? cold : warm;
    return Text.rich(TextSpan(style: TextStyle(fontSize: 13.5, color: lite ? kInk : Colors.white, letterSpacing: -0.3), children: [
      const TextSpan(text: '어제보다 '),
      TextSpan(text: '${n.abs()}°', style: TextStyle(fontWeight: FontWeight.w800, color: c)),
      TextSpan(text: n < 0 ? ' 낮아요' : ' 높아요', style: TextStyle(fontWeight: FontWeight.w700, color: c)),
    ]));
  }
}

// 지금 비가 오거나 앞 6시간 안에 비·눈 소식이 있는지 (레이더 칸 크기)
bool _rainSoon(Weather w) => w.hours.isNotEmpty && (isWet(w.sky) || _withNow(w).take(7).any(_wetH));


String _when(DateTime t) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 9));
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final pre = day.isAfter(today) ? '내일 ' : '';
  final h = t.hour;
  final part = h == 0 ? '밤 12시' : h < 12 ? '오전 $h시' : h == 12 ? '낮 12시' : '오후 ${h - 12}시';
  return '$pre$part';
}

(String, String) _clothes(double t) {
  if (t <= -5) return ('두꺼운 패딩·목도리', '장갑까지 챙기세요');
  if (t <= 4) return ('패딩이나 두꺼운 코트', '목도리가 있으면 좋아요');
  if (t <= 8) return ('코트에 니트', '안에 얇은 내복도 좋아요');
  if (t <= 11) return ('자켓·트렌치코트', '안에 니트나 맨투맨');
  if (t <= 16) return ('가벼운 자켓·가디건', '아침저녁엔 쌀쌀해요');
  if (t <= 19) return ('얇은 니트·맨투맨', '활동하기 좋은 날씨');
  if (t <= 22) return ('긴팔에 얇은 겉옷', '한낮엔 따뜻해요');
  if (t <= 27) return ('반팔·얇은 셔츠', '가볍게 입으세요');
  return ('반팔·민소매', '물 자주 드세요');
}

// ---------------- 시간별 (옆으로 밀기) ----------------

class _HoursCard extends StatelessWidget {
  final List<Hour> hours;
  const _HoursCard({required this.hours});

  static const _cw = 50.0;

  @override
  Widget build(BuildContext context) {
    final temps = hours.map((h) => h.temp).toList();
    return Container(
      decoration: cardBox(),
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: MixTitle('시간별', '예보', size: 14)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SizedBox(
            width: _cw * hours.length,
            child: Column(children: [
              Row(children: [
                for (var i = 0; i < hours.length; i++)
                  SizedBox(
                    width: _cw,
                    child: Column(children: [
                      Text(_label(hours, i),
                          style: TextStyle(fontSize: 11, color: i == 0 ? kInk : kSub, fontWeight: i == 0 || hours[i].t.hour == 0 ? FontWeight.w700 : FontWeight.w400)),
                      const SizedBox(height: 4),
                      SkyIcon(hours[i].sky, size: 34, night: isNightHour(hours[i].t)),
                    ]),
                  ),
              ]),
              const SizedBox(height: 4),
              // 기온 꺾은선
              SizedBox(height: 48, width: _cw * hours.length, child: CustomPaint(painter: _TempLine(temps, _cw))),
              Row(children: [
                for (final h in hours)
                  SizedBox(
                    width: _cw,
                    child: Column(children: [
                      Text((h.pop ?? 0) >= 20 ? '${h.pop}%' : '',
                          style: TextStyle(fontSize: 10.5, color: (h.pop ?? 0) >= 60 ? const Color(0xFF2F7DD1) : const Color(0xFF8DB4E2), fontWeight: FontWeight.w700)),
                      if (h.rain.isNotEmpty) Text(h.rain.replaceAll('1mm 미만', '~1mm').replaceAll('.0', ''), style: const TextStyle(fontSize: 9.5, color: kMute)),
                    ]),
                  ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  String _label(List<Hour> hs, int i) {
    if (i == 0) return '지금';
    final h = hs[i].t.hour;
    if (h == 0) return '내일';
    return '$h시';
  }
}

class _TempLine extends CustomPainter {
  final List<double?> temps;
  final double cw;
  _TempLine(this.temps, this.cw);

  @override
  void paint(Canvas canvas, Size size) {
    final vs = temps.whereType<double>().toList();
    if (vs.isEmpty) return;
    final lo = vs.reduce(math.min), hi = vs.reduce(math.max);
    final span = math.max(hi - lo, 4.0);
    const top = 16.0, bottom = 6.0;
    double y(double t) => top + (size.height - top - bottom) * (1 - (t - lo) / span);
    final line = Paint()
      ..color = const Color(0xFFB8BEC9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path();
    var started = false;
    for (var i = 0; i < temps.length; i++) {
      final t = temps[i];
      if (t == null) continue;
      final p = Offset(cw * i + cw / 2, y(t));
      started ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
      started = true;
    }
    canvas.drawPath(path, line);
    final dot = Paint()..color = kInk;
    for (var i = 0; i < temps.length; i++) {
      final t = temps[i];
      if (t == null) continue;
      final p = Offset(cw * i + cw / 2, y(t));
      canvas.drawCircle(p, 2.2, dot);
      final tp = TextPainter(
        text: TextSpan(text: '${t.round()}°', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 11.5, fontWeight: FontWeight.w700, color: kInk)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - tp.height - 3));
    }
  }

  @override
  bool shouldRepaint(covariant _TempLine old) => old.temps != temps;
}

// ---------------- 특보 띠 ----------------

Color alertColor(Alert a) => a.kind == '황사'
    ? const Color(0xFFB7791F)
    : a.warning
        ? const Color(0xFFD93A3A)
        : const Color(0xFFE07A10);

String _alertTip(Alert a) => switch (a.kind) {
      '폭염' => '한낮(12~17시) 바깥 활동을 줄이고 물을 자주 드세요.',
      '한파' => '수도·보일러 동파에 조심하고 따뜻하게 입으세요.',
      '호우' => '저지대·하천 주변은 피하고 배수구를 살펴 주세요.',
      '대설' => '눈길 미끄럼에 조심하고 차량 이동을 줄이세요.',
      '황사' => '외출 땐 마스크, 창문은 닫아 두세요.',
      '태풍' => '창문을 단단히 잠그고 바깥 물건을 치워 주세요.',
      '강풍' => '간판·화분 등 날아갈 물건을 살펴 주세요.',
      _ => '불씨 관리에 조심해 주세요.',
    };

class _AlertBar extends StatelessWidget {
  final Alert a;
  const _AlertBar({required this.a});
  @override
  Widget build(BuildContext context) {
    final c = alertColor(a);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: c.withValues(alpha: 0.3))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.campaign_outlined, size: 19, color: c)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.name} 발효 중', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c, letterSpacing: -0.3)),
            const SizedBox(height: 2),
            Text(_alertTip(a), style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.4)),
          ]),
        ),
      ]),
    );
  }
}

// ---------------- 아침 알림 설정 ----------------
// 설정만 이 기능이 갖고, 실제 알림 보내기는 본부 공용 알림 기능이 맡는다 (requests/ 에 요청).
//   weather.alarm = '1' | '0',  weather.alarmTime = '07:00'
class _AlarmCard extends StatefulWidget {
  const _AlarmCard();
  @override
  State<_AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<_AlarmCard> {
  bool on = false;
  String time = '07:00';

  @override
  void initState() {
    super.initState();
    () async {
      final a = await prefGet('weather.alarm'), t = await prefGet('weather.alarmTime');
      if (!mounted) return;
      setState(() {
        on = a == '1';
        time = t ?? time;
      });
    }();
  }

  Future<void> _pick() async {
    final p = time.split(':');
    final r = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 7, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0),
      helpText: '알림 받을 시각',
    );
    if (r == null) return;
    final v = '${_2(r.hour)}:${_2(r.minute)}';
    await prefSet('weather.alarmTime', v);
    setState(() => time = v);
  }

  String get _timeText {
    final p = time.split(':');
    final h = int.tryParse(p[0]) ?? 7;
    final m = p.length > 1 ? p[1] : '00';
    return '${h < 12 ? '오전' : '오후'} ${h == 0 ? 12 : h > 12 ? h - 12 : h}:$m';
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: cardBox(),
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
        child: Row(children: [
          Image.asset('assets/art/tip_bell.png', width: 30, height: 30, filterQuality: FilterQuality.medium), // 12-02: 입체 종
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const MixTitle('아침', '날씨 알림', size: 13.5),
              const SizedBox(height: 2),
              Text(on ? '$_timeText · 비·미세먼지·특보가 있는 날만 보내요' : '비·미세먼지·특보가 있는 날만 아침에 알려 드려요',
                  style: const TextStyle(fontSize: 11, color: kSub, height: 1.3)),
            ]),
          ),
          if (on)
            TextButton(
              onPressed: _pick,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 34)),
              child: Text(_timeText, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          Switch(
            value: on,
            onChanged: (v) async {
              await prefSet('weather.alarm', v ? '1' : '0');
              setState(() => on = v);
              if (v && context.mounted) toast(context, '알림은 앱 다음 업데이트부터 받아 보실 수 있어요');
            },
          ),
        ]),
      );
}



// 「홈 맨 위에 날씨 하늘」 켜고 끄기 (12-07 대표님) — 꺼도 홈 아래 날씨 카드는 그대로
class _HomeTopToggle extends StatefulWidget {
  const _HomeTopToggle();
  @override
  State<_HomeTopToggle> createState() => _HomeTopToggleState();
}

class _HomeTopToggleState extends State<_HomeTopToggle> {
  @override
  Widget build(BuildContext context) {
    final on = !isHidden(kWeatherTopId);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => _set(!on),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 0, 2),
        child: Row(children: [
          Expanded(
            child: Text(on ? '홈 맨 위에 날씨 하늘이 보여요' : '홈 맨 위에 날씨 하늘 띄우기',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? kInk : kSub, letterSpacing: -0.3)),
          ),
          Switch.adaptive(value: on, onChanged: _set),
        ]),
      ),
    );
  }

  Future<void> _set(bool v) async {
    if (v) {
      await setHomeCardOn(kWeatherTopId);
    } else {
      await setHomeCardOff(kWeatherTopId);
    }
    if (!mounted) return;
    setState(() {});
    toast(context, v ? '홈 맨 위에 날씨 하늘을 띄웠어요' : '홈 맨 위는 우리 단지 그림으로 바꿨어요');
  }
}
