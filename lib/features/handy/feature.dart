// 편의 도구 (12-12 대표님: 생활 도구에 「편의 도구」 묶음 — 작은 도구를 하나씩 한 페이지로)
// 도구 하나 = Feature 하나. 생활 도구 탭의 「편의 도구」 묶음에 나란히 나온다 (묶음 목록: lib/core/tools_tab.dart).
// 1번 단위 변환 (12-12) · 2번 체크리스트 · 3번 화면 자 · 4번 수평계 · 5번 소음 측정기 · 6번 타이머·스톱워치 · 7번 공학 계산기 (12-13)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/ui.dart';
import 'calc.dart';
import 'checklist.dart';
import 'level.dart';
import 'ruler.dart';
import 'sound.dart';
import 'timer.dart';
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

class RulerFeature extends Feature {
  @override
  String get id => 'ruler';
  @override
  String get name => '화면 자';
  @override
  String get icon => 'ruler';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 82;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '화면 자', body: RulerPage());
}

class LevelFeature extends Feature {
  @override
  String get id => 'level';
  @override
  String get name => '수평계';
  @override
  String get icon => 'level';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 83;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '수평계', body: LevelPage());
}

class SoundFeature extends Feature {
  @override
  String get id => 'sound';
  @override
  String get name => '소음 측정기';
  @override
  String get icon => 'sound';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 84;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '소음 측정기', body: SoundPage());
}

class TimerFeature extends Feature {
  @override
  String get id => 'timer';
  @override
  String get name => '타이머·스톱워치';
  @override
  String get icon => 'timer';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 85;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '타이머·스톱워치', body: TimerPage());
}

class CalcFeature extends Feature {
  @override
  String get id => 'calc';
  @override
  String get name => '공학 계산기';
  @override
  String get icon => 'calc';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 86;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => const DetailPage(title: '공학 계산기', body: CalcPage());
}
