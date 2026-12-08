// 우리 동네 육아 — 테마 방 (12-09 대표님: 「니즈콕에 육아 정보란」, 「틀부터」)
// 생활 도구 한 칸 → 테마 첫 화면(BabyHub): 밤에 아이가 아프면 / 달빛어린이병원 · 소아과 · 수유실 · 놀이터 · 어린이집 · 유치원 · 예방접종 · 지원금
// 지금은 화면 틀만 — 칸마다 자료를 붙이는 순서는 plans/육아-자료.md
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/theme.dart';
import 'hub.dart';

class BabyFeature extends Feature {
  @override
  String get id => 'baby';
  @override
  String get name => '육아';
  @override
  String get icon => 'baby';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 6; // 반려동물(5) 바로 뒤
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftYellow;

  @override
  Widget page(BuildContext context, Complex c) => BabyHub(complex: c);
}
