// 지하철 「가는 중」 안내 (대표님 12-24) — 역마다 몇 시에 닿는지, 한 정거장 전 알림이 맞게 울리는지
//  ① 규칙: 기다림 → 가는 중 → 갈아타기 → 도착, 「탔어요」·「지금 이 역」·「놓쳤어요」 (tool/ride/RideCoreTest.kt 와 같은 상황·같은 값)
//  ② 저장소의 실제 시간표로 여러 노선·시각: 열차가 있고, 역 순서대로 시각이 늘고, 한 정거장이 말이 안 되게 길지 않음
import 'dart:convert';
import 'dart:io';

import 'package:dongne/features/subway/ride.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

RideTrain _tr(String e, int t0, List<int> d) {
  final t = [t0];
  for (final x in d) {
    t.add(t.last + x * 60);
  }
  return RideTrain(e, t);
}

Ride _sample() => Ride(to: '송내', legs: [
      RideLeg(line: '인천1호선', ud: 'U', rt: '', color: 0xFF7CA8D5, gap: 0, stops: const ['센트럴파크', '인천대입구', '동막', '부평'], trains: [_tr('박촌', 1000, [2, 3, 4]), _tr('검단', 1600, [2, 3, 4]), _tr('검단', 2200, [2, 3, 4])]),
      RideLeg(line: '1호선', ud: 'U', rt: '1호선', color: 0xFF0052A4, gap: 240, stops: const ['부평', '부개', '송내'], trains: [_tr('의정부', 1700, [3, 2]), _tr('양주', 1900, [3, 2]), _tr('소요산', 2600, [3, 2]), _tr('양주', 3200, [3, 2])]),
    ]);

const _dir = 'web/data/subway';
final _idx = <String, Map>{};

Future<DayTT> _load(LatLng p, String name, String line) async {
  final k = line.replaceAll(RegExp(r'\s|선$|철도|호'), '');
  final idx = _idx['sw'] ??= jsonDecode(File('$_dir/sw/idx.json').readAsStringSync()) as Map;
  final code = idx['${name.replaceAll(RegExp(r'\(.*?\)'), '').trim()}|$k'];
  if (code == null) return const {};
  final tt = (jsonDecode(File('$_dir/sw/$code.json').readAsStringSync()) as Map)['tt'] as Map;
  return {
    for (final e in tt.entries)
      '${e.key}': [for (final r in e.value as List) ('${r[0]}', '${r[1]}')],
  };
}

