// 의료·안전 (12-10 대표님: 다른 앱의 「의료·안전」 화면 참고) — 응급실 실시간 빈 병상 · 아이 진료 · 병·의원 · 약국을 한 곳에
// 생활 도구 「의료·안전」 묶음 맨 앞. 근처 찾기 기능이라 「지금 내 위치」 기준도 따름(here.dart)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/theme.dart';
import 'page.dart';

class MedicalFeature extends Feature {
  @override
  String get id => 'medical';
  @override
  String get name => '의료·안전';
  @override
  String get icon => 'hosp';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 2;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftOrange;

  @override
  Widget page(BuildContext context, Complex c) => MedicalPage(complex: c);
}
