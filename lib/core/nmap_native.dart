// 휴대폰: 네이버 지도 (flutter_naver_map). 열쇠 kNaverMapId (공개용 Client ID)
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:latlong2/latlong.dart';

import 'icons.dart';
import 'keys.dart';
import 'nmap_common.dart';
import 'pin_box.dart';
import 'theme.dart';
export 'nmap_common.dart';

bool _ok = false;
bool get naverMapOn => _ok;

Future<void> initNaverMap() async {
  if (kNaverMapId.isEmpty) return;
  try {
    await FlutterNaverMap().init(clientId: kNaverMapId, onAuthFailed: (e) => debugPrint('네이버 지도 인증 실패: $e'));
    _ok = true;
  } catch (e) {
    debugPrint('네이버 지도 준비 실패: $e');
  }
}

NLatLng _n(LatLng p) => NLatLng(p.latitude, p.longitude);
LatLng _l(NLatLng p) => LatLng(p.latitude, p.longitude);

// 네이버 지도 조종 손잡이를 DnMapCtl 에 연결
void _attach(DnMapCtl? ctl, NaverMapController c) {
  if (ctl == null) return;
  ctl.onMove = (p, zoom, animate) async {
    final u = NCameraUpdate.withParams(target: _n(p), zoom: zoom);
    if (animate) u.setAnimation(animation: NCameraAnimation.easing, duration: const Duration(milliseconds: 420));
    await c.updateCamera(u);
  };
  ctl.onFit = (pts, pad, maxZoom) async {
    if (pts.isEmpty) return;
    var s = pts.first.latitude, n = s, w = pts.first.longitude, e = w;
    for (final p in pts) {
      if (p.latitude < s) s = p.latitude;
      if (p.latitude > n) n = p.latitude;
      if (p.longitude < w) w = p.longitude;
      if (p.longitude > e) e = p.longitude;
    }
    if (n - s < 0.0005) {
      s -= 0.0005;
      n += 0.0005;
    }
    if (e - w < 0.0005) {
      w -= 0.0005;
      e += 0.0005;
    }
    final u = NCameraUpdate.fitBounds(NLatLngBounds(southWest: NLatLng(s, w), northEast: NLatLng(n, e)), padding: pad);
    u.setAnimation(animation: NCameraAnimation.easing, duration: const Duration(milliseconds: 450));
    await c.updateCamera(u);
    final cam = await c.getCameraPosition();
    if (cam.zoom > maxZoom) await c.updateCamera(NCameraUpdate.withParams(target: cam.target, zoom: maxZoom));
  };
}

Widget naverMap({Key? key, required LatLng center, double zoom = 15, List<DnPin> pins = const [], void Function(String id)? onPinTap, VoidCallback? onMapTap, DnIdle? onIdle, VoidCallback? onReady, DnMapCtl? ctl}) =>
    _NMap(key: key, center: center, zoom: zoom, pins: pins, onPinTap: onPinTap, onMapTap: onMapTap, onIdle: onIdle, onReady: onReady, ctl: ctl);

class _NMap extends StatefulWidget {
  final LatLng center;
  final double zoom;
  final List<DnPin> pins;
  final void Function(String id)? onPinTap;
  final VoidCallback? onMapTap, onReady;
  final DnIdle? onIdle;
  final DnMapCtl? ctl;
  const _NMap({super.key, required this.center, required this.zoom, required this.pins, this.onPinTap, this.onMapTap, this.onIdle, this.onReady, this.ctl});
  @override
  State<_NMap> createState() => _NMapState();
}

class _NMapState extends State<_NMap> {
  NaverMapController? c;
  bool gesture = false;
  final Map<String, NOverlayImage> _img = {}; // 아이콘 그림 (한 번 만들어 계속 씀)
  String _sig = '';

  @override
  void didUpdateWidget(covariant _NMap old) {
    super.didUpdateWidget(old);
    _sync();
  }

