// 지하철 「가는 중」 안내 (대표님 12-24: 「어디를 가겠다고 찍으면 지금 어느 역이고 몇 분 남았는지 카카오처럼 알림으로」)
//
// 셈하는 방법 (위치·GPS 안 씀 — 지하에서는 안 잡힘)
//  1) 경로의 역마다 하루 시간표를 받아, 같은 열차(같은 종착)를 역에서 역으로 이어 붙여 「이 열차가 각 역에 몇 시」를 만든다.
//     → 어림값이 아니라 시간표에 적힌 역별 시각. 중간 종착 열차는 저절로 빠진다.
//  2) 「지금 탔어요」 또는 역 이름을 누르면 그 순간에 맞춰 뒤 시각을 모두 밀어 준다 (열차가 늦어도 맞음).
//  3) 서울시가 실시간 도착을 주는 노선은 탔다고 누른 뒤 그 열차를 찾아 저절로 맞춘다 (안드로이드 알림 쪽, tool/patch_ride.py).
// 안드로이드는 알림(포그라운드 서비스)이 같은 셈을 스스로 한다 — 앱을 밀어서 꺼도 계속됨.
//   ⚠ 여기 resolve/at/miss/shift 규칙을 고치면 tool/ride/RideCore.kt 도 똑같이 고칠 것 (시험: test/ride_1224_test.dart · tool/ride/RideCoreTest.kt)
import 'dart:convert';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../core/keys.dart';
import 'data.dart' show Station, dayTimetable;

typedef DayTT = Map<String, List<(String, String)>>;

/// 안내할 구간 하나 (타는 역 … 내리는 역)
class RideSpec {
  final String line;
  final int color; // 0xFFRRGGBB
  final LatLng pos; // 타는 역 자리 (어느 도시 시간표인지)
  final List<String> stops;
  final List<double> est; // 역 사이 어림 분 (시간표가 없을 때만)
  final int gap; // 앞 구간에서 내려 여기까지 오는 데 드는 초 (갈아타기 걷기)
  const RideSpec({required this.line, required this.color, required this.pos, required this.stops, required this.est, this.gap = 240});
}

class RideTrain {
  final String end; // 종착
  final List<int> t; // 역마다 시각 (에포크 초)
  const RideTrain(this.end, this.t);
}

class RideLeg {
  final String line, ud, rt; // rt: 실시간 위치를 부를 노선 이름 (없으면 '')
  final int color, gap;
  final List<String> stops;
  final List<RideTrain> trains;
  const RideLeg({required this.line, required this.ud, required this.rt, required this.color, required this.gap, required this.stops, required this.trains});
  int get last => stops.length - 1;
  bool get guess => trains.isNotEmpty && trains.first.end.isEmpty; // 시간표 없이 어림으로 (몇 시 열차라고 말하지 않음)
}

enum RidePhase { wait, ride, done }

/// 지금 상태 (화면·알림이 그대로 씀)
class RideNow {
  final RidePhase phase;
  final int leg; // 지금 구간
  final int idx; // 마지막으로 지난(도착한) 역. 기다리는 중이면 0
  final int left; // 이 구간에서 내릴 때까지 남은 정거장
  final int secs; // 기다리는 중: 열차 출발까지 · 가는 중: 이 구간에서 내릴 때까지
  final int total; // 마지막 역까지 남은 초
  final int arrive; // 마지막 역 도착 시각 (에포크 초)
  const RideNow(this.phase, this.leg, this.idx, this.left, this.secs, this.total, this.arrive);
}

class Ride {
  final String to; // 마지막 역
  final List<RideLeg> legs;
  int from; // 지금 구간 아래로는 보지 않음 (다시 맞춘 뒤 앞 구간으로 돌아가지 않게)
  final Map<int, int> pin; // 구간 → 고른 열차
  final Map<int, int> shift; // 구간 → 밀어 준 초
  int conf; // 「탔어요」·역 맞추기를 누른 때 (0 이면 아직 시간표대로)
  Ride({required this.to, required this.legs, this.from = 0, Map<int, int>? pin, Map<int, int>? shift, this.conf = 0})
      : pin = pin ?? {},
        shift = shift ?? {};

  /// 구간 i 의 역별 시각 (고른 열차 + 밀어 준 초)
  int time(int i, int k, int j) => legs[i].trains[k].t[j] + (shift[i] ?? 0);

