// 우리동네 문화 — 테마 방 (12-09 대표님: 「우리동네 문화란을 만들어 행사 넣고, 추가로 제공 가능한 정보 찾아」)
// 생활 도구 한 칸 → 테마 첫 화면(CultureHub): 문화가 있는 날 · 우리 동네 행사·축제 · 칸 8개
// (행사·축제 · 공연 · 전시 · 도서관 · 문화강좌 · 영화관 · 공공시설 예약 · 문화누리카드)
// 행사·축제는 지금 바로 쓰고, 나머지 칸은 자료를 붙이는 순서대로 — plans/문화-자료.md
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/theme.dart';
import 'hub.dart';

class CultureFeature extends Feature {
  @override
  String get id => 'culture';
  @override
  String get name => '우리동네 문화';
  @override
  String get icon => 'culture';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 7; // 육아(6) 뒤
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftOrange;

  @override
  Widget page(BuildContext context, Complex c) => CultureHub(complex: c);
}
