// 전국 자동 점검 (본부 방만 고침) — 대표님 12-03: 「기능이 많은데 동네마다 일일이 눌러 봐야 하나?」
// 주소에 ?probe=1 을 붙여 열면, 저장된 동네(단지)로 모든 기능의 자료를 한 번씩 불러
// 콘솔에 「PROBE:{…}」 한 줄로 남긴다. .github/probe/run.py 가 동네 20곳을 돌며 이 줄을 모아 점검표를 만든다.
// 화면은 그대로 뜨므로 사진도 같이 찍는다. 이용자에게는 아무 영향 없음(주소에 probe 가 있을 때만).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../features/bus/data.dart' as bus;
import '../features/registry.dart';
import '../features/subway/data.dart' as subway;
import '../features/trash/data.dart' as trash;
import '../features/weather/api.dart' as weather;
import 'data.dart';

bool get probeMode => kIsWeb && Uri.base.queryParameters['probe'] == '1';

// 12-12 대표님: 시간 초과 한 번으로 빨강을 찍으면 가짜 빨강이 많다 (계양구 버스 — 앱 사진엔 정상).
// 40초 기다리고, 넘으면 한 번 더 묻는다. 두 번째에 나오면 'retry' 표시(점검표에서 노랑 「느림」),
// 두 번 다 안 나올 때만 오류(빨강).
// 한 번에 묻는 기능 수를 6개로 묶는다 — 33개를 한꺼번에 물으면 16대 × 33 이 몰려 「요청이 너무 많다」(429)로
// 빈 결과(0곳)가 나왔다 (12-12 재점검: 249곳 중 203곳). 비어 온 것도 3초 뒤 한 번 더 묻는다.
int _busy = 0;
final _waiters = <Completer<void>>[];
Future<T> _slot<T>(Future<T> Function() job) async {
  while (_busy >= 6) {
    final c = Completer<void>();
    _waiters.add(c);
    await c.future;
  }
  _busy++;
  try {
    return await job();
  } finally {
    _busy--;
    if (_waiters.isNotEmpty) _waiters.removeAt(0).complete();
  }
}

bool _empty(Map<String, dynamic> r) =>
    (r['pts'] == 0 && r['brief'] == null) || r['stops'] == 0 || r['stations'] == 0 || r['ok'] == false;

Future<Map<String, dynamic>> _one(String name, Future<Map<String, dynamic>> Function() job, {int secs = 40}) async {
  // ms 는 차례 기다린 시간 빼고 실제로 물은 시간만 (12-12 — 줄 선 시간까지 「느림」으로 찍혔다)
  var ms = 0;
  var slow = false; // 첫 번째가 시간 초과 → 두 번째에 나오면 노랑 「느림」
  Map<String, dynamic>? last;
  for (var k = 0; k < 2; k++) {
    final sw = Stopwatch();
    try {
      final r = await _slot(() {
        sw.start();
        return job().timeout(Duration(seconds: secs));
      });
      ms += sw.elapsedMilliseconds;
      last = {...r, 'ms': ms, if (slow) 'retry': true};
      if (k == 0 && _empty(r)) {
        // 비어 왔으면 3초 뒤 한 번 더 (몰려서 빈 답을 받은 것일 수 있음) — 다시 나와도 표시 없이 초록
        await Future<void>.delayed(const Duration(seconds: 3));
        continue;
      }
      return last;
    } on TimeoutException {
      ms += sw.elapsedMilliseconds;
      slow = true;
      if (k == 1) return last ?? {'err': '시간 초과 (${secs}초씩 두 번)', 'ms': ms};
    } catch (e) {
      ms += sw.elapsedMilliseconds;
      if (k == 1) return last ?? {'err': '$e'.split('\n').first, 'ms': ms};
    }
  }
  return last ?? {'err': '알 수 없음', 'ms': ms};
}

Future<void> runProbe() async {
  await Future<void>.delayed(const Duration(seconds: 4));
  await loadSavedComplex();
  final c = complex.value;
  if (c == null) {
    debugPrint('PROBE:${jsonEncode({'err': '동네가 정해지지 않음'})}');
    return;
  }
  final now = DateTime.now();
  final out = <String, dynamic>{
    'at': now.toIso8601String(),
    'place': c.name,
    'area': c.areaId,
    'gu': c.area?.gu ?? '',
    'home': c.isHome,
  };
  final feats = <String, dynamic>{};
  // 기능마다: 홈 한마디(brief) · 지도 점 수
  await Future.wait([
    for (final f in features)
      () async {
        feats[f.id] = await _one(f.id, () async {
          final b = await f.brief(c, now);
          final pts = await f.mapPoints(c);
          return {
            'name': f.name,
            'pts': pts.length,
            if (b != null) 'brief': [b.kicker, '${b.bold}${b.hot}${b.rest}', b.sub].where((s) => s.trim().isNotEmpty).join(' / '),
          };
        });
      }(),
  ]);
  out['f'] = feats;
  // 자세히 볼 것들
  final x = <String, dynamic>{};
  final xs = await Future.wait([
    _one('bus', () async {
    final l = await bus.stopsNear(c);
    return {'stops': l.length, if (l.isNotEmpty) 'first': l.first.name, if (l.isEmpty && bus.lastErr != bus.BusErr.none) 'srv': bus.lastErr.name};
  }),
    _one('subway', () async {
    final l = await subway.nearStations(c);
    final s = l.isEmpty ? null : l.first;
    final dirs = s == null ? const <String>[] : s.dirs;
    final next = s == null ? 0 : dirs.fold<int>(0, (a, d) => a + s.next(d, DateTime.now(), n: 2).length);
    return {'stations': l.length, if (s != null) 'first': '${s.name} ${s.line}', 'table': s?.hasTable ?? false, 'next': next, 'live': s?.id == 'sw'};
  }),
    _one('weather', () async {
    final w = await weather.weatherFor(c, force: true);
    return {'ok': w != null && w.temp != null, 'temp': w?.temp, 'src': w?.source ?? '', 'dust': w?.dust != null};
  }),
    _one('trash', () async {
    final t = await trash.trashOf(c);
    return {'gov': t.gov != null, 'zone': t.zone != null, 'zones': t.gov?.zones.length ?? 0, 'apt': t.apt != null};
  }),
  ]);
  x['bus'] = xs[0];
  x['subway'] = xs[1];
  x['weather'] = xs[2];
  x['trash'] = xs[3];
  out['x'] = x;
  debugPrint('PROBE:${jsonEncode(out)}');
}