  // 멀리서: 작은 파랑 점
  Future<NOverlayImage> _dot() async {
    final have = _img['dot'];
    if (have != null) return have;
    final img = await NOverlayImage.fromWidget(
      widget: Container(width: 12, height: 12, decoration: BoxDecoration(color: kBlue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
      size: const Size(12, 12),
      context: context,
    );
    _img['dot'] = img;
    return img;
  }

  // 콕플식 상자: 아이콘 + 상호
  Future<NOverlayImage> _box(String icon, String name, bool sel) async {
    final k = 'x|$icon|$name|$sel';
    final have = _img[k];
    if (have != null) return have;
    if (kColorPng.contains(icon)) await precacheImage(AssetImage('assets/icons/$icon.png'), context);
    if (!mounted) return NOverlayImage.fromAssetImage('assets/icons/apt.png');
    final img = await NOverlayImage.fromWidget(widget: PinBox(icon: icon, name: name, on: sel), size: pinBoxSize(name), context: context);
    _img[k] = img;
    return img;
  }

  // 가격 말풍선 (주유소 등): 색 아이콘 + 글자 + 꼭지
  Size _badgeSize(String t) => Size(34 + t.length * 7.6, 30);
  Future<NOverlayImage> _badge(String icon, String t, bool sel) async {
    final k = 'b|$icon|$t|$sel';
    final have = _img[k];
    if (have != null) return have;
    if (kColorPng.contains(icon)) await precacheImage(AssetImage('assets/icons/$icon.png'), context);
    if (!mounted) return NOverlayImage.fromAssetImage('assets/icons/apt.png');
    final sz = _badgeSize(t);
    final w = SizedBox(
      width: sz.width,
      height: sz.height,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          height: 25,
          padding: const EdgeInsets.fromLTRB(5, 0, 8, 0),
          decoration: BoxDecoration(color: sel ? kBlue : Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: sel ? kBlue : const Color(0xFFCDD3DD))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon.isNotEmpty && !sel) ...[LineIcon(icon, size: 15), const SizedBox(width: 3)],
            Text(t, maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.1, color: sel ? Colors.white : kInk)),
          ]),
        ),
        Container(width: 2, height: 5, color: sel ? kBlue : const Color(0xFFCDD3DD)),
      ]),
    );
    final img = await NOverlayImage.fromWidget(widget: w, size: sz, context: context);
    _img[k] = img;
    return img;
  }

  Future<NOverlayImage> _icon(String icon, bool sel, bool apt) async {
    final k = '$icon|$sel|$apt';
    final have = _img[k];
    if (have != null) return have;
    if (apt) await precacheImage(const AssetImage('assets/icons/apt.png'), context); // 그림으로 찍기 전에 미리 읽어 둠
    // 버스 정류장('bus')·그림 핀(pin_)은 웹 미리보기와 같은 정류장 쉼터 그림 (대표님 11-28: 설치 파일만 버스 그림으로 나옴)
    final pinFile = icon == 'bus' ? 'pin_busstop' : (icon.startsWith('pin_') ? icon : '');
    if (pinFile.isNotEmpty && mounted) await precacheImage(AssetImage('assets/icons/$pinFile.png'), context);
    if (!apt && kColorPng.contains(icon) && mounted) await precacheImage(AssetImage('assets/icons/$icon.png'), context);
    if (!mounted) return NOverlayImage.fromAssetImage('assets/icons/apt.png');
    final w = apt
        ? Image.asset('assets/icons/apt.png', width: 46, height: 46) // 우리 단지: 웃는 집 (대표님 11-24)
        : pinFile.isNotEmpty
            ? Image.asset('assets/icons/$pinFile.png', width: sel ? 52 : 44, height: sel ? 52 : 44, filterQuality: FilterQuality.medium)
            : Container(
                width: sel ? 40 : 32,
                height: sel ? 40 : 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(sel ? 13 : 10),
                  border: Border.all(color: sel ? kBlue : const Color(0xFFCFD7E4), width: sel ? 2 : 1),
                ),
                child: LineIcon(icon, size: sel ? 28 : 23),
              );
    final img = await NOverlayImage.fromWidget(widget: w, size: apt ? const Size(46, 46) : (pinFile.isNotEmpty ? Size(sel ? 52 : 44, sel ? 52 : 44) : Size(sel ? 40 : 32, sel ? 40 : 32)), context: context);
    _img[k] = img;
    return img;
  }

  Future<void> _sync() async {
    final cc = c;
    if (cc == null || !mounted) return;
    final sig = widget.pins.map((p) => '${p.id}${p.selected ? 1 : 0}${p.dot ? 'd' : ''}${p.box ? 'b' : ''}${p.badge}').join(',');
    if (sig == _sig) return;
    _sig = sig;
    final set = <NAddableOverlay>{};
    for (final p in widget.pins) {
      final m = NMarker(
        id: p.id,
        position: _n(p.pos),
        anchor: p.dot ? const NPoint(0.5, 0.5) : const NPoint(0.5, 1),
        icon: p.dot
            ? await _dot()
            : p.badge.isNotEmpty
            ? await _badge(p.icon, p.badge, p.selected)
            : (p.box && p.name.isNotEmpty && !p.apt)
                ? await _box(p.icon, p.name, p.selected)
                : await _icon(p.icon, p.selected, p.apt),
        caption: p.name.isEmpty || p.dot || (p.box && !p.apt && p.badge.isEmpty) || (!p.box && !p.apt && !p.selected)
            ? null
            : NOverlayCaption(
                text: p.name,
                textSize: p.selected || p.apt ? 13 : 11,
                color: p.apt || p.selected ? kBlue : kInk,
                haloColor: Colors.white,
              ),
        subCaption: p.selected && p.sub.isNotEmpty ? NOverlayCaption(text: p.sub, textSize: 10, color: kSub, haloColor: Colors.white) : null,
        isHideCollidedCaptions: !(p.selected || p.apt),
        isForceShowCaption: p.selected || p.apt,
      );
      if (p.selected || p.apt) m.setGlobalZIndex(p.selected ? 250000 : 240000);
      m.setOnTapListener((_) => widget.onPinTap?.call(p.id));
      set.add(m);
      if (!mounted) return;
    }
    if (!mounted || sig != _sig) return;
    await cc.clearOverlays(type: NOverlayType.marker);
    await cc.addOverlayAll(set);
  }

  @override
  Widget build(BuildContext context) => _zoomable(() => c, NaverMap(
        forceGesture: true, // 12-13 대표님: 스크롤 화면 안 지도가 두 손가락 확대·축소가 안 됨 — 지도가 손동작을 먼저 받게
        options: NaverMapViewOptions(
          initialCameraPosition: NCameraPosition(target: _n(widget.center), zoom: widget.zoom),
          locale: const Locale('ko'),
          logoClickEnable: false,
          rotationGesturesEnable: false,
          tiltGesturesEnable: false,
          minZoom: 8,
          maxZoom: 19,
        ),
        onMapReady: (ctl) {
          c = ctl;
          _attach(widget.ctl, ctl);
          _sig = '';
          _sync();
          widget.onReady?.call();
        },
        onMapTapped: (_, __) => widget.onMapTap?.call(),
        onCameraChange: (reason, isGesture) {
          if (isGesture) gesture = true;
        },
        onCameraIdle: () async {
          final cc = c;
          if (cc == null) return;
          final g = gesture;
          gesture = false;
          final cam = await cc.getCameraPosition();
          final b = await cc.getContentBounds();
          widget.onIdle?.call(_l(cam.target), cam.zoom, (_l(b.southWest), _l(b.northEast)), g);
        },
      ));
}

