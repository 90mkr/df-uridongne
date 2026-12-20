// 12-20 전국 점검 「지속」 경남 사천시 약국 0곳 — 같은 고장이 다시 나가지 않게
//  주말에 5km 안 약국이 다 닫으면 10km·20km 까지 넓혀 가장 가까운 문 연 약국을 찾아야 함
import 'package:dongne/features/pharmacy/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Place _p(String id, double y, double x, String sat, String sun) =>
    Place(id: id, kind: 'p', name: id, addr: '', tel: '', pos: LatLng(y, x), hours: ['0900-1800', '0900-1800', '0900-1800', '0900-1800', '0900-1800', sat, sun, '']);

void main() {
  const c = LatLng(35.01024, 128.0807); // 사천시 점검 위치
  final near = _p('정인약국', 35.0533, 128.0807, '0900-1300', ''); // 약 4.8km · 토 1시 마감 · 일요일 쉼
  final far = _p('해뜨는약국', 35.0806, 128.0807, '0900-1800', '0900-1800'); // 약 7.8km · 일요일 영업
  final list = [near, far];

  test('일요일 오전: 5km 안이 다 닫으면 10km 안 문 연 곳', () {
    final (l, r) = openWithin(list, c, DateTime(2026, 12, 20, 10, 38));
    expect(l.map((p) => p.id), ['해뜨는약국']);
    expect(r, 10000);
  });

  test('토요일 오전: 5km 안에 연 곳이 있으면 5km 그대로', () {
    final (l, r) = openWithin(list, c, DateTime(2026, 12, 19, 10, 0));
    expect(l.first.id, '정인약국');
    expect(r, 5000);
  });

  test('20km 안에도 없으면 빈 목록', () {
    final (l, _) = openWithin(list, c, DateTime(2026, 12, 20, 23, 0));
    expect(l, isEmpty);
  });
}
