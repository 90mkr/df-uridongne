// 막차 역산 (대표님 12-11 「와 좋네」 기능 1순위)
// 경로(출발 → 갈아타기 → 도착)를 거꾸로 따라가며 「늦어도 출발역에서 몇 시 열차를 타야 도착역까지 가는지」를 셈.
// - 각 구간: 그 역 하루 시간표에서 「도착(또는 갈아탈) 역을 지나가는 열차」만 고름 (중간 종착 열차는 뺌)
// - 갈아타는 곳은 다음 구간 막차보다 (타는 시간 + 갈아타기 5분) 먼저 닿아야 함
// - 타는 시간은 경로 어림값(거리 기준)이라 「어림」으로 안내
import 'data.dart' show Station, dayTimetable;
import 'lines_page.dart' show SubLine;
import 'route.dart';

const _xferMin = 5; // 갈아타기(걷기+기다리기) — route.dart 와 같은 값

class LastLeg {
  final SubLine line;
  final String from, to, end; // 타는 역 · 내리는 역 · 그 열차 종착
  final int dep, arr; // 운행일 기준 분 (새벽 0~3시는 24시 넘김으로 셈)
  const LastLeg(this.line, this.from, this.to, this.end, this.dep, this.arr);
}

class LastTrain {
  final List<LastLeg> legs;
  const LastTrain(this.legs);
  int get dep => legs.first.dep;
  int get arr => legs.last.arr;
  LastLeg get first => legs.first;
}

/// 「23:41」 — 24시 넘긴 값은 다시 0시대로
String hm(int m) {
  final h = (m ~/ 60) % 24, mi = m % 60;
  return '${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}';
}

/// 지금을 운행일 분으로 (새벽 4시 전은 전날 밤 연장)
int serviceNow(DateTime now) => now.hour < 4 ? (now.hour + 24) * 60 + now.minute : now.hour * 60 + now.minute;

int? _min(String t) {
  if (t.length < 4) return null;
  final h = int.tryParse(t.substring(0, 2)), m = int.tryParse(t.substring(2, 4));
  if (h == null || m == null) return null;
  return (h < 4 ? h + 24 : h) * 60 + m;
}

String _clean(String s) => s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(RegExp(r'역$'), '').replaceAll(' ', '').trim();

/// 노선 안 역 이름 중 시간표 종착 이름과 같은 것
String? _matchName(SubLine l, String end) {
  final e = _clean(end);
  if (e.isEmpty) return null;
  String? part;
  for (final n in lineStationNames(l)) {
    final c = _clean(n);
    if (c == e) return n;
    if (part == null && (c.startsWith(e) || e.startsWith(c))) part = n;
  }
  return part;
}

/// 한 구간에서 탈 수 있는 열차들 [(출발 분, 종착)] — 내릴 역을 지나가는 것만
Future<List<(int, String)>> _boardable(RouteLeg leg, String code) async {
  final a = leg.from, b = leg.to;
  final pos = leg.stops.first.$2;
  var tt = await dayTimetable(pos, a, leg.line.name);
  // 노선 자료는 「서울역」, 시간표 목록은 「서울」처럼 이름이 다를 때가 있음
  if (tt.isEmpty && a.endsWith('역') && a.length > 2) tt = await dayTimetable(pos, a.substring(0, a.length - 1), leg.line.name);
  if (tt.isEmpty) return const [];
  final ab = lineDist(leg.line, a, b);
  if (ab == null) return const [];
  final out = <(int, String)>[];
  for (final ud in ['U', 'D']) {
    final list = tt['$code$ud'] ?? (code == '02' ? tt['03$ud'] : null) ?? tt['01$ud'] ?? const <(String, String)>[];
    if (list.isEmpty) continue;
    // 이 방향 열차가 b 를 지나가나: 종착 T 에 대해 거리(a,T) == 거리(a,b) + 거리(b,T)
    var known = 0, pass = 0;
    final keep = <(int, String)>[];
    final unknown = <(int, String)>[];
    for (final (t, end) in list) {
      final m = _min(t);
      if (m == null) continue;
      final tn = _matchName(leg.line, end);
      final at = tn == null ? null : lineDist(leg.line, a, tn);
      final bt = tn == null ? null : lineDist(leg.line, b, tn);
      if (at == null || bt == null) {
        unknown.add((m, end));
        continue;
      }
      known++;
      if (at == ab + bt && at > 0) {
        pass++;
        keep.add((m, end));
      }
    }
    // 종착 이름을 못 맞춘 열차: 같은 방향 열차 대부분이 b 를 지나가면 같이 넣음
    if (known > 0 && pass * 2 > known) keep.addAll(unknown);
    out.addAll(keep);
  }
  out.sort((x, y) => x.$1.compareTo(y.$1));
  return out;
}