// 자유 모양 점·선·원 지도 (주유소·충전소·약국·버스 노선용)
Widget naverRich({Key? key, required LatLng center, double zoom = 15, List<DnMark> marks = const [], List<DnLine> lines = const [], List<DnCircle> circles = const [], VoidCallback? onMapTap, DnIdle? onIdle, VoidCallback? onReady, DnMapCtl? ctl, bool traffic = false}) =>
    _NRich(key: key, center: center, zoom: zoom, marks: marks, lines: lines, circles: circles, onMapTap: onMapTap, onIdle: onIdle, onReady: onReady, ctl: ctl, traffic: traffic);

class _NRich extends StatefulWidget {
  final LatLng center;
  final double zoom;
  final List<DnMark> marks;
  final List<DnLine> lines;
  final List<DnCircle> circles;
  final VoidCallback? onMapTap, onReady;
  final DnIdle? onIdle;
  final DnMapCtl? ctl;
  final bool traffic;
  const _NRich({super.key, required this.center, required this.zoom, required this.marks, required this.lines, required this.circles, this.onMapTap, this.onIdle, this.onReady, this.ctl, this.traffic = false});
  @override
  State<_NRich> createState() => _NRichState();
}

class _NRichState extends State<_NRich> {
  NaverMapController? c;
  bool gesture = false;
  final Map<String, NOverlayImage> _img = {};
  String _sig = '';
  // 12-11 대표님: 버스가 실시간으로 굴러가게 — 점 위치만 바뀌면 지도를 다 지우지 않고 그 점만 옮김
  final Map<String, NMarker> _mks = {};
  final Map<String, String> _mkKey = {};
  final Map<String, LatLng> _mkPos = {};
  bool _moving = false, _again = false;

