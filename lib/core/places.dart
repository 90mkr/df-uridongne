// 장소 목록 공용 화면 (12-09 — 육아·문화·학교가 같이 씀)
// 자료: collector/placetiles.py 가 web/data/<기능>/<종류>/t/<칸>.json 으로 모아 둔 전국 장소 (0.1도 칸)
// 화면: 지도 먼저 (대표님 11-23: 목록과 지도가 같이 있으면 지도 먼저, 목록은 골라서) · 위에 거르기 알약 · 누르면 아래 창
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'box_tabs.dart';
import 'data.dart';
import 'feature.dart';
import 'icons.dart';
import 'map.dart';
import 'nav.dart';
import 'theme.dart';
import 'ui.dart';

/// 바뀐 행정구역 이름으로 (12-19: 「인천광역시 남구」 → 미추홀구, 2018년 변경)
String fixOldAddr(String a) => a.replaceFirstMapped(RegExp(r'^(인천(?:광역시)?)\s+남구(?=\s)'), (m) => '${m[1]} 미추홀구');

class Place {
  final String id, name, sub, addr, tel, url, off, img;
  final LatLng pos;
  final List<String> tags;
  final List<(String, String)> rows;
  final List<String> hours; // [평일 열기, 닫기, 토 열기, 닫기, 일·공휴일 열기, 닫기]
  final List<String> dates; // [시작 YYYYMMDD, 끝]
  const Place({
    required this.id,
    required this.name,
    this.sub = '',
    this.addr = '',
    this.tel = '',
    this.url = '',
    this.off = '',
    this.img = '',
    required this.pos,
    this.tags = const [],
    this.rows = const [],
    this.hours = const [],
    this.dates = const [],
  });

  static Place? fromJson(Map j) {
    final y = (j['y'] as num?)?.toDouble(), x = (j['x'] as num?)?.toDouble();
    if (y == null || x == null) return null;
    List<String> ls(dynamic v) => v is List ? [for (final e in v) '${e ?? ''}'] : const [];
    return Place(
      id: '${j['id'] ?? j['n']}',
      name: '${j['n'] ?? ''}',
      sub: '${j['s'] ?? ''}',
      addr: fixOldAddr('${j['a'] ?? ''}'),
      tel: '${j['tel'] ?? ''}',
      url: '${j['u'] ?? ''}',
      off: '${j['off'] ?? ''}',
      img: '${j['img'] ?? ''}',
      pos: LatLng(y, x),
      tags: ls(j['g']),
      rows: [
        if (j['r'] is List)
          for (final r in j['r'] as List)
            if (r is List && r.length >= 2) ('${r[0]}', '${r[1]}'),
      ],
      hours: ls(j['w']),
      dates: ls(j['d']),
    );
  }

  static const _wd = ['', '월', '화', '수', '목', '금', '토', '일'];

  /// 오늘 여는 시간 「09:00~18:00」 (모르면 빈 글)
  String hoursOn(DateTime t) {
    if (hours.length < 6) return '';
    final i = t.weekday == DateTime.sunday ? 4 : (t.weekday == DateTime.saturday ? 2 : 0);
    final a = hours[i], b = hours[i + 1];
    if (a.isEmpty || b.isEmpty || (a == '00:00' && b == '00:00')) return '';
    return '$a~$b';
  }

  /// 쉬는 날 글에 오늘 요일이 들어 있으면 true (「매주 월요일」 등)
  bool offOn(DateTime t) {
    if (off.isEmpty) return false;
    final d = _wd[t.weekday];
    // 「매주 월요일」·「일+월+법정공휴일」·「월요일 휴관」 — 앞뒤가 다른 한글·숫자면 요일이 아님 (「1월1일」·「공휴일」)
    return RegExp('(^|[^가-힣0-9])$d(요일)?(?=[^가-힣0-9]|\$|휴)').hasMatch(off) && !off.contains('$d요일 제외');
  }

  /// 지금 열려 있나 (모르면 null)
  bool? openAt(DateTime t) {
    if (offOn(t)) return false;
    final h = hoursOn(t);
    if (h.isEmpty) return null;
    int m(String s) => int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3, 5));
    try {
      final p = h.split('~');
      final now = t.hour * 60 + t.minute;
      final a = m(p[0]), b = m(p[1]);
      return b > a ? now >= a && now < b : now >= a || now < b;
    } catch (_) {
      return null;
    }
  }

  /// 12-20 대표님: 지금 열려 있으면 닫을 때까지 남은 분 (모르거나 닫혀 있으면 null)
  int? minsLeftAt(DateTime t) {
    if (openAt(t) != true) return null;
    try {
      final p = hoursOn(t).split('~');
      int m(String s) => int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3, 5));
      final now = t.hour * 60 + t.minute, a = m(p[0]), b = m(p[1]);
      return b > a || now < b ? b - now : b + 1440 - now;
    } catch (_) {
      return null;
    }
  }

  /// 12-20 대표님: 지금 진료 순서 — 0 가는 동안 닫지 않을 곳(1km당 3분 + 여유 15분, 진료시간 모르면 여기) · 1 곧 끝남 · 2 닫음
  int reachRank(DateTime t, double meters) {
    final o = openAt(t);
    if (o != true) return 2;
    final left = minsLeftAt(t);
    return left == null || left >= meters / 1000 * 3 + 15 ? 0 : 1;
  }

  /// 행사 기간 「12.1~12.31」
  String get period {
    if (dates.length < 2 || dates[0].length < 8) return '';
    String f(String s) => s.length < 8 ? '' : '${int.parse(s.substring(4, 6))}.${int.parse(s.substring(6, 8))}';
    return dates[1].length < 8 || dates[1] == dates[0] ? f(dates[0]) : '${f(dates[0])}~${f(dates[1])}';
  }
}

