// 우리동네 문화 칸 자료 연결 (12-09) — collector/features/culture.py 가 모은 전국 자료
//   culture/library · museum · movie · show (0.1도 칸, lib/core/places.dart)
//   culture/class/s/<시도>_<시군구>.json (평생학습 강좌 — 좌표가 없어 시군구별)
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/places.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';

bool _isExhibit(Place p) => p.sub.contains('전시') || p.sub.contains('미술');

Future<List<(Place, double)>> libraryNear(LatLng at) => tilePlaces('culture/library', at, km: 6);
Future<List<(Place, double)>> movieNear(LatLng at) => tilePlaces('culture/movie', at, km: 10);

Future<List<(Place, double)>> showNear(LatLng at) async {
  final v = await tilePlaces('culture/show', at, km: 15);
  return v.where((x) => !_isExhibit(x.$1)).toList();
}

/// 전시: 지금 하는 전시(한눈에보는문화정보) 먼저, 그다음 가까운 박물관·미술관
Future<List<(Place, double)>> exhibitNear(LatLng at) async {
  final r = await Future.wait([tilePlaces('culture/show', at, km: 15), tilePlaces('culture/museum', at, km: 15)]);
  return [...r[0].where((x) => _isExhibit(x.$1)), ...r[1]];
}

String showLine(Place p, double m) => [if (p.sub.isNotEmpty) p.sub, if (p.period.isNotEmpty) p.period, if (p.addr.isNotEmpty) p.addr, distText(m)].join(' · ');

Widget wedTop(DateTime now) {
  final w = nextWednesday(now);
  final today = w.day == now.day && w.month == now.month;
  final movie = movieWednesday(w);
  return Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: BoxDecoration(color: kSoft, borderRadius: BorderRadius.circular(5)),
    child: Text(
      '${today ? '오늘' : '${w.month}월 ${w.day}일(수)'}은 문화가 있는 날 · ${movie ? '영화 할인 오후 5~9시' : '이번 수요일은 영화 할인 없음 (둘째·마지막 수요일만)'}',
      style: const TextStyle(fontSize: 12, height: 1.4, color: kInk),
    ),
  );
}

// ---------------- 문화강좌 (시군구별) ----------------
class Lecture {
  final String name, org, place, addr, tel, url, time, day, who, how, fee, cap, rm;
  final List<String> d, rc;
  const Lecture(this.name, this.org, this.place, this.addr, this.tel, this.url, this.time, this.day, this.who, this.how, this.fee, this.cap, this.rm, this.d, this.rc);
}

/// 단지 주소 → 「인천_연수구」
String sggKey(String addr) {
  final w = addr.split(' ');
  if (w.length < 2) return '';
  final s = w[0].length > 2 ? w[0].substring(0, 2) : w[0];
  return s == '세종' ? '세종_세종' : '${s}_${w[1]}';
}

Future<List<Lecture>> lecturesOf(String addr) async {
  final k = sggKey(addr);
  if (k.isEmpty) return const [];
  final j = await getJson('${dataBase}culture/class/s/$k.json');
  final p = j is Map ? j['p'] : null;
  List<String> ls(dynamic v) => v is List ? [for (final e in v) '${e ?? ''}'] : const ['', ''];
  return [
    if (p is List)
      for (final e in p)
        if (e is Map)
          Lecture('${e['n'] ?? ''}', '${e['org'] ?? ''}', '${e['place'] ?? ''}', '${e['a'] ?? ''}', '${e['tel'] ?? ''}', '${e['u'] ?? ''}', '${e['t'] ?? ''}', '${e['day'] ?? ''}', '${e['who'] ?? ''}', '${e['how'] ?? ''}',
              '${e['fee'] ?? ''}', '${e['cap'] ?? ''}', '${e['rm'] ?? ''}', ls(e['d']), ls(e['rc'])),
  ];
}

String _md(String s) => s.length < 8 ? '' : '${int.parse(s.substring(4, 6))}.${int.parse(s.substring(6, 8))}';

class ClassPage extends StatefulWidget {
  final Complex complex;
  const ClassPage({super.key, required this.complex});
  @override
  State<ClassPage> createState() => _ClassState();
}

