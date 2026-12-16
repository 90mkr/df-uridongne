// 12-16 대표님 「이 방에서 실전 적용, 송도부터」: 송도 단지에서만 「3D 지도로 동네 가게 보기」
// 화면은 needzkok.com/ic1-3d.html?m=shop (웹 페이지라 앱 업데이트 없이 고칠 수 있음). 기존 지도는 그대로 두고 단추만 더함.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/ui.dart';

bool shop3dOn(Complex c) => c.areaId == 'songdo';

void openShop3d(Complex c, {String? cat}) => openUrl(
      'https://needzkok.com/ic1-3d.html?m=shop&lat=${c.pos.latitude.toStringAsFixed(5)}&lng=${c.pos.longitude.toStringAsFixed(5)}${cat == null || cat.isEmpty ? '' : '&cat=$cat'}',
      inApp: true,
    );

/// 동네 전화번호부 화면 안 한 줄 (짙은 녹색 띠)
class Shop3DRow extends StatelessWidget {
  final Complex c;
  const Shop3DRow({super.key, required this.c});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openShop3d(c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(color: const Color(0xFF0B1F16), borderRadius: BorderRadius.circular(8)),
          child: const Row(children: [
            Text('3D', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF7FE0AA), letterSpacing: -0.3)),
            SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: '송도 동네 가게를 ', style: TextStyle(fontWeight: FontWeight.w400)),
                  TextSpan(text: '3D 지도로', style: TextStyle(fontWeight: FontWeight.w800)),
                ]), style: TextStyle(fontSize: 14, color: Colors.white, letterSpacing: -0.4)),
                SizedBox(height: 1),
                Text('실제 건물 위에서 가게 위치를 한눈에', style: TextStyle(fontSize: 11.5, color: Color(0xFF93B8A3))),
              ]),
            ),
            Text('보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF7FE0AA))),
            Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF7FE0AA)),
          ]),
        ),
      );
}

/// 업종 목록 머리 줄의 작은 「3D」 단추
class Shop3DBtn extends StatelessWidget {
  final Complex c;
  final String cat;
  const Shop3DBtn({super.key, required this.c, required this.cat});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => openShop3d(c, cat: cat),
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF0B1F16), borderRadius: BorderRadius.circular(15)),
            child: const Text('3D', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF7FE0AA))),
          ),
        ),
      );
}