  @override
  void didUpdateWidget(covariant _NRich old) {
    super.didUpdateWidget(old);
    _sync();
  }

  Future<void> _sync() async {
    final cc = c;
    if (cc == null || !mounted) return;
    // 모양(점 종류·선·원)이 같으면 위치·그림만 바꿈
    final sig = [
      for (final m in widget.marks) '${m.id}:${m.z}:${m.center}',
      for (final l in widget.lines) 'L${l.points.length}${l.points.isEmpty ? '' : l.points.first}',
      for (final o in widget.circles) 'C${o.pos}${o.meters}',
    ].join(',');
    if (sig == _sig) {
      if (_moving) {
        _again = true;
        return;
      }
      _moving = true;
      try {
        for (final m in widget.marks) {
          final mk = _mks[m.id];
          if (mk == null) continue;
          if (_mkKey[m.id] != m.key) {
            var img = _img[m.key];
            if (img == null) {
              if (!mounted) return;
              img = await NOverlayImage.fromWidget(widget: m.child, size: m.size, context: context);
              _img[m.key] = img;
            }
            if (!mounted || sig != _sig) return;
            mk.setIcon(img);
            mk.setSize(m.size);
            _mkKey[m.id] = m.key;
          }
          if (_mkPos[m.id] != m.pos) {
            mk.setPosition(_n(m.pos));
            _mkPos[m.id] = m.pos;
          }
          if (m.onTap != null) mk.setOnTapListener((_) => m.onTap!());
        }
      } finally {
        _moving = false;
      }
      if (_again && mounted) {
        _again = false;
        _sync();
      }
      return;
    }
    _sig = sig;
    final mks = <String, NMarker>{}, keys = <String, String>{}, poss = <String, LatLng>{};
    final set = <NAddableOverlay>{};
    for (final l in widget.lines) {
      if (l.points.length < 2) continue;
      set.add(NPolylineOverlay(id: 'line${set.length}', coords: [for (final p in l.points) _n(p)], color: l.color, width: l.width));
    }
    for (final o in widget.circles) {
      set.add(NCircleOverlay(id: 'circle${set.length}', center: _n(o.pos), radius: o.meters, color: o.fill, outlineColor: o.line, outlineWidth: 1));
    }
    if (widget.marks.any((m) => m.id == '_apt')) await precacheImage(const AssetImage('assets/icons/apt.png'), context); // 단지 표시 그림
    for (final m in widget.marks) {
      var img = _img[m.key];
      if (img == null) {
        if (!mounted) return;
        img = await NOverlayImage.fromWidget(widget: m.child, size: m.size, context: context);
        _img[m.key] = img;
      }
      final mk = NMarker(id: m.id, position: _n(m.pos), icon: img, size: m.size, anchor: m.center ? const NPoint(0.5, 0.5) : const NPoint(0.5, 1));
      if (m.z != 0) mk.setGlobalZIndex(200000 + m.z);
      if (m.onTap != null) mk.setOnTapListener((_) => m.onTap!());
      set.add(mk);
      mks[m.id] = mk;
      keys[m.id] = m.key;
      poss[m.id] = m.pos;
    }
    if (!mounted || sig != _sig) return;
    await cc.clearOverlays();
    await cc.addOverlayAll(set);
    _mks
      ..clear()
      ..addAll(mks);
    _mkKey
      ..clear()
      ..addAll(keys);
    _mkPos
      ..clear()
      ..addAll(poss);
  }

