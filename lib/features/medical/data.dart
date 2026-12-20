// 의료·안전 — 자료 (12-10 대표님: 다른 앱 「의료·안전」 참고해 도입)
//  응급실: 약국 방이 모은 전국 응급실(er.json, 위치·직통 전화) + 국립중앙의료원 실시간 가용 병상(화면 열 때)
//  병·의원: 심평원 병원정보(반경 3km) + 국립중앙의료원 오늘 진료시간
//  아이 진료: 육아 칸의 소아과·밤 진료 자료를 그대로 씀
//  약국: 약국 칸 자료(지금 문 연 곳)
import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/dg.dart';
import '../../core/places.dart' as cp;
import '../pharmacy/data.dart' as ph;
import '../phonebook/data.dart' as pb;

String _tag(String x, String t) => RegExp('<$t>([^<]*)</$t>').firstMatch(x)?.group(1)?.trim() ?? '';
String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');
String _hm(String s) => s.length == 4 ? '${s.substring(0, 2)}:${s.substring(2)}' : '';

/// 응급실 한 곳 + 실시간 빈 병상
class ErRoom {
  final ph.Place p;
  final double m; // 거리(미터)
  final int? beds; // 응급실 가용 병상 (null = 실시간 정보 없음)
  final DateTime? at; // 병원이 올린 시각
  final String tel; // 응급실 직통 (없으면 대표 번호)
  const ErRoom(this.p, this.m, this.beds, this.at, this.tel);

  /// 「12분 전 기준」
  String get ago {
    final a = at;
    if (a == null) return '';
    final d = DateTime.now().difference(a).inMinutes;
    if (d < 1) return '방금 기준';
    if (d < 60) return '$d분 전 기준';
    if (d < 60 * 24) return '${d ~/ 60}시간 전 기준';
    return '';
  }
}

// 시도 이름 → 실시간 병상 (hpid → (병상, 시각, 전화)) · 1분 묶어 두기
final Map<String, (DateTime, Future<Map<String, (int, DateTime?, String)>>)> _live = {};

Future<Map<String, (int, DateTime?, String)>> _bedsOf(String sido) {
  final c = _live[sido];
  if (c != null && DateTime.now().difference(c.$1).inSeconds < 60) return c.$2;
  final f = () async {
    final out = <String, (int, DateTime?, String)>{};
    try {
      final r = await dgGet(
          'https://apis.data.go.kr/B552657/ErmctInfoInqireService/getEmrrmRlttmUsefulSckbdInfoInqire?STAGE1=${Uri.encodeQueryComponent(sido)}&pageNo=1&numOfRows=500',
          cache: 60);
      for (final m in RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(utf8.decode(r.bodyBytes))) {
        final x = m.group(1)!;
        final id = _tag(x, 'hpid');
        final n = int.tryParse(_tag(x, 'hvec'));
        if (id.isEmpty || n == null) continue;
        final d = _tag(x, 'hvidate');
        DateTime? t;
        if (d.length >= 12) {
          t = DateTime.tryParse('${d.substring(0, 8)}T${d.substring(8, 12)}00');
        }
        out[id] = (n, t, _tag(x, 'dutyTel3'));
      }
    } catch (_) {}
    if (out.isEmpty) _live.remove(sido);
    return out;
  }();
  _live[sido] = (DateTime.now(), f);
  return f;
}

// 주소 첫 낱말 → 국립중앙의료원이 받는 시도 이름
String _sido(String addr) {
  final w = addr.trim().split(RegExp(r'\s+')).firstOrNull ?? '';
  const full = {
    '서울': '서울특별시', '부산': '부산광역시', '대구': '대구광역시', '인천': '인천광역시', '광주': '광주광역시', '대전': '대전광역시', '울산': '울산광역시',
    '세종': '세종특별자치시', '경기': '경기도', '강원': '강원특별자치도', '강원도': '강원특별자치도', '충북': '충청북도', '충남': '충청남도', '전북': '전북특별자치도',
    '전라북도': '전북특별자치도', '전남': '전라남도', '경북': '경상북도', '경남': '경상남도', '제주': '제주특별자치도', '제주도': '제주특별자치도',
  };
  return full[w] ?? w;
}

/// 가까운 응급실 n곳 + 실시간 빈 병상 (거리순)
Future<List<ErRoom>> ersLive(LatLng at, {int n = 6}) async {
  final list = await ph.ersNear(at, n: n);
  final sidos = {for (final p in list) _sido(p.addr)}..remove('');
  final live = <String, (int, DateTime?, String)>{};
  for (final m in await Future.wait(sidos.map(_bedsOf))) {
    live.addAll(m);
  }
  return [
    for (final p in list)
      () {
        final l = live[p.id];
        final tel = (l?.$3.isNotEmpty ?? false) ? l!.$3 : (p.tel2.isNotEmpty ? p.tel2 : p.tel);
        return ErRoom(p, meters(at, p.pos), l?.$1, l?.$2, tel);
      }(),
  ];
}

