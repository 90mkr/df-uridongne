// 실시간 교통 자료 (이 폴더는 실시간 교통 방만 고침)
//  · 색 도로: 네이버 지도 교통 정보 층 (DnMap traffic: true) — 따로 받을 자료 없음
//  · CCTV·사고·공사: 국가교통정보센터 (12-10 연결) — 해외 접속이 막혀 있고 월 호출 한도가 있어서
//    디자인필 서버(designfeel.kr)의 「DF 교통 중계」 플러그인이 1시간에 한 번 전국 목록을 받아 두고 나눠 준다.
//    영상 자체는 국가교통정보센터 영상 서버에서 휴대폰으로 바로 재생된다.
//  · 경찰청 도시교통정보센터(UTIC, 시내 도로 CCTV·돌발): 12-11 승인 — 열쇠가 등록 서버 주소에서만 열려
//    designfeel.kr 「DF 도시교통 중계」(df-utic-relay)가 대신 받아 준다. 두 곳 자료를 합쳐 보여 준다.
//  · 이웃 제보: 아직 이 휴대폰에만 (나중에 파이어베이스 dn_traffic_reports, 로그인한 사람만, 2시간 뒤 사라짐)
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';

const kTrafficRelay = 'https://designfeel.kr/wp-json/df-traffic/v1/';
const kTrafficSrc = '국가교통정보센터';
const kUticRelay = 'https://designfeel.kr/wp-json/df-utic/v1/';
const kUticSrc = '경찰청 도시교통정보센터';

class Cctv {
  final String id, name, road, source, url;
  final LatLng pos;
  final bool web; // true 면 바로 재생 주소가 없어 도시교통정보센터 영상 화면을 연다
  const Cctv(this.id, this.name, this.road, this.source, this.pos, [this.url = '', this.web = false]);
}

enum RType { jam, accident, work, closed, etc, weather }

extension RTypeX on RType {
  String get word => const ['교통', '사고', '공사', '통제', '기타', '날씨'][index];
  String get long => const ['막혀요', '사고 났어요', '공사 중', '길 막음', '기타 알림', '빗길·눈길 주의'][index];
}

// 12-09 종류별 입체 아이콘 (교통=신호등·사고=경고판·공사=고깔·통제=차단막대)
String rIcon(RType t) => const ['traffic', 't_accident', 't_work', 't_closed', 't_accident', 't_accident'][t.index];

class Report {
  final String id, text, src; // src 가 비면 이웃 제보, 아니면 기관 자료(국가교통정보센터)
  final RType type;
  final LatLng pos;
  final DateTime at;
  final String road;
  int still, cleared; // 「아직 그래요」·「풀렸어요」
  Report(this.id, this.type, this.text, this.pos, this.at, {this.still = 0, this.cleared = 0, this.src = '', this.road = ''});
  bool get official => src.isNotEmpty;
}

String agoText(DateTime t) {
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return '방금';
  if (m < 60) return '$m분 전';
  if (m < 60 * 24) return '${m ~/ 60}시간 전';
  return '${m ~/ (60 * 24)}일 전';
}

// ---- CCTV (단지 둘레 12km) ----
final cctvs = ValueNotifier<List<Cctv>>([]);
final cctvLoading = ValueNotifier<bool>(false);
LatLng? _cctvAt;
DateTime? _cctvTime;

Future<List<Cctv>> loadCctv(LatLng c, {bool fresh = false}) async {
  final same = _cctvAt != null && meters(_cctvAt!, c) < 300;
  if (!fresh && same && _cctvTime != null && DateTime.now().difference(_cctvTime!).inMinutes < 10) return cctvs.value;
  cctvLoading.value = true;
  final q = 'lat=${c.latitude}&lng=${c.longitude}&r=12000';
  final got = await Future.wait([
    getJson('${kTrafficRelay}cctv?$q${fresh ? '&fresh=1' : ''}'),
    getJson('${kUticRelay}cctv?$q'),
  ]);
  cctvLoading.value = false;
  final j = got[0], u = got[1];
  if ((j is! Map || j['list'] is! List) && (u is! Map || u['list'] is! List)) return cctvs.value;
  final out = <Cctv>[];
  for (final x in (j is Map && j['list'] is List) ? j['list'] as List : const []) {
    if (x is! Map) continue;
    final name = '${x['n'] ?? ''}';
    final lat = (x['y'] as num?)?.toDouble(), lng = (x['x'] as num?)?.toDouble();
    if (lat == null || lng == null || '${x['u'] ?? ''}'.isEmpty) continue;
    out.add(Cctv('c${out.length}_${name.hashCode}', _camName(name), _camRoad(name, '${x['r'] ?? ''}'), kTrafficSrc, LatLng(lat, lng), '${x['u']}'));
  }
  // 도시교통정보센터 (시내 도로) — 같은 자리(40m 안) 카메라는 하나만
  for (final x in (u is Map && u['list'] is List) ? u['list'] as List : const []) {
    if (x is! Map) continue;
    final lat = (x['y'] as num?)?.toDouble(), lng = (x['x'] as num?)?.toDouble();
    final url = '${x['u'] ?? ''}';
    if (lat == null || lng == null || url.isEmpty) continue;
    final p = LatLng(lat, lng);
    if (out.any((o) => meters(o.pos, p) < 40)) continue;
    final name = '${x['n'] ?? ''}'.trim();
    final center = '${x['c'] ?? ''}'.trim();
    out.add(Cctv('u${out.length}_${name.hashCode}', _camName(name.isEmpty ? '시내 도로' : name), center.isEmpty ? '시내 도로' : center, kUticSrc, p, url, '${x['t'] ?? ''}' == 'w'));
  }
  _cctvAt = c;
  _cctvTime = DateTime.now();
  cctvs.value = out;
  return out;
}