final Map<String, Future<List<Place>>> _tiles = {};

/// 모아 둔 전국 장소 중 at 둘레 km 안 — 가까운 순 (장소, 미터)
Future<List<(Place, double)>> tilePlaces(String path, LatLng at, {double km = 5}) async {
  const tile = 10;
  final r = (km / 11).ceil().clamp(1, 3);
  final ty = (at.latitude * tile).floor(), tx = (at.longitude * tile).floor();
  final keys = [for (var dy = -r; dy <= r; dy++) for (var dx = -r; dx <= r; dx++) '${ty + dy}_${tx + dx}'];
  final lists = await Future.wait([
    for (final k in keys)
      _tiles.putIfAbsent('$path/$k', () async {
        final j = await getJsonKept('$dataBase$path/t/$k.json', kKeepWeek);
        final p = j is Map ? j['p'] : null;
        return [if (p is List) for (final e in p) if (e is Map) Place.fromJson(e)].whereType<Place>().toList();
      }),
  ]);
  final out = <(Place, double)>[];
  for (final l in lists) {
    for (final p in l) {
      final m = meters(at, p.pos);
      if (m <= km * 1000) out.add((p, m));
    }
  }
  out.sort((a, b) => a.$2.compareTo(b.$2));
  return out;
}

/// 「지금 열림」 알약
Widget openPill(bool? o) {
  if (o == true) return const Pill('지금 열림', color: kBlue, bg: kSoft);
  if (o == false) return const Pill('오늘 쉼', color: Color(0xFFB4232F), bg: Color(0xFFFDECEE));
  return const SizedBox.shrink();
}

/// 장소 자세히 (아래 창)
Future<void> showPlace(BuildContext context, Place p, double m, {String icon = '', Widget? extra}) {
  final now = DateTime.now();
  final h = p.hoursOn(now);
  return showSheet(
    context,
    (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 20), children: [
      Row(children: [
        if (icon.isNotEmpty) ...[LineIcon(icon, size: 26), const SizedBox(width: 8)],
        Expanded(child: Text(p.name, style: T.h1)),
      ]),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (p.sub.isNotEmpty) Pill(p.sub),
        for (final g in p.tags) Pill(g, color: kBlue, bg: kSoft),
        openPill(p.openAt(now)),
        Text(distText(m), style: T.small),
      ]),
      const SizedBox(height: 12),
      // 12-12 대표님: 공연·전시는 누르면 포스터가 보여야 소개 의미가 있음 — 그림이 있는 장소만, 못 받으면 자리 없이
      if (p.img.startsWith('http'))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Container(
              color: const Color(0xFFF4F6F5),
              height: 220,
              alignment: Alignment.center,
              child: Image.network(p.img.replaceFirst('http://', 'https://'),
                  fit: BoxFit.contain, webHtmlElementStrategy: WebHtmlElementStrategy.prefer, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        ),
      if (extra != null) ...[extra, const SizedBox(height: 10)],
      for (final (k, v) in [
        if (p.period.isNotEmpty) ('기간', p.period),
        if (h.isNotEmpty) ('오늘', h),
        if (p.hours.length >= 6 && p.hours[0].isNotEmpty) ('평일', '${p.hours[0]}~${p.hours[1]}'),
        if (p.hours.length >= 6 && p.hours[2].isNotEmpty) ('토요일', '${p.hours[2]}~${p.hours[3]}'),
        if (p.hours.length >= 6 && p.hours[4].isNotEmpty) ('일·공휴일', '${p.hours[4]}~${p.hours[5]}'),
        if (p.off.isNotEmpty) ('쉬는 날', p.off),
        ...p.rows,
        if (p.addr.isNotEmpty) ('주소', p.addr),
        if (p.tel.isNotEmpty) ('전화', p.tel),
      ])
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 70, child: Text(k, style: T.small)),
            Expanded(child: Text(v, style: T.body)),
          ]),
        ),
      const SizedBox(height: 12),
      Row(children: [
        if (p.tel.isNotEmpty) ...[Expanded(child: Btn('전화', icon: 'phone', h: 42, onTap: () => callTel(p.tel))), const SizedBox(width: 10)],
        if (p.url.startsWith('http')) ...[Expanded(child: Btn('홈페이지', h: 42, onTap: () => openUrl(p.url))), const SizedBox(width: 10)],
        Expanded(child: Btn('길찾기', h: 42, primary: true, onTap: () => startNav(ctx, name: p.name, lat: p.pos.latitude, lng: p.pos.longitude))),
      ]),
    ]),
  );
}