/// 가까운 병·의원 (3km) — 지금 진료 중인 곳 먼저. 소아과·치과·한의원 등 과목은 sub 로
Future<List<(cp.Place, double)>> hospsNear(LatLng at) async {
  final lat = at.latitude.toStringAsFixed(6), lng = at.longitude.toStringAsFixed(6);
  final hira = dgGet('https://apis.data.go.kr/B551182/hospInfoServicev2/getHospBasisList?pageNo=1&numOfRows=200&xPos=$lng&yPos=$lat&radius=3000&_type=json', cache: 3600);
  final nmc = dgGet('https://apis.data.go.kr/B552657/HsptlAsembySearchService/getHsptlMdcncLcinfoInqire?WGS84_LON=$lng&WGS84_LAT=$lat&pageNo=1&numOfRows=400', cache: 1800);
  final byTel = <String, (String, String)>{}, byName = <String, (String, String)>{};
  final nmcAll = <String>[]; // 12-12: 심평원 목록이 서버 오류로 비는 날 대신 쓸 자료
  try {
    final r = await nmc;
    for (final m in RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(utf8.decode(r.bodyBytes))) {
      final x = m.group(1)!;
      nmcAll.add(x);
      final s = _hm(_tag(x, 'startTime')), e = _hm(_tag(x, 'endTime'));
      if (s.isEmpty || e.isEmpty) continue;
      final tel = _digits(_tag(x, 'dutyTel1'));
      if (tel.isNotEmpty) byTel[tel] = (s, e);
      byName[_tag(x, 'dutyName').replaceAll(' ', '')] = (s, e);
    }
  } catch (_) {}
  final out = <(cp.Place, double)>[];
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
        final kind = '${it['clCdNm'] ?? ''}';
        if (kind.contains('약국')) continue;
        final h = byTel[_digits(tel)] ?? byName[name.replaceAll(' ', '')];
        final p = cp.Place(
          id: '${it['ykiho'] ?? name}',
          name: name,
          sub: kind,
          addr: '${it['addr'] ?? ''}',
          tel: tel,
          url: '${it['hospUrl'] ?? ''}',
          pos: LatLng(y, x),
          tags: [if (h != null && h.$2.compareTo('20:00') >= 0) '야간 진료'],
          hours: h == null ? const [] : [h.$1, h.$2, h.$1, h.$2, h.$1, h.$2],
        );
        out.add((p, meters(at, p.pos)));
      }
    }
  } catch (_) {}
  // 12-12 대표님 「병의원 안 나옴」: 심평원 목록이 비면 국립중앙의료원 자료로 (3km)
  if (out.isEmpty) {
    for (final x in nmcAll) {
      final y = double.tryParse(_tag(x, 'latitude')), lx = double.tryParse(_tag(x, 'longitude'));
      if (y == null || lx == null) continue;
      final kind = _tag(x, 'dutyDivName');
      if (kind.contains('약국')) continue;
      final s = _hm(_tag(x, 'startTime')), e = _hm(_tag(x, 'endTime'));
      final h = s.isEmpty || e.isEmpty ? null : (s, e);
      final p = cp.Place(
        id: 'nmc-${_tag(x, 'hpid')}',
        name: _tag(x, 'dutyName'),
        sub: kind,
        addr: _tag(x, 'dutyAddr'),
        tel: _tag(x, 'dutyTel1'),
        url: '',
        pos: LatLng(y, lx),
        tags: [if (h != null && h.$2.compareTo('20:00') >= 0) '야간 진료'],
        hours: h == null ? const [] : [h.$1, h.$2, h.$1, h.$2, h.$1, h.$2],
      );
      final d = meters(at, p.pos);
      if (d <= 3000) out.add((p, d));
    }
  }
  // 12-19 수정 지시서 1-3: 정부 두 곳이 다 비어도 같은 앱 「동네 가게」엔 병원이 수백 곳 — 그 자료(소상공인·카카오)로 3km 안을 보여 준다
  //   (진료시간은 없으니 「진료시간 확인」으로 나옴, 「정부 자료가 없어요」는 정말 한 곳도 없을 때만)
  if (out.isEmpty) {
    final c = complex.value;
    if (c != null) {
      try {
        for (final s in await pb.shopsOf(c.areaId, at: c)) {
          if (!s.cats.contains('hosp') || s.name.contains('*')) continue;
          final pos = LatLng(s.lat, s.lng);
          final d = meters(at, pos);
          if (d > 3000) continue;
          out.add((cp.Place(id: 'pb-${s.id}', name: s.name, sub: s.sub, addr: s.addr, tel: s.tel, pos: pos), d));
        }
      } catch (_) {}
    }
  }
  final now = DateTime.now();
  out.sort((a, b) {
    final oa = a.$1.reachRank(now, a.$2), ob = b.$1.reachRank(now, b.$2); // 12-20: 곧 진료 끝나는 곳은 넉넉한 곳 아래로
    return oa != ob ? oa - ob : a.$2.compareTo(b.$2);
  });
  return out;
}

/// 지금 문 연 약국 (5km, 거리순) — 약국 칸 자료
Future<List<(ph.Place, double, ph.OpenState)>> pharmsOpen(LatLng at, {int n = 8}) async {
  final now = DateTime.now();
  final all = await ph.placesNear(at);
  // 12-20 대표님: 넉넉히 영업 중인 곳(가까운 순) 먼저, 가는 길에 닫힐 곳은 그 아래
  final open = ph.byEnoughTime([for (final p in all) if (p.isPharm && p.stateAt(now).open) p], at, now);
  return [for (final p in open.take(n)) (p, meters(at, p.pos), p.stateAt(now))];
}
