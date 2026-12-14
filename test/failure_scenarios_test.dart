// 올리기 전 자동 시험 — 서버가 실패할 때·서울 단지 (대표님 12-14 「갈수록 문제」)
// 인터넷 대신 가짜 서버를 끼워(http.runWithClient) 「실패한 다음에도 다시 살아나는지」「서울인데 강 건너 정류장이 잡히는지」를 본다.
// 하나라도 틀리면 needzkok.com·설치 파일에 올라가지 않는다.
import 'dart:convert';

import 'package:dongne/core/data.dart';
import 'package:dongne/features/bus/data.dart';
import 'package:dongne/features/subway/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

http.Response _json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200, headers: {'content-type': 'application/json; charset=utf-8'});
final _404 = http.Response('', 404);
final _500 = http.Response('', 500);

/// 가짜 서버: 경로에 맞는 답을 주고, down 이면 모두 실패
class _Fake {
  bool down = false;
  final Map<String, Object> routes; // 주소에 들어 있는 글자 → 답
  _Fake(this.routes);
  MockClient get client => MockClient((req) async {
        if (down) return _500;
        final u = req.url.toString();
        for (final e in routes.entries) {
          if (u.contains(e.key)) return _json(e.value);
        }
        return _404;
      });
}

// 압구정 미성2차 둘레 (12-14 대표님 화면)
const _apgu = LatLng(37.5300, 127.0270);
Complex _cx(String id) => Complex(id: id, name: '시험 단지 $id', addr: '서울 강남구', areaId: '', lat: _apgu.latitude, lng: _apgu.longitude);

