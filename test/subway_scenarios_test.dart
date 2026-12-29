// 올리기 전 자동 시험 — 지하철 (대표님 12-14 「미리 확인할 방법은 없니, 항상 일 터지고 보완」)
// 깃허브가 올릴 때마다 이 시험을 돌리고, 하나라도 틀리면 needzkok.com 에 올라가지 않는다 (build.yml 「올리기 전 시험」).
//
// 시나리오
//  1. 12-14 저녁 7시 압구정·한남: 실시간 열차가 지나간 뒤 「오늘 열차 끝 · 막차 18:57」로 나온 일 → 하루 시간표가 있으면 다음 열차가 나와야 함
//  2. 저장소에 있는 실제 시간표(수도권·송도 등)로 여러 시각(새벽 5:30·출근 8시·저녁 7시·밤 10시)에 다음 열차를 셈
//     → 그 시각 뒤에 시간표상 열차가 있는데 앱이 「없음」을 내면 실패
//  3. 막차는 실시간 마지막 열차가 아니라 하루 시간표 막차
//  5. 12-16 대표님 밤 12시 3분 예술회관: 홈 카드에 아침 열차만 나옴 (시간표의 「2401」 자정 넘은 열차를 못 봄)
//  6. 12-16 막차 무렵 종착역이 다른 열차 (계양행 등)는 줄마다 그 열차의 종착역
import 'dart:convert';
import 'dart:io';

import 'package:dongne/features/subway/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Map<String, List<(String, String)>> _tt(Map raw) => {
      for (final e in raw.entries)
        if (e.value is List)
          '${e.key}': [
            for (final r in e.value as List)
              if (r is List && r.isNotEmpty && '${r[0]}'.length >= 4) ('${r[0]}', r.length > 1 ? '${r[1]}' : ''),
          ],
    };

// 2026-12-14 은 월요일(평일) · 12-12 토 · 12-13 일
DateTime _at(int h, int m, {int day = 14}) => DateTime(2026, 12, day, h, m);

int _hm(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(2, 4));

