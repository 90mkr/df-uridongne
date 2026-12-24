// 12-24 대표님 제보 「인천 남동구 구월동 201-119 인데 왜 자꾸 간석으로 잡혀」「너무 아파트 위주」
import 'dart:convert';
import 'dart:io';

import 'package:dongne/core/data.dart';
import 'package:dongne/core/kk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('나눈 큰 구: 구월동 집은 구월, 간석동 쪽은 간석', () {
    areaSplit = jsonDecode(File('web/data/area_split.json').readAsStringSync()) as Map;
    expect(areaSplit.length, greaterThanOrEqualTo(18));
    expect(splitAreaId('28200', const LatLng(37.4484, 126.7050)), 'k28200_1'); // 인주대로618번길
    expect(splitAreaId('28200', const LatLng(37.4649, 126.6940)), 'k28200_2'); // 간석역 둘레
    expect(splitAreaId('28200', const LatLng(35.1, 129.0)), isNull);
    expect(splitAreaId('28237', const LatLng(37.49, 126.72)), isNull); // 안 나눈 구
  });

  test('주택·나눈 구는 동 이름으로 보임', () {
    areas = [Area('k28200_1', '남동구 구월', '인천', '남동구', 37.45, 126.72, [126.6796, 37.3835, 126.7739, 37.4639], true)];
    const home = Complex(id: 'home_1', name: '부원A주택', addr: '', areaId: 'k28200_1', lat: 37.4484, lng: 126.705, dong: '구월동');
    expect(home.town, '남동구 구월동');
    expect(home.mine, '우리 집');
    expect(home.front, '집 앞');
    expect(Complex.fromJson(home.toJson())!.dong, '구월동');
    const apt = Complex(id: '9', name: '만수주공', addr: '', areaId: 'k28200_1', lat: 37.45, lng: 126.73, dong: '만수동');
    expect(apt.town, '남동구 만수동');
    expect(apt.mine, '우리 단지');
  });

  test('같은 집은 한 줄 — 이름·도로명·지번이 함께', () {
    final l = mergeHouses([
      {'address_type': 'REGION_ADDR', 'address_name': '인천 남동구 구월동 201-119', 'y': '37.448', 'x': '126.705', 'address': {'address_name': '인천 남동구 구월동 201-119'}, 'road_address': {'address_name': '인천 남동구 인주대로618번길 15', 'building_name': ''}},
      {'address_type': 'REGION', 'address_name': '인천 남동구 구월동', 'y': '37.45', 'x': '126.71', 'address': {'address_name': '인천 남동구 구월동'}},
    ], [
      {'place_name': '아래층 분식', 'category_name': '음식점 > 분식', 'road_address_name': '인천 남동구 인주대로618번길 15', 'address_name': '인천 남동구 구월동 201-119', 'y': '37.448', 'x': '126.705'},
      {'place_name': '부원A주택', 'category_name': '부동산 > 주거시설 > 빌라,연립주택', 'road_address_name': '인천 남동구 인주대로618번길 15', 'address_name': '인천 남동구 구월동 201-119', 'y': '37.448', 'x': '126.705'},
    ]);
    expect(l.length, 1);
    expect(l.single.title, '부원A주택');
    expect(l.single.sub, '인천 남동구 인주대로618번길 15 · 구월동 201-119');
  });
}