void main() {
  test('① 기다림 · 가는 중 · 갈아타기 · 도착', () {
    final r = _sample();
    var s = r.resolve(940);
    expect([s.phase, s.leg, s.secs], [RidePhase.wait, 0, 60]);
    expect(r.picks(), [0, 1]);
    s = r.resolve(1130);
    expect([s.phase, s.idx, s.left, s.secs, s.arrive], [RidePhase.ride, 1, 2, 410, 2200]);
    s = r.resolve(1560);
    expect([s.phase, s.leg, s.secs], [RidePhase.wait, 1, 340]);
    expect(r.resolve(2200).phase, RidePhase.done);
  });

  test('① 탔어요 · 지금 이 역 · 놓쳤어요 · 이어 탈 열차 없음', () {
    var r = _sample()..at(0, 0, 1120);
    expect(r.shift[0], 120);
    expect(r.resolve(1130).idx, 0);
    expect(r.picks(), [0, 1]);
    r.at(0, 2, 1500);
    expect(r.resolve(1501).idx, 2);
    expect(r.picks(), [0, 2], reason: '늦어지면 갈아탈 열차도 다음 것으로');
    r = _sample();
    expect(r.miss(0, 1010), true);
    expect(r.pin[0], 1);
    expect(r.resolve(1010).phase, RidePhase.wait);
    r = _sample()..at(1, 1, 1500);
    final s = r.resolve(1500);
    expect([s.phase, s.leg, s.idx], [RidePhase.ride, 1, 1]);
    r = _sample()..at(0, 0, 2920);
    expect(r.resolve(3500).secs, -1);
  });

  test('① 저장했다 읽어도 같음 (앱을 껐다 켰을 때)', () {
    final r = _sample()..at(0, 1, 1200);
    final b = Ride.parse(r.toJsonText())!;
    expect(b.toJsonText(), r.toJsonText());
    expect(b.resolve(1300).secs, r.resolve(1300).secs);
  });

  test('실시간 노선 이름 — 인천·부산 1호선이 서울 1호선으로 붙지 않음', () {
    const seoul = LatLng(37.49, 126.72), busan = LatLng(35.16, 129.06);
    expect(rideRt('인천1호선', seoul), '');
    expect(rideRt('인천 1호선', seoul), '');
    expect(rideRt('수도권 1호선', seoul), '1호선');
    expect(rideRt('1호선', seoul), '1호선');
    expect(rideRt('1호선', busan), '');
    expect(rideRt('수인분당선', seoul), '수인분당선');
  });

  // 노선 · 지나는 역 · (한 정거장 어림 분) · 전체가 이 범위 안(분)이어야 함
  const cases = <(String, List<String>, int, int)>[
    ('인천1호선', ['센트럴파크', '인천대입구', '지식정보단지', '테크노파크', '캠퍼스타운', '동막', '동춘', '원인재', '신연수', '선학', '문학경기장', '인천터미널', '예술회관'], 21, 30),
    ('인천1호선', ['예술회관', '인천터미널', '문학경기장', '선학', '신연수', '원인재', '동춘', '동막', '캠퍼스타운', '테크노파크', '지식정보단지', '인천대입구', '센트럴파크'], 21, 30),
    ('1호선', ['부평', '부개', '송내', '중동', '부천', '소사', '역곡', '온수', '오류동', '개봉', '구일', '구로', '신도림'], 19, 34) /* 급행(용산행)은 21분 */,
    ('1호선', ['신도림', '구로', '구일', '개봉', '오류동', '온수', '역곡', '소사', '부천', '중동', '송내', '부개', '부평'], 19, 34) /* 급행(동인천행)은 22분 */,
    ('2호선', ['강남', '역삼', '선릉', '삼성', '종합운동장', '잠실새내', '잠실'], 9, 16),
    ('2호선', ['잠실', '잠실새내', '종합운동장', '삼성', '선릉', '역삼', '강남'], 9, 16),
    ('2호선', ['신도림', '문래', '영등포구청', '당산', '합정', '홍대입구'], 8, 15),
    ('5호선', ['강동', '둔촌동', '올림픽공원', '방이', '오금', '개롱', '거여', '마천'], 11, 20),
    ('5호선', ['올림픽공원', '둔촌동', '강동', '천호', '광나루'], 6, 14),
    ('9호선', ['김포공항', '공항시장', '신방화', '마곡나루', '양천향교', '가양', '증미', '등촌', '염창', '신목동', '선유도', '당산'], 12, 36),
    ('신분당선', ['강남', '양재', '양재시민의숲', '청계산입구', '판교'], 8, 20),
    ('인천1호선', ['계양', '아라'], 1, 7),
    ('인천1호선', ['국제업무지구', '송도달빛축제공원'], 1, 5),
  ];
  test('② 실제 시간표로 여러 노선·시각', () async {
    if (!File('$_dir/sw/idx.json').existsSync()) return;
    const p = LatLng(37.49, 126.72);
    final bad = <String>[];
    for (final (line, stops, lo, hi) in cases) {
      for (final now in [DateTime(2026, 12, 14, 6, 30), DateTime(2026, 12, 14, 8, 10), DateTime(2026, 12, 14, 14, 0), DateTime(2026, 12, 14, 18, 40), DateTime(2026, 12, 13, 15, 0), DateTime(2026, 12, 12, 21, 0)]) {
        final tag = '$line ${stops.first}→${stops.last} ${now.month}/${now.day} ${now.hour}:${now.minute}';
        final r = await buildRide([RideSpec(line: line, color: 0, pos: p, stops: stops, est: List.filled(stops.length - 1, stops.contains('아라') ? 4 : 2.2))], now, load: _load);
        if (r == null) {
          bad.add('$tag 열차 없음');
          continue;
        }
        final n = r.resolve(now.millisecondsSinceEpoch ~/ 1000);
        // 신분당선은 받아 둔 시간표에 빠진 열차가 많아 기다리는 시간은 보지 않음
        if (line != '신분당선' && n.phase == RidePhase.wait && (n.secs < 0 || n.secs > 25 * 60)) bad.add('$tag 첫 열차까지 ${n.secs}초');
        for (final t in r.legs.first.trains) {
          final m = (t.t.last - t.t.first) / 60;
          if (m < lo || m > hi) bad.add('$tag ${clockOf(t.t.first)} ${t.end}행 $m분');
          for (var k = 1; k < t.t.length; k++) {
            if (t.t[k] < t.t[k - 1]) bad.add('$tag 거꾸로');
          }
        }
        if (now.hour == 8) {
          final t = r.legs.first.trains[r.pin[0]!];
          // ignore: avoid_print
          print('$tag ${r.legs.first.ud} ${t.end}행 ${t.t.map(clockOf).join(' ')}');
        }
      }
    }
    // ignore: avoid_print
    print('틀림 ${bad.length}\n${bad.take(40).join('\n')}');
    expect(bad, isEmpty);
  });

  test('③ 급행은 지나치는 역에서 완행 시각을 집지 않는다 (12-29 — 9호선 김포공항 7:15 급행은 당산 7:27)', () async {
    const stops = ['김포공항', '공항시장', '신방화', '마곡나루', '양천향교', '가양', '증미', '등촌', '염창', '신목동', '선유도', '당산'];
    final tts = [for (final s in stops) await _load(const LatLng(37.55, 126.8), s, '9호선')];
    final got = chainTrains(tts, stops, List.filled(stops.length - 1, 2.0), '01')!;
    final bad = [for (final (e, t) in got.$2) if (t.last - t.first < 9 || t.last - t.first > 36) '${t.first ~/ 60}:${t.first % 60} $e ${t.last - t.first}분'];
    // ignore: avoid_print
    print('9호선 ${got.$2.length}대 · 어긋남 ${bad.length} ${bad.take(8).join(' / ')}');
    expect(bad.length, lessThan(got.$2.length ~/ 20));
  });
}
