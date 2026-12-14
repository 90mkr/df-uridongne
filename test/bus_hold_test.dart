// 12-15 대표님: 버스 도착을 새로 받다 한 번 늦어도 「불러오고 있어요」로 튀지 않게 — 직전 것을 지난 시간만큼 빼서 이어 보여 줌
import 'package:dongne/features/bus/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = Arrival(routeId: 'r1', routeNo: '6', type: '간선', secs: 300, left: 4, vehicle: '');
  const b = Arrival(routeId: 'r2', routeNo: '9', type: '간선', secs: 40, left: 1, vehicle: '');
  final t0 = DateTime(2026, 12, 15, 0, 0, 0);

  test('직전 성공 뒤 1분: 시간을 빼서 이어 보여 줌, 지나간 버스는 뺌', () {
    debugHoldArrivals('s1', [a, b], t0);
    final l = heldArrivals('s1', now: t0.add(const Duration(seconds: 90)))!;
    expect(l.length, 1); // 40초 남았던 9번은 이미 지나감
    expect(l.first.routeNo, '6');
    expect(l.first.secs, 210);
    expect(l.first.left, 3);
  });

  test('3분 넘게 계속 못 받으면 null (그때 안내 문구)', () {
    debugHoldArrivals('s2', [a], t0);
    expect(heldArrivals('s2', now: t0.add(const Duration(minutes: 2))), isNotNull);
    expect(heldArrivals('s2', now: t0.add(const Duration(minutes: 4))), isNull);
  });

  test('받은 적 없으면 null', () {
    expect(heldArrivals('none', now: t0), isNull);
  });
}