/// 장소 화면 — 지도 먼저, 단추로 목록
class PlacesPage extends StatefulWidget {
  final String title, icon, empty, note;
  final LatLng at;
  final String atName;
  final Future<List<(Place, double)>> Function(LatLng at) load;
  final List<String> chips; // 거르기 (첫 칸은 「전체」로 자동). 장소의 sub·꼬리표에 그 말이 있으면 남김
  final bool Function(Place p, String chip)? match;
  final String Function(Place p, double m)? line; // 목록 둘째 줄 (비우면 종류·오늘 시간·거리)
  final Widget? top; // 목록 맨 위 한 줄 안내
  const PlacesPage({
    super.key,
    required this.title,
    required this.icon,
    required this.at,
    required this.atName,
    required this.load,
    this.chips = const [],
    this.match,
    this.line,
    this.top,
    this.empty = '둘레에서 찾지 못했어요',
    this.note = '공공 자료라 실제와 다를 수 있어요. 가기 전에 전화로 확인하세요.',
  });
  @override
  State<PlacesPage> createState() => _PlacesPageState();
}

class _PlacesPageState extends State<PlacesPage> {
  List<(Place, double)>? all;
  String chip = '';
  bool map = false; // 12-09 대표님: 목록이 먼저, 지도는 버튼으로

  @override
  void initState() {
    super.initState();
    widget.load(widget.at).then((v) {
      if (mounted) setState(() => all = v);
    });
  }

  bool _ok(Place p) {
    if (chip.isEmpty) return true;
    final f = widget.match;
    if (f != null) return f(p, chip);
    return p.sub.contains(chip) || p.name.contains(chip) || p.tags.any((g) => g.contains(chip));
  }

  String _line(Place p, double m) {
    final f = widget.line;
    if (f != null) return f(p, m);
    final h = p.hoursOn(DateTime.now());
    return [if (p.sub.isNotEmpty) p.sub, if (p.period.isNotEmpty) p.period, if (h.isNotEmpty) '오늘 $h', distText(m)].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final v = (all ?? const <(Place, double)>[]).where((x) => _ok(x.$1)).toList();
    final now = DateTime.now();
    Widget body;
    if (all == null) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    } else if (v.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          LineIcon(widget.icon, size: 54),
          const SizedBox(height: 12),
          Text(widget.empty, style: T.title, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('${widget.atName} 둘레 기준이에요', style: T.small),
        ]),
      );
    } else if (map) {
      body = DongneMap(
        center: widget.at,
        zoom: 14,
        icon: widget.icon,
        points: [
          for (final x in v.take(200))
            MapPoint(id: x.$1.id, name: x.$1.name, sub: _line(x.$1, x.$2), pos: x.$1.pos, onTap: (ctx) => showPlace(ctx, x.$1, x.$2, icon: widget.icon)),
        ],
      );
    } else {
      body = ListView(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 30), children: [
        if (widget.top != null) ...[widget.top!, const SizedBox(height: 8)],
        Text('${widget.atName} 둘레 · 가까운 순 ${v.length}곳', style: T.small),
        const SizedBox(height: 4),
        for (final x in v.take(120))
          InkWell(
            onTap: () => showPlace(context, x.$1, x.$2, icon: widget.icon),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.$1.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                    const SizedBox(height: 2),
                    Text(_line(x.$1, x.$2), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
                  ]),
                ),
                const SizedBox(width: 8),
                openPill(x.$1.openAt(now)),
              ]),
            ),
          ),
        const SizedBox(height: 14),
        Text(widget.note, style: T.tiny),
      ]);
    }
    return DetailPage(
      title: widget.title,
      icon: widget.icon,
      actions: [
        if ((all ?? const []).isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
            child: MapToggleBtn(onMap: map, onTap: () => setState(() => map = !map)), // 12-12 대표님: 다른 화면과 같은 지도 단추
          ),
      ],
      body: Column(children: [
        if (widget.chips.isNotEmpty) // 12-09 대표님: 위 거르기 버튼도 학교 생활처럼 상자 탭으로
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 0),
            child: BoxTabs(
              labels: ['전체', ...widget.chips],
              on: ['', ...widget.chips].indexOf(chip).clamp(0, widget.chips.length),
              onTap: (i) => setState(() => chip = i == 0 ? '' : widget.chips[i - 1]),
              fontSize: widget.chips.length > 4 ? 13 : 14,
            ),
          ),
        Expanded(child: body),
      ]),
    );
  }
}
