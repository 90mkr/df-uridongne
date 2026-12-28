// 12-28 전국 점검: 카카오 행정구역 찾기가 막힌 날 부산 동래구·대전·대구 등 93곳이 「근처 충전소 0곳」
//  → 카카오 없이 시군구 범위표(charger/sgg/_index.json)로 이 자리의 시군구를 고른다
import 'dart:convert';
import 'dart:io';

import 'package:dongne/features/charger/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = jsonDecode(File('web/data/charger/sgg/_index.json').readAsStringSync()) as Map;
  final index = {for (final e in raw.entries) '${e.key}': [for (final v in e.value as List) (v as num).toDouble()]};

  test('범위표가 비어 있지 않음', () => expect(index.length, greaterThan(150)));

  test('부산 동래구 가운데 → 동래구(26260)를 고름', () {
    expect(pickSgg(index, 35.205, 129.083), contains('26260'));
  });

  test('대전 동구 가운데 → 대전 동구(30110)를 고름', () {
    expect(pickSgg(index, 36.312, 127.455), contains('30110'));
  });

  test('바다 한가운데는 아무 데도 안 고름', () {
    expect(pickSgg(index, 33.0, 131.5), isEmpty);
  });
}
