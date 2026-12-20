// 12-20 대표님: 밤 홈 「문 연 약국」이 거리만 보고 2.9km 떨어진 마감 6분 전 약국을 1번으로 띄움
//  → 이동 예상(1km당 3분) + 여유 15분 이상 남은 곳 중 가까운 곳, 그런 곳이 없을 때만 곧 마감
import 'package:dongne/features/pharmacy/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Place _p(String id, double y, double x, String h) => Place(id: id, kind: 'p', name: id, addr: '', tel: '', pos: LatLng(y, x), hours: List.filled(8, h));

void main() {
  const c = LatLng(37.41, 126.63);
  final soon = _p('곧닫는약국', 37.436, 126.63, '0900-2306'); // 약 2.9km · 밤 11시 6분 마감
  final late = _p('늦게까지약국', 37.4415, 126.63, '0900-0100'); // 약 3.5km · 새벽 1시까지
  final night = DateTime(2026, 12, 17, 23, 0); // 목요일 밤 11시

  test('마감 6분 전 가까운 곳보다 넉넉한 곳이 1번', () {
    final (l, _) = openWithin([soon, late], c, night);
    expect(l.first.id, '늦게까지약국');
    expect(l.map((p) => p.id), contains('곧닫는약국')); // 빼지는 않음
  });

  test('넉넉한 곳이 하나도 없으면 곧 마감이라도 띄움', () {
    final (l, _) = openWithin([soon], c, night);
    expect(l.first.id, '곧닫는약국');
    expect(closingBeforeArrive(soon.stateAt(night)), isTrue);
  });

  test('넉넉함 계산: 2.9km 면 9분 + 여유 15분 = 24분 필요', () {
    expect(enoughTime(soon, c, DateTime(2026, 12, 17, 22, 40)), isTrue); // 26분 남음
    expect(enoughTime(soon, c, DateTime(2026, 12, 17, 22, 45)), isFalse); // 21분 남음
  });
}
