// 편의 도구 (12-12 대표님: 생활 도구에 「편의 도구」 묶음 — 작은 도구를 하나씩 한 페이지로)
// 도구 하나 = Feature 하나. 생활 도구 탭의 「편의 도구」 묶음에 나란히 나온다 (묶음 목록: lib/core/tools_tab.dart).
// 1번 단위 변환 (12-12) · 2번 체크리스트 (12-13)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/ui.dart';
import 'checklist.dart';
import 'unit.dart';

class UnitFeature extends Feature {
  @override
  String get id => 'unit';
  @override
  String get name => '단위 변환';
  @override
  String get icon => 'unit';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 80;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '단위 변환', body: UnitPage());
}

class ChecklistFeature extends Feature {
  @override
  String get id => 'checklist';
  @override
  String get name => '체크리스트';
  @override
  String get icon => 'checklist';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 81;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '체크리스트', body: ChecklistPage());
}