void main() {
  const p = LatLng(37.527, 127.028);

  test('① 실시간 열차가 지나가도 하루 시간표가 있으면 다음 열차가 나온다 (12-14 압구정)', () {
    final now = _at(19, 2);
    final full = {
      '01U': [for (var h = 5; h < 24; h++) for (final m in ['05', '25', '45']) ('${h.toString().padLeft(2, '0')}$m', '대화')],
      '01D': [for (var h = 5; h < 24; h++) for (final m in ['10', '30', '50']) ('${h.toString().padLeft(2, '0')}$m', '오금')],
    };
    // 실시간 묶음: 18:57·18:58 에 받은 열차 (이미 지나감)
    final s = Station(name: '압구정', line: '3호선', id: 'sw', pos: p, tt: {
      '01U': [('185700', '대화')],
      '01D': [('185800', '오금')],
    }, full: full);
    for (final ud in ['U', 'D']) {
      expect(s.next(ud, now), isNotEmpty, reason: '$ud 방향: 저녁 7시에 「오늘 열차 끝」이 나오면 안 됨');
      expect(s.last(ud, now), '23:${ud == 'U' ? '45' : '50'}', reason: '막차는 하루 시간표 막차');
    }
  });

  test('② 실시간 열차 뒤를 하루 시간표로 채워 3대를 보여 준다', () {
    final now = _at(19, 2);
    final s = Station(name: '한남', line: '경의중앙선', id: 'sw', pos: p, tt: {
      '01U': [('190500', '문산')],
    }, full: {
      '01U': [('1905', '문산'), ('1919', '문산'), ('1933', '문산'), ('1945', '문산')],
    });
    final n = s.next('U', now);
    expect(n.length, 3);
    expect(n.map((d) => d.hhmm).toList(), ['1905', '1919', '1933'], reason: '실시간 19:05 와 시간표 19:05 가 겹쳐 두 번 나오면 안 됨');
  });

  test('③ 저장소의 실제 시간표로 여러 시각 — 시간표에 열차가 남았는데 「없음」이면 실패', () {
    final dir = Directory('web/data/subway');
    if (!dir.existsSync()) return;
    final files = [
      ...dir.listSync(recursive: true).whereType<File>().where((f) => RegExp(r'/(sw|bs|dg|dj|gj)/[^/]+\.json$').hasMatch(f.path) && !f.path.endsWith('idx.json')),
    ];
    final bad = <String>[];
    var checked = 0;
    void check(String label, Map<String, List<(String, String)>> tt) {
      if (tt.isEmpty) return;
      final s = Station(name: label, line: '', id: 'swt', pos: p, tt: tt);
      for (final now in [_at(5, 30), _at(8, 0), _at(19, 0), _at(22, 0), _at(19, 0, day: 12), _at(19, 0, day: 13)]) {
        final code = Station.dayCode(now);
        for (final ud in s.dirs) {
          final list = tt['$code$ud'] ?? (code == '02' ? tt['03$ud'] : null) ?? tt['01$ud'] ?? const [];
          final cur = now.hour * 60 + now.minute;
          final remain = list.any((t) => _hm(t.$1) > cur + 1);
          checked++;
          if (remain && s.next(ud, now).isEmpty) bad.add('$label $code$ud ${now.hour}:${now.minute.toString().padLeft(2, '0')}');
        }
      }
    }

    for (final f in files) {
      try {
        final j = jsonDecode(f.readAsStringSync());
        if (j is Map && j['tt'] is Map) check('${j['n'] ?? f.path}', _tt(j['tt'] as Map));
      } catch (_) {}
    }
    for (final f in dir.listSync().whereType<File>().where((f) => RegExp(r'/st_[^/]+\.json$').hasMatch(f.path))) {
      final j = jsonDecode(f.readAsStringSync());
      for (final x in (j is Map ? (j['st'] as List? ?? const []) : const [])) {
        if (x is Map && x['tt'] is Map) check('${x['n']}', _tt(x['tt'] as Map));
      }
    }
    // ignore: avoid_print
    print('지하철 시각 시험: $checked 건 · 틀림 ${bad.length}');
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });

  test('④ 부산 동해선·김해경전철·대구 대경선 — 광역 시간표(sw)에 받아 두었으면 평일 낮 열차가 있다 (12-15 전국 점검 일광·박물관)', () {
    final f = File('web/data/subway/sw/idx.json');
    if (!f.existsSync()) return;
    final idx = jsonDecode(f.readAsStringSync()) as Map;
    for (final key in ['일광|동해', '박물관|부산김해경전철']) {
      final code = idx[key];
      if (code == null) continue; // 아직 안 받은 판 — 받은 뒤부터 시험
      final j = jsonDecode(File('web/data/subway/sw/$code.json').readAsStringSync()) as Map;
      final tt = _tt(j['tt'] as Map);
      final day = [...?tt['01U'], ...?tt['01D']].where((t) => _hm(t.$1) >= 11 * 60 && _hm(t.$1) <= 14 * 60);
      expect(day, isNotEmpty, reason: '$key 평일 낮 열차 없음');
    }
  });
  test('⑤ 밤 12시 3분 — 전날 시간표의 자정 넘은 열차(2401)가 먼저, 아침 열차가 아님 (12-16 예술회관)', () {
    final s = Station(name: '예술회관', line: '인천1호선', id: 'swt', pos: p, tt: {
      '01U': [('0530', '검단호수공원'), ('0542', '검단호수공원'), ('2350', '검단호수공원'), ('2411', '검단호수공원'), ('2421', '계양')],
    });
    final now = DateTime(2026, 12, 15, 0, 3); // 화요일 0:03 → 월요일 시간표의 연장
    final n = s.next('U', now);
    expect(n.map((d) => d.hhmm).toList(), ['2411', '2421'], reason: '0:03 에는 0:11·0:21 열차가 남아 있음');
    expect(n.first.clock, '00:11');
    expect(n.first.mins, 8);
    expect(s.last('U', now), '00:21');
    // 전날 열차가 다 끝난 새벽 1시엔 오늘 첫차
    expect(s.next('U', DateTime(2026, 12, 15, 1, 0)).first.hhmm, '0530');
    // 저녁 11시 55분에도 자정 넘은 열차가 이어서 나옴
    expect(s.next('U', DateTime(2026, 12, 14, 23, 55)).first.clock, '00:11');
  });

  test('⑥ 막차 무렵 중간 종착 열차는 그 열차의 종착역으로 (12-16)', () {
    final s = Station(name: '예술회관', line: '인천1호선', id: 'swt', pos: p, tt: {
      '01U': [('2300', '검단호수공원'), ('2310', '검단호수공원'), ('2320', '검단호수공원'), ('2421', '계양')],
    });
    final now = DateTime(2026, 12, 15, 0, 3);
    final d = s.next('U', now).first;
    expect(s.destOf(d, 'U', now), '계양행');
    expect(s.shortEnd(d, 'U', now), '계양행');
    expect(s.lastDest('U', now), '계양행');
    final e = s.next('U', DateTime(2026, 12, 14, 22, 0)).first;
    expect(s.shortEnd(e, 'U', DateTime(2026, 12, 14, 22, 0)), '');
  });

  test('⑦ 저장소 실제 시간표 — 밤 12시 5분에 전날 자정 넘은 열차가 남았으면 그 열차가 먼저 나온다', () {
    final dir = Directory('web/data/subway/sw');
    if (!dir.existsSync()) return;
    final now = DateTime(2026, 12, 15, 0, 5);
    final bad = <String>[];
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json') && !f.path.endsWith('idx.json'))) {
      final j = jsonDecode(f.readAsStringSync());
      if (j is! Map || j['tt'] is! Map) continue;
      final tt = _tt(j['tt'] as Map);
      final s = Station(name: '${j['n']}', line: '', id: 'swt', pos: p, tt: tt);
      for (final ud in s.dirs) {
        final late = (tt['01$ud'] ?? const []).where((t) => _hm(t.$1) >= 24 * 60 + 5).toList();
        if (late.isEmpty) continue;
        final n = s.next(ud, now);
        if (n.isEmpty || n.first.hhmm != late.first.$1) bad.add('${j['n']} $ud ${n.isEmpty ? '없음' : n.first.hhmm} ≠ ${late.first.$1}');
      }
    }
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });

  // 12-29 대표님 「왜 계양행으로 뜨냐, 검단호수공원역으로 떠야지」 — 회사가 바뀌는 역을 종점으로 적던 것
  Map<String, dynamic> sw(String key) {
    final idx = jsonDecode(File('web/data/subway/sw/idx.json').readAsStringSync()) as Map;
    return jsonDecode(File('web/data/subway/sw/${idx[key]}.json').readAsStringSync()) as Map<String, dynamic>;
  }

  Map<String, int> ends(Map tt, String k) {
    final m = <String, int>{};
    for (final r in (tt[k] as List? ?? const [])) {
      m['${r[1]}'] = (m['${r[1]}'] ?? 0) + 1;
    }
    return m;
  }

  test('⑧ 노선 끝까지 이은 행선지 — 회사가 바뀌는 역에서 끊기지 않는다', () {
    const want = {
      '송도달빛축제공원|인천1': {'U': '검단호수공원'},
      '구파발|3': {'U': '대화', 'D': '오금'},
      '삼송|3': {'U': '대화', 'D': '오금'},
      '사당|4': {'U': '불암산', 'D': '오이도'},
      '남태령|4': {'U': '불암산', 'D': '오이도'},
      '불암산|4': {'U': '진접'},
      '온수|7': {'U': '도봉산', 'D': '석남'},
      '부평구청|7': {'D': '석남'},
      '천호|8': {'U': '별내', 'D': '모란'},
      '구리|8': {'U': '별내', 'D': '모란'},
      '소사|서해': {'U': '대곡', 'D': '원시'},
      '종로3가|1': {'D': '인천'},
      '강남|2': {'U': '성수', 'D': '성수'},
      '강남|신분당': {'U': '신사', 'D': '광교'},
      '송도|수인분당': {'U': '왕십리', 'D': '인천'},
    };
    final bad = <String>[];
    want.forEach((key, dirs) {
      final tt = sw(key)['tt'] as Map;
      dirs.forEach((ud, end) {
        final m = ends(tt, '01$ud').entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        if (m.isEmpty || m.first.key != end) bad.add('$key $ud: ${m.isEmpty ? '열차 없음' : m.first.key} ≠ $end');
      });
    });
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('⑨ 어느 역에서도 이 역에서 끝나는 열차·행선지 빈칸이 없고, 회사 경계 역이 행선지로 쏟아지지 않는다', () {
    const edge = {'지축', '삼송', '남태령', '선바위', '별내별가람', '까치울', '다산', '동구릉', '장자호수공원', '암사역사공원', '소사', '부천종합운동장', '남영', '회기'};
    final bad = <String>[];
    for (final c in ['sw', 'bs', 'dg', 'dj', 'gj']) {
      for (final f in Directory('web/data/subway/$c').listSync().whereType<File>().where((f) => f.path.endsWith('.json') && !f.path.endsWith('idx.json'))) {
        final j = jsonDecode(f.readAsStringSync()) as Map;
        (j['tt'] as Map).forEach((k, v) {
          final m = ends(j['tt'] as Map, '$k');
          if (m.containsKey('') || (m.containsKey('${j['n']}') && !('${j['n']}' == '성수' && '${j['l']}' == '2호선'))) // 2호선은 성수에서 떠나 한 바퀴 돌아 성수로
            bad.add('$c ${j['n']} $k: 빈칸·자기 역 행선지');
          if (c == 'sw') {
            final n = m.entries.where((e) => edge.contains(e.key)).fold<int>(0, (a, e) => a + e.value);
            if (n > (v as List).length * 0.1) bad.add('${j['l']} ${j['n']} $k: 경계 역 행선지 $n/${v.length}');
          }
        });
      }
    }
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });

  test('⑩ 송도 동네 파일의 시간표가 전국 시간표와 같다 (한 역이 두 곳에서 다르게 나가지 않게)', () {
    final j = jsonDecode(File('web/data/subway/st_songdo.json').readAsStringSync()) as Map;
    for (final x in (j['st'] as List).whereType<Map>().where((x) => '${x['l']}' == '인천1호선')) {
      expect(jsonEncode(x['tt']), jsonEncode(sw('${x['n']}|인천1')['tt']), reason: '${x['n']}');
    }
  });

  test('⑪ 2호선은 두 방향 다 성수행 — 방면 이름에 내선·외선이 붙고, 줄의 행선지는 그대로', () {
    final s = Station(name: '강남', line: '2호선', id: 'swt', pos: p, tt: _tt(sw('강남|2')['tt'] as Map));
    final now = DateTime(2026, 12, 14, 12, 0);
    expect(s.towards('U', now), '성수 방면 (내선)');
    expect(s.towards('D', now), '성수 방면 (외선)');
    expect(s.dest('U', now), '성수행');
    expect(s.shortEnd(s.next('U', now).first, 'U', now), '');
  });
}
