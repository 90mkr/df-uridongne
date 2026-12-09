// 실시간 교통 자료 (이 폴더는 실시간 교통 방만 고침)
// 12-09 대표님: 연결(공공데이터)은 나중에, 화면 틀 먼저 — 지금은 단지 둘레에 예시 자료를 만들어 보여 준다.
//  · 색 도로: 네이버 지도 교통 정보 층 (DnMap traffic: true) — 따로 받을 자료 없음
//  · CCTV: 나중에 국가교통정보센터(고속도로·국도) + 경찰청 도시교통정보센터(도심) 영상 주소
//  · 이웃 제보: 나중에 파이어베이스 dn_traffic_reports (로그인한 사람만 올림, 2시간 뒤 사라짐)
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

const kTrafficSample = true; // 연결 전 예시 자료 — 연결하면 false

class Cctv {
  final String id, name, road, source;
  final LatLng pos;
  const Cctv(this.id, this.name, this.road, this.source, this.pos);
}

enum RType { jam, accident, work, closed, etc }

extension RTypeX on RType {
  String get word => const ['교통', '사고', '공사', '통제', '기타'][index];
  String get long => const ['막혀요', '사고 났어요', '공사 중', '길 막음', '기타 알림'][index];
}

// 12-09 제보 종류별 입체 아이콘 (교통=신호등·사고=경고판·공사=고깔·통제=차단막대)
String rIcon(RType t) => const ['traffic', 't_accident', 't_work', 't_closed', 't_accident'][t.index];

class Report {
  final String id, text;
  final RType type;
  final LatLng pos;
  final DateTime at;
  int still, cleared; // 「아직 그래요」·「풀렸어요」
  Report(this.id, this.type, this.text, this.pos, this.at, {this.still = 0, this.cleared = 0});
}

String agoText(DateTime t) {
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return '방금';
  if (m < 60) return '$m분 전';
  return '${m ~/ 60}시간 전';
}

LatLng _off(LatLng c, double dx, double dy) =>
    LatLng(c.latitude + dy / 111000, c.longitude + dx / (111000 * math.cos(c.latitude * math.pi / 180)));

// ---- 예시 자료 (단지 둘레) ----
List<Cctv> sampleCctv(LatLng c) => [
      Cctv('s1', '단지 앞 사거리', '시내 도로', '경찰청 도시교통정보센터', _off(c, 420, 260)),
      Cctv('s2', '역 앞 교차로', '시내 도로', '경찰청 도시교통정보센터', _off(c, -650, 380)),
      Cctv('s3', '대교 진입로', '국도', '국가교통정보센터', _off(c, 980, -420)),
      Cctv('s4', '나들목 합류부', '고속도로', '국가교통정보센터', _off(c, -1200, -700)),
      Cctv('s5', '시청 앞', '시내 도로', '경찰청 도시교통정보센터', _off(c, 300, -900)),
      Cctv('s6', '터널 입구', '국도', '국가교통정보센터', _off(c, -300, 1150)),
    ];

final reports = ValueNotifier<List<Report>>([]);

void loadSampleReports(LatLng c) {
  if (reports.value.isNotEmpty) return;
  final now = DateTime.now();
  reports.value = [
    Report('r1', RType.jam, '터미널 앞 막혀요', _off(c, 520, 120), now.subtract(const Duration(minutes: 2)), still: 4),
    Report('r2', RType.accident, '1차로 막혔어요', _off(c, -480, -300), now.subtract(const Duration(minutes: 5)), still: 2),
    Report('r3', RType.work, '한 차로만 열림', _off(c, 150, 700), now.subtract(const Duration(minutes: 9)), still: 1),
    Report('r4', RType.closed, '행사로 도로 통제', _off(c, -900, 500), now.subtract(const Duration(minutes: 34)), cleared: 1),
  ];
}

void addReport(RType t, String text, LatLng at) {
  reports.value = [Report('m${DateTime.now().millisecondsSinceEpoch}', t, text, at, DateTime.now()), ...reports.value];
}
