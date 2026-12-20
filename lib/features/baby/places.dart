// 육아 칸 자료 연결 (12-09)
// 소아과·밤 진료: 화면 열 때 바로 — 심평원 병원정보(진료과목 소아청소년과) + 국립중앙의료원 오늘 진료시간(전화번호·이름으로 맞춤)
// 놀이터: collector/features/baby.py 가 모은 전국 어린이놀이시설 (baby/play)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/dg.dart';
import '../../core/places.dart';
import '../../core/theme.dart';

String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');
String _tag(String x, String t) => RegExp('<$t>([^<]*)</$t>').firstMatch(x)?.group(1)?.trim() ?? '';
String _hm(String s) => s.length == 4 ? '${s.substring(0, 2)}:${s.substring(2)}' : '';

/// 가까운 소아과 (5km) — 오늘 진료시간이 맞춰지면 hours 에 넣는다 (일주일 칸 모두 오늘 시간으로 → 오늘만 판단)
Future<List<(Place, double)>> pedsNear(LatLng at) async {
  final lat = at.latitude.toStringAsFixed(6), lng = at.longitude.toStringAsFixed(6);
  final hira = dgGet('https://apis.data.go.kr/B551182/hospInfoServicev2/getHospBasisList?pageNo=1&numOfRows=150&dgsbjtCd=11&xPos=$lng&yPos=$lat&radius=5000&_type=json', cache: 3600);
  final nmc = dgGet('https://apis.data.go.kr/B552657/HsptlAsembySearchService/getHsptlMdcncLcinfoInqire?WGS84_LON=$lng&WGS84_LAT=$lat&pageNo=1&numOfRows=300', cache: 1800);
  final out = <(Place, double)>[];
  // 오늘 진료시간: 전화번호 → (시작, 끝), 이름 → (시작, 끝)
  final byTel = <String, (String, String)>{}, byName = <String, (String, String)>{};
  final nmcPeds = <String>[]; // 12-12: 심평원 목록이 서버 장애로 비면 쓸 국립중앙의료원 쪽 소아과
  try {
    final r = await nmc;
    for (final m in RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(utf8.decode(r.bodyBytes))) {
      final x = m.group(1)!;
      if (RegExp(r'소아|어린이|아동|키즈|아이').hasMatch(_tag(x, 'dutyName'))) nmcPeds.add(x);
      final s = _hm(_tag(x, 'startTime')), e = _hm(_tag(x, 'endTime'));
      if (s.isEmpty || e.isEmpty) continue;
      final tel = _digits(_tag(x, 'dutyTel1'));
      if (tel.isNotEmpty) byTel[tel] = (s, e);
      byName[_tag(x, 'dutyName').replaceAll(' ', '')] = (s, e);
    }
  } catch (_) {}
  try {
    final r = await hira;
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    var items = (((j is Map ? j['response'] : null) as Map?)?['body'] as Map?)?['items'];
    if (items is Map) items = items['item'];
    if (items is Map) items = [items];
    if (items is List) {
      for (final it in items) {
        if (it is! Map) continue;
        final y = double.tryParse('${it['YPos'] ?? ''}'), x = double.tryParse('${it['XPos'] ?? ''}');
        if (y == null || x == null) continue;
        final name = '${it['yadmNm'] ?? ''}', tel = '${it['telno'] ?? ''}';
        final h = byTel[_digits(tel)] ?? byName[name.replaceAll(' ', '')];
        final kind = '${it['clCdNm'] ?? ''}';
        final drs = int.tryParse('${it['drTotCnt'] ?? ''}') ?? 0;
        final ped = int.tryParse('${it['mdeptSdrCnt'] ?? ''}') ?? 0; // 전문의 수 (전체 과)
        final p = Place(
          id: '${it['ykiho'] ?? name}',
          name: name,
          sub: kind,
          addr: '${it['addr'] ?? ''}',
          tel: tel,
          url: '${it['hospUrl'] ?? ''}',
          pos: LatLng(y, x),
          tags: [if (h != null && h.$2.compareTo('20:00') >= 0) '야간 진료', if (h != null && DateTime.now().weekday >= 6) '오늘 휴일 진료'],
          hours: h == null ? const [] : [h.$1, h.$2, h.$1, h.$2, h.$1, h.$2],
          rows: [if (drs > 0) ('의사', '$drs명${ped > 0 ? ' (전문의 $ped명)' : ''}')],
        );
        out.add((p, meters(at, p.pos)));
      }
    }
  } catch (_) {}
  // 12-12 대표님 「아이 진료 안 나옴」: 심평원 목록이 서버 오류(자원 부족)로 비는 날이 있음 → 국립중앙의료원 자료로 대신
  if (out.isEmpty) {
    for (final x in nmcPeds) {
      final y = double.tryParse(_tag(x, 'latitude').isNotEmpty ? _tag(x, 'latitude') : _tag(x, 'wgs84Lat'));
      final lx = double.tryParse(_tag(x, 'longitude').isNotEmpty ? _tag(x, 'longitude') : _tag(x, 'wgs84Lon'));
      if (y == null || lx == null) continue;
      final name = _tag(x, 'dutyName'), tel = _tag(x, 'dutyTel1');
      final s = _hm(_tag(x, 'startTime')), e = _hm(_tag(x, 'endTime'));
      final h = s.isEmpty || e.isEmpty ? null : (s, e);
      final p = Place(
        id: 'nmc-${_tag(x, 'hpid').isNotEmpty ? _tag(x, 'hpid') : name}',
        name: name,
        sub: _tag(x, 'dutyDivName'),
        addr: _tag(x, 'dutyAddr'),
        tel: tel,
        url: '',
        pos: LatLng(y, lx),
        tags: [if (h != null && h.$2.compareTo('20:00') >= 0) '야간 진료', if (h != null && DateTime.now().weekday >= 6) '오늘 휴일 진료'],
        hours: h == null ? const [] : [h.$1, h.$2, h.$1, h.$2, h.$1, h.$2],
        rows: const [],
      );
      final d = meters(at, p.pos);
      if (d <= 5000) out.add((p, d));
    }
  }
  out.sort((a, b) {
    // 지금 진료 중인 곳 먼저, 그다음 가까운 순
    final now = DateTime.now();
    final oa = a.$1.reachRank(now, a.$2), ob = b.$1.reachRank(now, b.$2); // 12-20: 곧 진료 끝나는 곳은 넉넉한 곳 아래로
    return oa != ob ? oa - ob : a.$2.compareTo(b.$2);
  });
  return out;
}

/// 밤·휴일에 여는 소아과 — 오늘 저녁 8시 넘어서까지 진료하거나, 주말·공휴일인데 오늘 진료하는 곳
Future<List<(Place, double)>> nightPeds(LatLng at) async {
  final v = await pedsNear(at);
  return v.where((x) => x.$1.tags.isNotEmpty).toList();
}

Widget pedsTop(bool night) => Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: const Color(0xFFFFF4D6), borderRadius: BorderRadius.circular(5)),
      child: Text(
        night
            ? '오늘 저녁 8시 넘어서까지 또는 휴일에 진료하는 소아청소년과예요. 숨쉬기 힘들어하거나 경련이 있으면 바로 119에 전화하세요.'
            : '「지금 열림」은 국립중앙의료원에 올라온 오늘 진료시간 기준이에요. 점심시간·접수 마감은 병원마다 달라요.',
        style: const TextStyle(fontSize: 12, height: 1.4, color: kInk),
      ),
    );

Future<List<(Place, double)>> playNear(LatLng at) => tilePlaces('baby/play', at, km: 3);