void main() {
  test('버스 ① 서울 단지는 강 건너 먼 정류장(전국 자료의 반포역 1.8km)이 아니라 가까운 서울 정류장', () async {
    final f = _Fake({
      // 전국 정류장 한 벌(TAGO) — 서울은 경기 광역버스 정류장 몇 곳만: 반포역(약 1.8km)
      'bus/grid/': {
        'stops': [
          {'i': 'GGB1', 'n': '반포역', 'no': '22001', 'c': 31010, 'y': 37.5145, 'x': 127.0220},
        ],
      },
      // 서울시 정류장 (다리 /sb/)
      'stationinfo/getStationByPos': {
        'msgHeader': {'headerCd': '0'},
        'msgBody': {
          'itemList': [
            {'arsId': '22111', 'stationNm': '압구정역', 'gpsX': '127.0283', 'gpsY': '37.5269'},
            {'arsId': '22112', 'stationNm': '현대아파트', 'gpsX': '127.0262', 'gpsY': '37.5306'},
          ],
        },
      },
    });
    final l = await http.runWithClient(() => stopsNear(_cx('t-bus-1')), () => f.client);
    expect(l, isNotEmpty);
    final m = meters(_apgu, l.first.pos);
    expect(l.first.name, isNot('반포역'));
    expect(m, lessThan(700), reason: '서울 단지의 「단지 앞」 정류장이 ${m.round()}m — 강 건너가 잡힘');
  });

  test('버스 ② 정류장 찾기가 한 번 실패해도 다음에 다시 찾는다 (빈칸으로 굳지 않음)', () async {
    final f = _Fake({
      'stationinfo/getStationByPos': {
        'msgHeader': {'headerCd': '0'},
        'msgBody': {
          'itemList': [
            {'arsId': '22111', 'stationNm': '압구정역', 'gpsX': '127.0283', 'gpsY': '37.5269'},
          ],
        },
      },
    });
    final c = _cx('t-bus-2');
    f.down = true;
    final first = await http.runWithClient(() => stopsNear(c), () => f.client);
    expect(first, isEmpty);
    f.down = false;
    final again = await http.runWithClient(() => stopsNear(c), () => f.client);
    expect(again, isNotEmpty, reason: '서버가 돌아왔는데도 빈 결과를 기억해 계속 「정류장 없음」');
  });

  test('지하철 ③ 역 찾기가 한 번 실패해도 다음에 다시 찾는다 (위젯이 사라진 채 굳지 않음)', () async {
    final f = _Fake({
      'local/search/category.json': {
        'documents': [
          {'place_name': '압구정역 3호선', 'y': '37.5270', 'x': '127.0284', 'category_name': '교통,수송 > 지하철,전철 > 수도권3호선'},
        ],
        'meta': {'is_end': true},
      },
    });
    final c = _cx('t-sub-1');
    f.down = true;
    final first = await http.runWithClient(() => nearStations(c), () => f.client);
    expect(first, isEmpty);
    f.down = false;
    final again = await http.runWithClient(() => nearStations(c), () => f.client);
    expect(again.map((s) => s.name), contains('압구정'), reason: '카카오가 돌아왔는데도 역을 못 찾음');
  });

  test('지하철 ④ 홈 위젯: 역 찾기가 실패해도 마지막 역을 계속 보여 주고, 세 번 연속 비어야만 숨긴다', () {
    final k = NearKeeper();
    const key = 't-sub-2';
    final st = [Station(name: '압구정', line: '3호선', id: '', pos: _apgu, tt: const {})];
    expect(k.take(key, st), st);
    // 실패 1번 — 마지막 역 그대로, 숨기지 않고, 다시 부름
    final shown = k.take(key, const []);
    expect(shown, st, reason: '한 번 실패로 위젯 안의 역이 사라짐');
    expect(k.hide(key, shown), isFalse);
    expect(k.retry(key), isTrue);
    // 처음부터 역이 없는 곳: 세 번 비어야 숨김
    const key2 = 't-sub-3';
    expect(k.hide(key2, k.take(key2, const [])), isFalse, reason: '한 번 비었다고 위젯을 숨김 (12-14 압구정)');
    k.take(key2, const []);
    expect(k.hide(key2, k.take(key2, const [])), isTrue);
  });

  test('지하철 ⑤ 코레일 노선(경의중앙)은 실시간 남은 초가 0 — 모든 열차가 「곧 도착」으로 굳으면 안 됨 (12-14 확인판 옥수역)', () async {
    final f = _Fake({
      'local/search/category.json': {
        'documents': [
          {'place_name': '옥수역 경의중앙선', 'y': '37.5406', 'x': '127.0187', 'category_name': '교통,수송 > 지하철,전철 > 경의중앙선'},
        ],
        'meta': {'is_end': true},
      },
      '/swn': ['옥수'],
      '/sw/': {
        'realtimeArrivalList': [
          {'subwayId': '1063', 'updnLine': '상행', 'barvlDt': '0', 'arvlCd': '99', 'arvlMsg2': '[3]번째 전역 (왕십리)', 'bstatnNm': '문산행'},
          {'subwayId': '1063', 'updnLine': '상행', 'barvlDt': '0', 'arvlCd': '99', 'arvlMsg2': '[7]번째 전역 (청량리)', 'bstatnNm': '문산행'},
          {'subwayId': '1063', 'updnLine': '하행', 'barvlDt': '0', 'arvlCd': '1', 'arvlMsg2': '옥수 도착', 'bstatnNm': '지평행'},
        ],
      },
    });
    final c = Complex(id: 't-sub-okso', name: '시험 옥수', addr: '서울 성동구', areaId: '', lat: 37.5410, lng: 127.0180);
    final l = await http.runWithClient(() => nearStations(c), () => f.client);
    final s = l.firstWhere((x) => x.name == '옥수');
    final now = DateTime.now();
    final up = s.next('U', now);
    expect(up.length, greaterThanOrEqualTo(2));
    expect(up[0].secs, greaterThan(200), reason: '3번째 전역 열차가 「곧 도착」으로 나옴');
    expect(up[1].secs, greaterThan(up[0].secs), reason: '두 열차가 같은 시각 — 둘 다 「곧 도착」');
    expect(s.next('D', now).first.secs, lessThan(60), reason: '도착 중인 열차는 곧 도착이어야 함');
  });
}
