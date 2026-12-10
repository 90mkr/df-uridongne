// 네이버 지도 공용 모양 (웹·앱 같이)
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

class DnPin {
  final String id, name, sub, icon;
  final String badge; // 점 대신 보일 짧은 글자 (예: 주유소 가격 「1,689원」)
  final LatLng pos;
  final bool selected, apt;
  final bool box; // 콕플식 상자(아이콘+상호). false 면 아이콘만
  final bool dot; // 멀리서: 작은 점만
  const DnPin({this.box = false, this.dot = false, required this.id, required this.pos, this.name = '', this.sub = '', this.icon = 'pin', this.selected = false, this.apt = false, this.badge = ''});
}

typedef DnIdle = void Function(LatLng center, double zoom, (LatLng, LatLng)? bounds, bool gesture);

// 지도 조종 (네이버·오픈스트리트맵 어느 쪽이든 같은 말로)
class DnMapCtl {
  Future<void> Function(LatLng p, double zoom, bool animate)? onMove;
  Future<void> Function(List<LatLng> pts, EdgeInsets pad, double maxZoom)? onFit;
  Future<void> move(LatLng p, double zoom, {bool animate = true}) async => onMove?.call(p, zoom, animate);
  Future<void> fit(List<LatLng> pts, EdgeInsets pad, {double maxZoom = 17}) async => onFit?.call(pts, pad, maxZoom);
}

// 자유 모양 점: 기능이 만든 위젯 그대로 (예: 주유소 가격 말풍선). 아래 가운데가 그 위치를 가리킨다.
// key: 모양이 같으면 같은 글자 (네이버 지도는 위젯을 그림으로 한 번 바꿔 쓰므로, 가격·선택 등 모양이 바뀌면 key 도 바꿔 주세요)
class DnMark {
  final String id, key;
  final LatLng pos;
  final Widget child;
  final Size size;
  final VoidCallback? onTap;
  final int z; // 클수록 위
  final bool center; // true 면 그림 한가운데가 그 위치 (버스처럼 선 위에 딱 올라가야 하는 것)
  const DnMark({required this.id, required this.pos, required this.child, required this.size, required this.key, this.onTap, this.z = 0, this.center = false});
}

class DnLine {
  final List<LatLng> points;
  final Color color;
  final double width;
  const DnLine(this.points, {this.color = const Color(0xBF1CAF59), this.width = 4});
}

class DnCircle {
  final LatLng pos;
  final double meters;
  final Color fill, line;
  const DnCircle(this.pos, this.meters, {this.fill = const Color(0x141CAF59), this.line = const Color(0x591CAF59)});
}