// 구간별 탈 수 있는 열차 — 같은 경로·같은 요일이면 한 번만 셈 (막차·지금 나가면 둘 다 씀)
final _trainCache = <String, List<List<(int, String)>>>{};

Future<List<List<(int, String)>>?> _routeTrains(SubRoute r, DateTime now) async {
  // 새벽 0~3시는 전날 시간표의 연장
  final base = now.hour < 4 ? now.subtract(const Duration(hours: 4)) : now;
  final code = Station.dayCode(base);
  final ck = '$code|${routeKey(r)}';
  final have = _trainCache[ck];
  if (have != null) return have;
  final trains = await Future.wait([for (final l in r.legs) _boardable(l, code)]);
  if (trains.any((t) => t.isEmpty)) return null;
  return _trainCache[ck] = trains;
}

/// 지금(+역까지 걷는 시간) 나가면 탈 수 있는 열차 이어 타기. 오늘 열차가 끝났으면 null
Future<LastTrain?> nextTripFor(SubRoute r, DateTime now, int walkMin) async {
  final trains = await _routeTrains(r, now);
  if (trains == null) return null;
  var t = serviceNow(now) + walkMin;
  final out = <LastLeg>[];
  for (var i = 0; i < r.legs.length; i++) {
    final leg = r.legs[i];
    (int, String)? pick;
    for (final x in trains[i]) {
      if (x.$1 >= t) {
        pick = x;
        break;
      }
    }
    if (pick == null) return null;
    final ride = leg.minutes.round();
    out.add(LastLeg(leg.line, leg.from, leg.to, pick.$2, pick.$1, pick.$1 + ride));
    t = pick.$1 + ride + _xferMin;
  }
  return LastTrain(out);
}

/// 오늘 이 경로의 막차. 시간표가 없는 구간이 있으면 null
Future<LastTrain?> lastTrainFor(SubRoute r, DateTime now) async {
  final trains = await _routeTrains(r, now);
  if (trains == null) return null;
  final out = List<LastLeg?>.filled(r.legs.length, null);
  var deadline = 1 << 30; // 다음 구간 출발 시각까지 닿아야 하는 마감
  for (var i = r.legs.length - 1; i >= 0; i--) {
    final leg = r.legs[i];
    final ride = leg.minutes.round();
    final gap = i == r.legs.length - 1 ? 0 : _xferMin;
    (int, String)? pick;
    for (final t in trains[i]) {
      if (t.$1 + ride + gap <= deadline) pick = t; // 시간 순이라 마지막에 남는 것이 가장 늦은 열차
    }
    if (pick == null) return null;
    out[i] = LastLeg(leg.line, leg.from, leg.to, pick.$2, pick.$1, pick.$1 + ride);
    deadline = pick.$1;
  }
  return LastTrain([for (final l in out) l!]);
}

/// 경로를 표시용 키로 (같은 경로면 다시 셈하지 않게)
String routeKey(SubRoute r) => [for (final l in r.legs) '${l.line.name}:${l.from}>${l.to}'].join('|');
