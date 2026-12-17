// 12-17 대표님 제보 「동래구인데 연제구·해운대구로 나와」: 시군구 네모 범위가 옆 구와 겹쳐 가운데 가까운 구가 뽑혔음
// → 카카오 행정구역으로 알아 둔 정확한 구가 있으면 그걸 먼저 써야 한다
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:dongne/core/data.dart';

void main() {
  test('네모가 겹쳐도 알아 둔 정확한 구가 먼저', () {
    areas = [
      Area('k26260', '동래구', '부산', '동래구', 35.20293, 129.0816, [129.0529, 35.1875, 129.1166, 35.2271], true),
      Area('k26470', '연제구', '부산', '연제구', 35.18595, 129.08294, [129.058, 35.1678, 129.116, 35.2009], true),
      Area('k26350', '해운대구', '부산', '해운대구', 35.17144, 129.15654, [129.1124, 35.151, 129.209, 35.2365], true),
    ];
    // 동래구 남쪽 끝(연제구 네모와 겹치는 곳) — 어림으로는 연제구가 뽑힘
    const p = LatLng(35.192, 129.086);
    expect(areaAt(p)?.id, 'k26470');
    rememberArea(p, 'k26260');
    expect(areaAt(p)?.id, 'k26260');
    expect(knownAreaId(const LatLng(35.1921, 129.0861)), 'k26260'); // 100m 안은 같은 칸
  });
}
