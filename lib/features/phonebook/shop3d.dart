// 12-16 대표님: 동네 가게 「지도로 보기」를 새 지도(실제 건물 입체 지도)로 기본 적용 — 전국, 「3D」라는 말은 쓰지 않음
// 화면은 needzkok.com/ic1-3d.html?m=shop (웹 페이지라 앱 업데이트 없이 고칠 수 있음)
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/ui.dart';

// 12-16 대표님 「전국으로 확대」: 동네(areaId)가 없는 곳(지금 내 위치 등)도 새 지도로 — 지도 쪽이 그 자리 가게를 카카오에서 채움
// 12-17 대표님 「기존 정보가 훨씬 나음 — 지도만 바꾸면 됨」: 웹 지도 화면으로 넘기지 않고 앱 안 기존 지도 화면으로 되돌림 (바탕만 새 지도로 바꾸는 일은 따로)
bool shop3dOn(Complex c) => false;

// 제목에 쓸 동네 이름: 송도는 「송도」, 그 밖엔 주소의 시·군·구 (예: 「기장군」)
String shop3dName(Complex c) {
  if (c.areaId == 'songdo') return '송도';
  final p = c.addr.split(' ').where((w) => w.isNotEmpty).toList();
  return p.length > 1 ? p[1] : (p.isEmpty ? '우리' : p[0]);
}

// 12-16: 가게를 눌러 열면 그 가게 자리(fy·fx)도 넘김 — 동네 자료에 없는 가게(카카오에서 바로 채운 곳)도 지도가 그 자리로 감
void openShop3d(Complex c, {String? cat, String? focus, LatLng? at}) => openUrl(
      'https://needzkok.com/ic1-3d.html?m=shop&a=${Uri.encodeComponent(c.areaId)}&n=${Uri.encodeComponent(shop3dName(c))}'
      '&lat=${c.pos.latitude.toStringAsFixed(5)}&lng=${c.pos.longitude.toStringAsFixed(5)}'
      '${cat == null || cat.isEmpty ? '' : '&cat=$cat'}${focus == null || focus.isEmpty ? '' : '&f=${Uri.encodeComponent(focus)}'}'
      '${at == null ? '' : '&fy=${at.latitude.toStringAsFixed(6)}&fx=${at.longitude.toStringAsFixed(6)}'}',
      inApp: true,
    );
