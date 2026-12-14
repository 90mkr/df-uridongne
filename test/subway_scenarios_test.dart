// 올리기 전 자동 시험 — 지하철 (대표님 12-14 「미리 확인할 방법은 없니, 항상 일 터지고 보완」)
// 깃허브가 올릴 때마다 이 시험을 돌리고, 하나라도 틀리면 needzkok.com 에 올라가지 않는다 (build.yml 「올리기 전 시험」).
//
// 시나리오
//  1. 12-14 저녁 7시 압구정·한남: 실시간 열차가 지나간 뒤 「오늘 열차 끝 · 막차 18:57」로 나온 일 → 하루 시간표가 있으면 다음 열차가 나와야 함
//  2. 저장소에 있는 실제 시간표(수도권·송도 등)로 여러 시각(새벽 5:30·출근 8시·저녁 7시·밤 10시)에 다음 열차를 셈
//     → 그 시각 뒤에 시간표상 열차가 있는데 앱이 「없음」을 내면 실패
//  3. 막차는 실시간 마지막 열차가 아니라 하루 시간표 막차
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
}
