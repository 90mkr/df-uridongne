// 12-17 20시 대표님 「정류장 화면 안 작은 지도를 3D로」: 3D 버스 지도(needzkok.com/bus3d.html?e=1)를 앱 화면 안에 끼워 보여 주는 칸
// 휴대폰 앱은 웹뷰, 크롬판(웹)은 iframe. 손으로는 안 움직이고(누르면 크게 보기), 겉 단추·판은 3D 쪽에서 숨김
export 'bus3d_view_io.dart' if (dart.library.js_interop) 'bus3d_view_web.dart';