// 「[인천대교고속도로] 송도IC」 → 이름 「송도IC」, 길 「인천대교고속도로」
String _camName(String n) {
  final m = RegExp(r'^\[(.+?)\]\s*(.*)$').firstMatch(n);
  final s = (m != null && m.group(2)!.isNotEmpty) ? m.group(2)! : n;
  return s.replaceAll(RegExp(r';+$'), '').trim();
}

String _camRoad(String n, String kind) {
  final m = RegExp(r'^\[(.+?)\]').firstMatch(n);
  final road = m?.group(1)?.trim() ?? '';
  if (road.isEmpty) return kind.isEmpty ? '도로' : kind;
  return road;
}

// ---- 사고·공사·날씨 (국가교통정보센터 돌발정보, 단지 둘레 15km) + 이웃 제보 ----
final reports = ValueNotifier<List<Report>>([]);
final _mine = <Report>[];
LatLng? _evAt;
DateTime? _evTime;

Future<void> loadEvents(LatLng c) async {
  final same = _evAt != null && meters(_evAt!, c) < 300;
  if (same && _evTime != null && DateTime.now().difference(_evTime!).inMinutes < 10) return;
  final q = 'lat=${c.latitude}&lng=${c.longitude}&r=15000';
  final got = await Future.wait([getJson('${kTrafficRelay}event?$q'), getJson('${kUticRelay}event?$q')]);
  final j = got[0], u = got[1];
  if ((j is! Map || j['list'] is! List) && (u is! Map || u['list'] is! List)) return;
  final out = <Report>[];
  for (final (src, list) in [
    (kTrafficSrc, (j is Map && j['list'] is List) ? j['list'] as List : const []),
    (kUticSrc, (u is Map && u['list'] is List) ? u['list'] as List : const []),
  ]) {
  for (final x in list) {
    if (x is! Map) continue;
    final lat = (x['y'] as num?)?.toDouble(), lng = (x['x'] as num?)?.toDouble();
    if (lat == null || lng == null) continue;
    final t = '${x['t'] ?? ''}', d = '${x['d'] ?? ''}';
    final msg = '${x['msg'] ?? ''}'.replaceAll('"', '').trim();
    final road = '${x['road'] ?? ''}'.trim();
    final text = msg.isNotEmpty ? msg : (d.isNotEmpty ? d : t);
    final p = LatLng(lat, lng), ty = _evType(t, '$d $msg');
    if (src == kUticSrc && out.any((o) => o.type == ty && meters(o.pos, p) < 150)) continue; // 두 곳에 같은 사고
    out.add(Report('e${out.length}', ty, text, p, _ymd('${x['s'] ?? ''}'), src: src, road: road));
  }
  }
  // 날씨(빗길 등)는 뒤로, 사고·통제·공사를 앞으로
  int rank(Report r) => const {RType.accident: 0, RType.closed: 1, RType.work: 2, RType.jam: 3, RType.etc: 4, RType.weather: 5}[r.type]!;
  out.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : meters(c, a.pos).compareTo(meters(c, b.pos)));
  _evAt = c;
  _evTime = DateTime.now();
  reports.value = [..._mine, ...out];
}

RType _evType(String t, String d) {
  final s = '$t $d';
  if (s.contains('사고')) return RType.accident;
  if (s.contains('통제') || s.contains('행사') || s.contains('집회')) return RType.closed;
  if (s.contains('공사') || s.contains('작업')) return RType.work;
  if (s.contains('기상') || s.contains('재난') || s.contains('강우') || s.contains('강설') || s.contains('노면') || s.contains('안개')) return RType.weather;
  if (s.contains('정체') || s.contains('지체')) return RType.jam;
  return RType.etc;
}

DateTime _ymd(String s) {
  if (s.length < 12) return DateTime.now();
  return DateTime.tryParse('${s.substring(0, 8)}T${s.substring(8, 12)}') ?? DateTime.now();
}

void addReport(RType t, String text, LatLng at) {
  final r = Report('m${DateTime.now().millisecondsSinceEpoch}', t, text, at, DateTime.now());
  _mine.insert(0, r);
  reports.value = [r, ...reports.value];
}