  /// 구간마다 타는 열차 번호. 이어 탈 열차가 없으면 거기서 끊김
  List<int> picks() {
    final out = <int>[];
    var ready = 0;
    for (var i = 0; i < legs.length; i++) {
      final tr = legs[i].trains;
      if (tr.isEmpty) return out;
      int? k = pin[i];
      if (k == null) {
        if (i <= from) {
          k = 0;
        } else {
          for (var x = 0; x < tr.length; x++) {
            if (tr[x].t.first >= ready) {
              k = x;
              break;
            }
          }
        }
      }
      if (k == null) return out;
      k = k.clamp(0, tr.length - 1);
      out.add(k);
      ready = time(i, k, legs[i].last) + (i + 1 < legs.length ? legs[i + 1].gap : 0);
    }
    return out;
  }

  RideNow resolve(int now) {
    final p = picks();
    final end = p.isEmpty ? now : time(p.length - 1, p.last, legs[p.length - 1].last);
    for (var i = from; i < p.length; i++) {
      final n = legs[i].last;
      final dep = time(i, p[i], 0);
      if (now < dep) return RideNow(RidePhase.wait, i, 0, n, dep - now, math.max(0, end - now), end);
      final arr = time(i, p[i], n);
      if (now < arr) {
        var j = 0;
        while (j + 1 < n && time(i, p[i], j + 1) <= now) {
          j++;
        }
        return RideNow(RidePhase.ride, i, j, n - j, arr - now, math.max(0, end - now), end);
      }
    }
    // 이어 탈 열차가 없어 끊긴 경우: 다음 구간 승강장에서 기다리는 것으로 (열차 없음)
    if (p.length < legs.length) return RideNow(RidePhase.wait, p.length, 0, legs[p.length].last, -1, -1, 0);
    return RideNow(RidePhase.done, legs.length - 1, legs.last.last, 0, 0, 0, end);
  }

  void _clearAfter(int i) {
    pin.removeWhere((k, _) => k > i);
    shift.removeWhere((k, _) => k > i);
  }

  /// 「지금 이 역이에요」 — 구간 i 의 역 j 에 지금 있다고 맞춤. j=0 이면 「지금 탔어요」
  /// 이미 이 구간을 가는 중이면 타고 있는 열차 그대로, 새로 타는 것이면 지금에 가장 가까운 열차
  void at(int i, int j, int now) {
    final tr = legs[i].trains;
    if (tr.isEmpty) return;
    final cur = resolve(now);
    final p = picks();
    int k;
    if (j > 0 && cur.phase == RidePhase.ride && cur.leg == i && i < p.length) {
      k = p[i];
    } else {
      k = 0;
      for (var x = 1; x < tr.length; x++) {
        if ((tr[x].t[j] - now).abs() < (tr[k].t[j] - now).abs()) k = x;
      }
    }
    from = i;
    pin[i] = k;
    shift[i] = now - tr[k].t[j];
    _clearAfter(i);
    conf = now;
  }

  /// 「놓쳤어요」 — 구간 i 에서 다음 열차로 (지금 이후 첫 열차, 기다리는 중이면 고른 열차 다음 것)
  bool miss(int i, int now) {
    final tr = legs[i].trains;
    final p = picks();
    final cur = i < p.length ? p[i] : -1;
    for (var x = cur + 1; x < tr.length; x++) {
      if (tr[x].t.first >= now) {
        _pick(i, x);
        return true;
      }
    }
    return false;
  }

  /// 기다리는 중 앞 열차로
  bool earlier(int i, int now) {
    final p = picks();
    if (i >= p.length || p[i] == 0) return false;
    if (legs[i].trains[p[i] - 1].t.first < now) return false;
    _pick(i, p[i] - 1);
    return true;
  }

  void _pick(int i, int k) {
    from = i;
    pin[i] = k;
    shift.remove(i);
    _clearAfter(i);
    conf = 0;
  }

  Map<String, dynamic> toJson() => {
        'to': to,
        'from': from,
        'conf': conf,
        'api': kDataProxy,
        'pin': {for (final e in pin.entries) '${e.key}': e.value},
        'shift': {for (final e in shift.entries) '${e.key}': e.value},
        'legs': [
          for (final l in legs)
            {
              'line': l.line,
              'ud': l.ud,
              'rt': l.rt,
              'color': l.color,
              'gap': l.gap,
              'stops': l.stops,
              'trains': [for (final t in l.trains) {'e': t.end, 't': t.t}],
            }
        ],
      };

  String toJsonText() => jsonEncode(toJson());

