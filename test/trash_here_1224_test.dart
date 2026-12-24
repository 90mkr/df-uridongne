// 12-24 대표님 제보 「현위치로 보면 현위치 배출표를 보여줘야지 왜 기존 위치 배출표로 보여주냐」
import 'dart:convert';
import 'dart:io';

import 'package:dongne/core/data.dart';
import 'package:dongne/core/here.dart';
import 'package:dongne/features/trash/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  final idx = jsonDecode(File('web/data/trash/index.json').readAsStringSync())['gu'] as List;
  Gov gov(String code) => Gov.fromJson(jsonDecode(File('web/data/trash/g_$code.json').readAsStringSync()));
  // 자리 이름 → 고른 지자체·구역
  (Gov, List<Zone>) find(Region r) {
    final gs = [for (final c in govCodes(idx, r.sido, r.gu)) gov(c)];
    for (final g in gs) {
      final z = zonesFor(g, r);
      if (z.isNotEmpty) return (g, z);
    }
    return (gs.first, const []);
  }

  test('현위치로 두면 쓰레기도 지금 자리 기준, 집으로 두면 집 기준', () {
    final home = Complex(id: 'h', name: '송도 집', addr: '인천 연수구', areaId: 'songdo', lat: 37.39, lng: 126.64);
    myPos.value = const LatLng(35.163, 129.164); // 해운대
    hereChoice.value = true;
    expect(baseFor(home, 'trash').isHere, true);
    expect(baseFor(home, 'trash').lat, 35.163);
    hereChoice.value = false;
    expect(baseFor(home, 'trash').id, 'h');
    hereChoice.value = null;
    myPos.value = null;
  });

  test('동 이름으로 지자체·구역을 바로 찾음', () {
    final (a, az) = find(const Region('부산광역시', '해운대구', h: '우1동', b: '우동'));
    expect(a.gu, '해운대구');
    expect(soleZone(az.isEmpty ? a.zones : az), isNotNull);
    final (b, bz) = find(const Region('인천광역시', '연수구', h: '송도2동', b: '송도동'));
    expect(b.gu, '연수구');
    expect(soleZone(bz)!.dongs, contains('송도2동'));
    final (c, cz) = find(const Region('인천광역시', '서구', h: '아라2동', b: '불로동')); // 옛 구 이름
    expect(c.gu, '검단구');
    expect(soleZone(cz)!.dongs, contains('아라2동'));
    final (d, dz) = find(const Region('세종특별자치시', '', h: '한솔동', b: '한솔동'));
    expect(d.sido, '세종특별자치시');
    expect(soleZone(dz)!.target, contains('동지역'));
    final (e, ez) = find(const Region('경상북도', '포항시 남구', h: '대이동', b: '대잠동'));
    expect(e.gu, '포항시');
    expect(soleZone(ez)!.name, '포항시남구');
  });

  test('시도 이름이 바뀌거나 비슷해도 헷갈리지 않음', () {
    expect(gov(govCodes(idx, '광주광역시', '북구').single).sido, '전남광주통합특별시');
    expect(gov(govCodes(idx, '전라남도', '여수시').single).gu, '여수시');
    expect(gov(govCodes(idx, '경기도', '남양주시').single).gu, '남양주');
    expect(gov(govCodes(idx, '경기도', '수원시 장안구').single).gu, '수원시');
    expect(gov(govCodes(idx, '경기도', '광주시').single).sido, '경기도');
    expect(gov(govCodes(idx, '경남', '고성군').single).sido, '경상남도');
  });
}
