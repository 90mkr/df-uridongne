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
Future<Map<String, dynamic>> _one(String name, Future<Map<String, dynamic>> Function() job, {int secs = 40}) async {
  final sw = Stopwatch()..start();
  for (var k = 0; k < 2; k++) {
    try {
      final r = await job().timeout(Duration(seconds: secs));
      return {...r, 'ms': sw.elapsedMilliseconds, if (k > 0) 'retry': true};
    } on TimeoutException {
      if (k == 1) return {'err': '시간 초과 (${secs}초씩 두 번)', 'ms': sw.elapsedMilliseconds};
    } catch (e) {
      return {'err': '$e'.split('\n').first, 'ms': sw.elapsedMilliseconds};
    }
  }
  return {'err': '알 수 없음', 'ms': sw.elapsedMilliseconds};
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