  static Ride? parse(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map;
      Map<int, int> m(dynamic x) => {for (final e in (x as Map? ?? const {}).entries) int.parse('${e.key}'): (e.value as num).toInt()};
      return Ride(
        to: '${j['to']}',
        from: (j['from'] as num?)?.toInt() ?? 0,
        conf: (j['conf'] as num?)?.toInt() ?? 0,
        pin: m(j['pin']),
        shift: m(j['shift']),
        legs: [
          for (final l in j['legs'] as List)
            RideLeg(
              line: '${l['line']}',
              ud: '${l['ud']}',
              rt: '${l['rt']}',
              color: (l['color'] as num).toInt(),
              gap: (l['gap'] as num).toInt(),
              stops: [for (final x in l['stops'] as List) '$x'],
              trains: [
                for (final t in l['trains'] as List) RideTrain('${t['e']}', [for (final x in t['t'] as List) (x as num).toInt()])
              ],
            )
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

// ---------------- 시간표에서 열차 잇기 ----------------

int? _min(String t) {
  if (t.length < 4) return null;
  final h = int.tryParse(t.substring(0, 2)), m = int.tryParse(t.substring(2, 4));
  if (h == null || m == null) return null;
  return (h < 4 ? h + 24 : h) * 60 + m;
}

String rideName(String s) {
  final n = s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(RegExp(r'[\s.·]'), '').trim();
  return n.length > 2 && n.endsWith('역') ? n.substring(0, n.length - 1) : n;
}

class _Car {
  final String end;
  final List<int> t;
  int real, want, miss = 0; // real: 마지막으로 시간표에서 확인한 시각 · miss: 그 뒤 시간표에 안 보인 역 수 (급행이 지나치는 역)
  bool ok = true;
  _Car(this.end, int t0)
      : t = [t0],
        real = t0,
        want = t0;
}

/// 역마다 하루 시간표 → 방향과 열차들 [(종착, 역별 분)]. 못 찾으면 null
/// 맞는 방향은 역 사이 걸리는 시간이 열차마다 같다(1호선 부평→부개 3분·3분·3분). 반대 방향은 제각각이라 그것으로 가린다.
(String, List<(String, List<int>)>)? chainTrains(List<DayTT> tts, List<String> stops, List<double> est, String code) {
  final n = stops.length;
  List<(int, String)> day(int j, String ud) {
    final tt = tts[j];
    List<(String, String)> of(String u) => tt['$code$u'] ?? (code == '02' ? tt['03$u'] : null) ?? tt['01$u'] ?? const [];
    var l = of(ud);
    if (l.isEmpty) l = of(ud == 'U' ? 'D' : 'U'); // 5호선 강동처럼 모든 열차가 한쪽 방향으로만 적힌 역 — 종착이 같은 열차만 이으니 안전
    return [
      for (final (t, e) in l)
        if (_min(t) != null) (_min(t)!, rideName(e))
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }

  (String, List<(String, List<int>)>)? best;
  var bestScore = 0.0;
  for (final ud in const ['U', 'D']) {
    final l = [for (var j = 0; j < n; j++) day(j, ud)];
    if (l.first.isEmpty) continue;
    // 역 사이 가장 흔한 시간 g[j] (j → j+1) + 얼마나 한결같은지
    final g = <int>[];
    var score = 0.0, seen = 0;
    for (var j = 0; j + 1 < n; j++) {
      final e = j < est.length ? est[j] : 2.0;
      final cnt = <int, int>{};
      var all = 0;
      for (final (t, end) in l[j]) {
        for (final (t2, e2) in l[j + 1]) {
          if (e2 != end || t2 <= t) continue;
          cnt[t2 - t] = (cnt[t2 - t] ?? 0) + 1;
          all++;
          break;
        }
      }
      if (all < 3) {
        g.add(math.max(1, e.round()));
        continue;
      }
      final top = (cnt.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key))).first.key;
      // 1분 차이는 같은 것으로 (시간표가 분 단위라 2분·3분이 섞임)
      final near = (cnt[top] ?? 0) + math.max(cnt[top - 1] ?? 0, cnt[top + 1] ?? 0);
      // 역 사이로는 말이 안 되게 길면 그 방향이 아님
      score += top > e * 2.5 + 3 ? 0 : near / all;
      seen++;
      g.add(top);
    }
    // 끝역으로 한 정거장만 가는 구간 등 셀 것이 없으면: 내릴 역이 종착인 열차가 있는 방향
    // 배차가 한결같은 휴일엔 반대 방향도 간격이 같게 나옴(국제업무지구→송도달빛축제공원 6분·7분) → 어림 시간과 멀수록 덜 믿음
    var sg = 0.0, se = 0.0;
    for (var j = 0; j + 1 < n; j++) {
      sg += g[j];
      se += j < est.length ? est[j] : 2.0;
    }
    final fit = 1 / (1 + math.max(0, (sg - se).abs() - 1) / math.max(1, se));
    final s = seen > 0 ? score / seen * fit : (l.first.any((x) => x.$2 == rideName(stops.last)) ? 0.7 : 0.0);
    if (s <= bestScore) continue;
    final out = <(String, List<int>)>[];
    final goal = rideName(stops.last);
    // 한 정차 시각은 한 열차의 것 — 역마다 모든 열차를 한꺼번에 맞춰 봄.
    // (12-29: 9호선 급행이 자료에 들어오자, 급행이 지나치는 역에서 완행의 시각을 집어 11분 거리가 37분으로 나오던 것)
    final cars = [for (final (t0, end) in l.first) _Car(end, t0)];
    for (var j = 1; j < n; j++) {
      final pairs = <(int, int, int)>[]; // (예상과 어긋난 분, 열차, 정차 번호)
      for (var c = 0; c < cars.length; c++) {
        final car = cars[c];
        if (!car.ok) continue;
        car.want += g[j - 1];
        final lo = math.max(car.real + (car.miss == 0 ? 0 : 1), car.want - 1 - car.miss * 2), hi = car.want + 4;
        for (var k = 0; k < l[j].length; k++) {
          final (x, e) = l[j][k];
          if (x < lo) continue;
          if (x > hi) break;
          if (e == car.end) pairs.add(((x - car.want).abs(), c, k));
        }
      }
      pairs.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : (a.$2 != b.$2 ? a.$2.compareTo(b.$2) : a.$3.compareTo(b.$3)));
      final taken = <int>{}, hit = <int, int>{};
      for (final (_, c, k) in pairs) {
        if (hit.containsKey(c) || taken.contains(k)) continue;
        hit[c] = l[j][k].$1;
        taken.add(k);
      }
      for (var c = 0; c < cars.length; c++) {
        final car = cars[c];
        if (!car.ok) continue;
        final h = hit[c];
        if (h != null) {
          // 지나친 역들의 시각은 앞뒤 선 역 사이를 고르게 나눔
          for (var m = 1; m <= car.miss; m++) {
            car.t[j - 1 - car.miss + m] = car.real + (h - car.real) * m ~/ (car.miss + 1);
          }
          car.t.add(h);
          car.want = car.real = h;
          car.miss = 0;
          continue;
        }
        final endHere = car.end == rideName(stops[j]);
        // 중간에서 끝나는 열차 · 내릴 역에 서지 않는 열차는 뺌
        if ((endHere && j < n - 1) || (j == n - 1 && !(endHere || (l[j].isEmpty && seen > 0) || (l[j].isEmpty && car.end == goal)))) {
          car.ok = false;
          continue;
        }
        car.t.add(car.want);
        if (l[j].isNotEmpty) {
          car.miss++;
        } else {
          car.real = car.want; // 시간표가 없는 역은 어림으로 지나감
        }
      }
    }
    // 시간표가 군데군데 빠진 노선은 뒤 열차 시각이 섞여 길어짐 → 늘 걸리는 시간으로
    final sum = g.fold(0, (a, b) => a + b);
    for (final car in cars) {
      if (!car.ok) continue;
      final t = car.t;
      if (t.last - t.first > sum * 1.35 + 4) {
        for (var j = 1; j < n; j++) {
          t[j] = t[j - 1] + g[j - 1];
        }
      }
      out.add((car.end, t));
    }
    if (out.isEmpty) continue;
    best = (ud, out);
    bestScore = s;
  }
  // 두 방향 다 들쭉날쭉하면 믿지 않음
  return bestScore < 0.45 ? null : best;
}

const _rtLines = ['1호선', '2호선', '3호선', '4호선', '5호선', '6호선', '7호선', '8호선', '9호선', '경의중앙선', '공항철도', '경춘선', '수인분당선', '신분당선', '우이신설선', '서해선', '경강선'];

/// 실시간 열차 위치를 주는 노선 이름 (수도권만). 인천·부산 「1호선」이 서울 1호선으로 붙지 않게
String rideRt(String line, LatLng p) {
  final l = line.replaceAll(RegExp(r'\s'), '');
  if (RegExp(r'인천|부산|대구|대전|광주').hasMatch(l)) return '';
  if (!(p.latitude > 36.7 && p.latitude < 38.2 && p.longitude > 126.3 && p.longitude < 127.9)) return '';
  final m = RegExp(r'^(?:수도권|서울)?(\d)호선').firstMatch(l);
  if (m != null) return '${m.group(1)}호선';
  for (final x in _rtLines) {
    if (l.contains(x) || x.contains(l)) return x;
  }
  return '';
}

/// 노선 표시 이름 정리 (「수도권 1호선(급행)」 → 「1호선」)
String rideLineName(String s) => s.replaceAll(RegExp(r'\(.*?\)'), '').replaceFirst(RegExp(r'^\s*수도권\s*(전철)?\s*'), '').trim();

/// 지금부터 탈 수 있는 열차로 안내를 만든다. 시간표가 없으면 null
/// walkSecs: 첫 역까지 가는 데 걸리는 초 (그 뒤 첫 열차를 고름)
Future<Ride?> buildRide(List<RideSpec> specs, DateTime now, {int walkSecs = 0, Future<DayTT> Function(LatLng, String, String)? load}) async {
  if (specs.isEmpty || specs.any((s) => s.stops.length < 2)) return null;
  final get = load ?? dayTimetable;
  final night = now.hour < 4;
  final base = night ? now.subtract(const Duration(hours: 4)) : now; // 새벽은 전날 시간표의 연장
  final code = Station.dayCode(base);
  final mid = DateTime(base.year, base.month, base.day).millisecondsSinceEpoch ~/ 1000;
  final nowS = now.millisecondsSinceEpoch ~/ 1000;
  final legs = <RideLeg>[];
  var ready = nowS + walkSecs;
  for (final (i, sp) in specs.indexed) {
    final tts = await Future.wait([
      for (final n in sp.stops)
        () async {
          var tt = await get(sp.pos, n, sp.line);
          // 「서울역」 ↔ 「서울」처럼 이름이 다를 때
          if (tt.isEmpty && n.endsWith('역') && n.length > 2) tt = await get(sp.pos, n.substring(0, n.length - 1), sp.line);
          return tt;
        }()
    ]);
    final c = chainTrains(tts, sp.stops, sp.est, code);
    if (i > 0) ready += sp.gap;
    if (c == null) {
      // 시간표가 없거나 군데군데 빠진 노선(신분당선 등): 몇 시 열차인지는 말하지 않고, 역 사이 걸리는 시간만으로 안내 (종착 '' = 어림)
      if (now.hour < 5) return null;
      final t = [0.0];
      for (var j = 0; j + 1 < sp.stops.length; j++) {
        t.add(t.last + math.max(1.0, j < sp.est.length ? sp.est[j] : 2.0));
      }
      final tr = [for (var k = 0; k < 36; k++) RideTrain('', [for (final m in t) ready + k * 300 + (m * 60).round()])];
      legs.add(RideLeg(line: rideLineName(sp.line), ud: '', rt: '', color: sp.color, gap: i == 0 ? 0 : sp.gap, stops: [for (final s in sp.stops) _show(s)], trains: tr));
      ready = tr.first.t.last;
      continue;
    }
    final all = [for (final (e, t) in c.$2) RideTrain(e, [for (final m in t) mid + m * 60])];
    // 앞 열차 몇 대(이미 탄 사람이 고를 수 있게) + 뒤 3시간
    var k = all.indexWhere((t) => t.t.first >= ready);
    if (k < 0) return null; // 오늘 열차 끝
    final a = math.max(0, k - 6);
    final trains = [for (final t in all.skip(a)) if (t.t.first <= ready + 3 * 3600) t].take(60).toList();
    if (trains.isEmpty) return null;
    legs.add(RideLeg(line: rideLineName(sp.line), ud: c.$1, rt: rideRt(sp.line, sp.pos), color: sp.color, gap: i == 0 ? 0 : sp.gap, stops: [for (final s in sp.stops) _show(s)], trains: trains));
    ready = all[k].t.last;
  }
  final r = Ride(to: legs.last.stops.last, legs: legs);
  final k0 = legs.first.guess ? 0 : legs.first.trains.indexWhere((t) => t.t.first >= nowS + walkSecs);
  r.pin[0] = math.max(0, k0);
  return r;
}

String _show(String s) => s.length > 2 && s.endsWith('역') ? s.substring(0, s.length - 1) : s;

/// 「부평역」 (「서울」 → 「서울역」)
String stn(String s) => s.endsWith('역') ? s : '$s역';

/// 남은 분 — 내림 (12-06 대표님: 2분 40초 남으면 2분)
String leftMin(int secs) => secs < 60 ? '1분 안' : (secs >= 3600 ? '${secs ~/ 3600}시간 ${secs % 3600 ~/ 60}분' : '${secs ~/ 60}분');

String clockOf(int epoch) {
  final t = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