class _ClassState extends State<ClassPage> {
  late final Future<List<Lecture>> all = lecturesOf(widget.complex.addr);
  String f = '';

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final today = '${n.year}${n.month.toString().padLeft(2, '0')}${n.day.toString().padLeft(2, '0')}';
    return DetailPage(
      title: '문화강좌',
      icon: 'class',
      body: FutureBuilder<List<Lecture>>(
        future: all,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
          var v = snap.data ?? const <Lecture>[];
          bool open(Lecture l) => l.rc[1].length == 8 && l.rc[1].compareTo(today) >= 0 && (l.rc[0].isEmpty || l.rc[0].compareTo(today) <= 0);
          bool free(Lecture l) => l.fee.isEmpty || l.fee.replaceAll(RegExp(r'\D'), '') == '0' || l.fee.contains('무료');
          v = v.where((l) => switch (f) { '접수 중' => open(l), '무료' => free(l), '어린이' => l.who.contains('아동') || l.who.contains('어린이') || l.who.contains('초등'), '어르신' => l.who.contains('노인') || l.who.contains('어르신'), _ => true }).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 30), children: [
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in ['', '접수 중', '무료', '어린이', '어르신'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(c.isEmpty ? '전체' : c),
                      selected: f == c,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: f == c ? Colors.white : kInk),
                      selectedColor: kBlue,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: f == c ? kBlue : kLine),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      onSelected: (_) => setState(() => f = c),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            Text('${sggKey(widget.complex.addr).replaceAll('_', ' ')} 강좌 ${v.length}개 · 접수 마감 가까운 순', style: T.small),
            if (v.isEmpty)
              const Padding(padding: EdgeInsets.fromLTRB(4, 24, 4, 10), child: Text('지금 우리 구에 올라온 강좌가 없어요.\n주민센터·도서관 강좌가 올라오면 바로 보여 드려요.', style: T.small, textAlign: TextAlign.center)),
            for (final l in v.take(150))
              InkWell(
                onTap: () => _show(context, l),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                        const SizedBox(height: 2),
                        Text([l.org, if (l.day.isNotEmpty) l.day, if (l.time.isNotEmpty) l.time].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    if (open(l)) Pill('접수 ~${_md(l.rc[1])}', color: kBlue, bg: kSoft) else if (free(l)) const Pill('무료'),
                  ]),
                ),
              ),
            const SizedBox(height: 14),
            const Text('공공데이터포털 전국평생학습강좌표준데이터 기준이에요. 신청은 운영 기관 홈페이지·전화로 해 주세요.', style: T.tiny),
          ]);
        },
      ),
    );
  }

  void _show(BuildContext context, Lecture l) => showSheet(
        context,
        (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 20), children: [
          Text(l.name, style: T.h1),
          const SizedBox(height: 8),
          for (final (k, v) in [
            ('기관', l.org),
            ('기간', [_md(l.d[0]), _md(l.d[1])].where((x) => x.isNotEmpty).join('~')),
            ('요일·시간', [l.day, l.time].where((x) => x.isNotEmpty).join(' ')),
            ('대상', l.who),
            ('방식', l.how),
            ('수강료', l.fee.isEmpty ? '' : (RegExp(r'^\d+$').hasMatch(l.fee) ? '${l.fee}원' : l.fee)),
            ('정원', l.cap.isEmpty ? '' : '${l.cap}명'),
            ('접수', [[_md(l.rc[0]), _md(l.rc[1])].where((x) => x.isNotEmpty).join('~'), l.rm].where((x) => x.isNotEmpty).join(' · ')),
            ('장소', [l.place, l.addr].where((x) => x.isNotEmpty).join(' · ')),
            ('전화', l.tel),
          ])
            if (v.isNotEmpty)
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
            if (l.tel.isNotEmpty) ...[Expanded(child: Btn('전화', icon: 'phone', h: 42, onTap: () => callTel(l.tel))), const SizedBox(width: 10)],
            if (l.url.startsWith('http')) Expanded(child: Btn('신청하러 가기', h: 42, primary: true, onTap: () => openUrl(l.url))),
          ]),
        ]),
      );
}
