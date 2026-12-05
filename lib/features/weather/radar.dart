// 비구름 레이더 (api.dart 의 한 부분) — 기상청 레이더 합성영상(5분 간격)
// 영상은 기상청 람베르트 지도(126°E·38°N 기준, 1칸 ≈ 1.71km)라, 빗방울 칸만 골라 위경도로 바꿔 우리 지도 위에 다시 그린다.
// (영상 서버가 웹 미리보기에서 글자 읽기를 막아, 웹에서는 영상 자체를 잘라 보여 줌)
part of 'api.dart';

class RadarFrame {
  final DateTime t;
  final String url;
  const RadarFrame(this.t, this.url);
}

/// 빗방울 칸 모음 — 위경도·색
class RadarDots {
  final Float64List lat, lng;
  final Int32List argb;
  const RadarDots(this.lat, this.lng, this.argb);
  int get length => argb.length;
}

// ---- 기상청 람베르트 (영상 칸 ↔ 위경도) — 12-05 영상의 경위선으로 맞춤 (오차 1칸 안)
const double _rRe = 6371.00877, _rKmPx = 1.709842, _rX0 = 257.0, _rY0 = 168.8056;
const double _rOlon = 126 * math.pi / 180;
(double, double, double) _rInit() {
  const d = math.pi / 180;
  const s1 = 30 * d, s2 = 60 * d, olat = 38 * d;
  final sn = math.log(math.cos(s1) / math.cos(s2)) / math.log(math.tan(math.pi / 4 + s2 / 2) / math.tan(math.pi / 4 + s1 / 2));
  final sf = math.pow(math.tan(math.pi / 4 + s1 / 2), sn).toDouble() * math.cos(s1) / sn;
  final ro = _rRe * sf / math.pow(math.tan(math.pi / 4 + olat / 2), sn).toDouble();
  return (sn, sf, ro);
}

final _rC = _rInit();

/// 위경도 → 영상 칸 (x, y)
(double, double) radarPx(double lat, double lng) {
  final (sn, sf, ro) = _rC;
  const d = math.pi / 180;
  final ra = _rRe * sf / math.pow(math.tan(math.pi / 4 + lat * d / 2), sn).toDouble();
  final th = (lng * d - _rOlon) * sn;
  final xk = ra * math.sin(th), yk = ro - ra * math.cos(th);
  return (_rX0 + xk / _rKmPx, _rY0 - yk / _rKmPx);
}

/// 영상 칸 → 위경도
(double, double) radarLatLng(double x, double y) {
  final (sn, sf, ro) = _rC;
  final xk = (x - _rX0) * _rKmPx, yn = ro - (_rY0 - y) * _rKmPx;
  final ra = math.sqrt(xk * xk + yn * yn);
  final lat = 2 * math.atan(math.pow(_rRe * sf / ra, 1 / sn).toDouble()) - math.pi / 2;
  final lng = math.atan2(xk, yn) / sn + _rOlon;
  return (lat * 180 / math.pi, lng * 180 / math.pi);
}

/// 최근 2시간 영상 목록 (10분 간격, 오래된 것 → 최신). 같은 시각은 모두 함께 씀.
Future<List<RadarFrame>> radarFrames() async {
  final v = await _memo<List<RadarFrame>>('radar', const Duration(minutes: 4), () async {
    final now = _nowKst;
    final days = [now, if (now.hour < 3) now.subtract(const Duration(days: 1))];
    final all = <RadarFrame>[];
    for (final d in days) {
      final j = await _get('$_base/RadarImgInfoService/getCmpImg?serviceKey=$_key&pageNo=1&numOfRows=10&dataType=JSON&data=CMP_WRC&time=${_ymd(d)}');
      if (j == null) continue;
      final s = jsonEncode(_items(j));
      for (final m in RegExp(r'https?://[^"\\\], ]+?RDR_CMP_WRC_(\d{12})\.png').allMatches(s)) {
        final t = m.group(1)!;
        final at = DateTime(int.parse(t.substring(0, 4)), int.parse(t.substring(4, 6)), int.parse(t.substring(6, 8)),
            int.parse(t.substring(8, 10)), int.parse(t.substring(10, 12)));
        all.add(RadarFrame(at, m.group(0)!.replaceFirst('http://', 'https://')));
      }
    }
    if (all.isEmpty) return null;
    all.sort((a, b) => a.t.compareTo(b.t));
    final last = all.last.t;
    final pick = <RadarFrame>[];
    for (final f in all.reversed) {
      if (last.difference(f.t).inMinutes > 120) break;
      if (last.difference(f.t).inMinutes % 10 == 0) pick.add(f);
    }
    return pick.reversed.toList();
  });
  return v ?? const [];
}

// 지도 바탕색·선·글자(회색 계열)는 빼고, 색이 있는 칸만 비로 본다
bool _rainColor(int r, int g, int b) {
  if (r == g && g == b) return r == 51; // 150mm 이상만 짙은 회색
  return true;
}

final Map<String, RadarDots> _dotCache = {};

/// 영상 한 장에서 [lat],[lng] 둘레 [km] 안의 빗방울 칸만 (앱 전용)
Future<RadarDots?> radarDots(RadarFrame f, double lat, double lng, {double km = 180}) async {
  if (kIsWeb) return null;
  final key = '${f.url}|${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}|$km';
  final have = _dotCache[key];
  if (have != null) return have;
  try {
    final r = await http.get(Uri.parse(f.url)).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final codec = await ui.instantiateImageCodec(r.bodyBytes);
    final img = (await codec.getNextFrame()).image;
    final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = img.width, h = img.height;
    img.dispose();
    if (bd == null) return null;
    final px = bd.buffer.asUint8List();
    final (cx, cy) = radarPx(lat, lng);
    final rr = km / _rKmPx;
    final la = <double>[], ln = <double>[];
    final cs = <int>[];
    for (var y = math.max(22, (cy - rr).floor()); y <= math.min(h - 2, (cy + rr).ceil()); y++) {
      for (var x = math.max(1, (cx - rr).floor()); x <= math.min(math.min(w - 1, 594), (cx + rr).ceil()); x++) {
        final i = (y * w + x) * 4;
        final cr = px[i], cg = px[i + 1], cb = px[i + 2];
        if (!_rainColor(cr, cg, cb)) continue;
        final (a, o) = radarLatLng(x.toDouble(), y.toDouble());
        la.add(a);
        ln.add(o);
        cs.add(0xFF000000 | (cr << 16) | (cg << 8) | cb);
      }
    }
    final d = RadarDots(Float64List.fromList(la), Float64List.fromList(ln), Int32List.fromList(cs));
    if (_dotCache.length > 40) _dotCache.remove(_dotCache.keys.first);
    _dotCache[key] = d;
    return d;
  } catch (_) {
    return null;
  }
}
