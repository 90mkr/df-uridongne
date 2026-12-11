// 실시간 교통 (이 폴더는 실시간 교통 방만 고침)
// 12-09 대표님: 막히는 길(원활·서행·정체 색 도로) + 교통 CCTV + 이웃 제보를 지도 하나에.
// 12-10: CCTV·사고·공사는 국가교통정보센터 진짜 자료 (디자인필 서버 「DF 교통 중계」 경유). 이웃 제보 저장은 다음 단계.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/theme.dart';
import 'data.dart';
import 'page.dart';

class TrafficFeature extends Feature {
  @override
  String get id => 'traffic';
  @override
  String get name => '실시간 교통';
  @override
  String get icon => 'traffic';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 12;
  @override
  String get version => '0.3.2';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftYellow;

  @override
  Widget page(BuildContext context, Complex c) => TrafficPage(complex: c);

  @override
  Future<List<MapPoint>> mapPoints(Complex c) async {
    await Future.wait([loadCctv(c.pos), loadEvents(c.pos)]);
    return [
      for (final k in cctvs.value)
        MapPoint(id: 'cctv_${k.id}', name: k.name, sub: '교통 CCTV · ${k.road}', pos: k.pos, icon: 'cctv', onTap: (ctx) => showCctv(ctx, k, c)),
      for (final r in reports.value)
        MapPoint(id: 'rep_${r.id}', name: '${r.type.word} · ${r.text}', sub: '${r.official ? r.src : '이웃 제보'} · ${agoText(r.at)}', pos: r.pos, icon: rIcon(r.type), onTap: (ctx) => showReport(ctx, r, c)),
    ];
  }
}
