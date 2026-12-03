// 재미 (생활 도구 칸) → 소통방 재미코너와 같은 화면을 엽니다 (대표님 12-03: 재미 = 재미코너).
// 놀이 목록·카드는 lib/features/board/fun.dart 한곳에서만 관리합니다.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/ui.dart';
import '../board/fun.dart';

class FunFeature extends Feature {
  @override
  String get id => 'fun';
  @override
  String get name => '재미';
  @override
  String get icon => 'fun';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 70;
  @override
  String get version => '0.2.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => DetailPage(
        title: '재미',
        icon: 'fun',
        body: FunCorner(c: c),
      );
}