  @override
  Widget build(BuildContext context) => _zoomable(() => c, NaverMap(
        forceGesture: true, // 12-13 대표님: 스크롤 화면 안 지도가 두 손가락 확대·축소가 안 됨 — 지도가 손동작을 먼저 받게
        options: NaverMapViewOptions(
          initialCameraPosition: NCameraPosition(target: _n(widget.center), zoom: widget.zoom),
          locale: const Locale('ko'),
          logoClickEnable: false,
          rotationGesturesEnable: false,
          tiltGesturesEnable: false,
          minZoom: 7,
          maxZoom: 19,
          // 12-09 실시간 교통: 네이버 교통 정보 층 (원활 초록 · 서행 주황 · 정체 빨강)
          activeLayerGroups: widget.traffic ? const [NLayerGroup.building, NLayerGroup.traffic] : const [NLayerGroup.building],
        ),
        onMapReady: (ctl) {
          c = ctl;
          _attach(widget.ctl, ctl);
          _sig = '';
          _sync();
          widget.onReady?.call();
        },
        onMapTapped: (_, __) => widget.onMapTap?.call(),
        onCameraChange: (reason, isGesture) {
          if (isGesture) gesture = true;
        },
        onCameraIdle: () async {
          final cc = c;
          if (cc == null) return;
          final g = gesture;
          gesture = false;
          final cam = await cc.getCameraPosition();
          final b = await cc.getContentBounds();
          widget.onIdle?.call(_l(cam.target), cam.zoom, (_l(b.southWest), _l(b.northEast)), g);
        },
      ));
}


// 지도 오른쪽 위 확대·축소 단추 (12-13 대표님: 「축소 확대 버튼도 없고」) — 흰 바탕, 가는 선, 옅은 그림자
Widget _zoomable(NaverMapController? Function() ctl, Widget map) => Stack(children: [
      Positioned.fill(child: map),
      Positioned(
        right: 10,
        top: 10, // 아래쪽은 정류장·가게 설명 카드가 뜨는 자리라 위로
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFDDE3E0)),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _zbtn(Icons.add_rounded, () => ctl()?.updateCamera(NCameraUpdate.zoomIn())),
            Container(width: 22, height: 1, color: const Color(0xFFE6EAE8)),
            _zbtn(Icons.remove_rounded, () => ctl()?.updateCamera(NCameraUpdate.zoomOut())),
          ]),
        ),
      ),
    ]);

Widget _zbtn(IconData i, VoidCallback f) => InkWell(
      onTap: f,
      child: SizedBox(width: 36, height: 36, child: Icon(i, size: 20, color: const Color(0xFF3B4A42))),
    );
