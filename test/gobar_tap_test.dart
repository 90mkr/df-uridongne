// 12-17 대표님: 단지 앞 버스 화면의 「어디로 가세요? 길찾기」를 눌러도 안 열림 — 실제 화면 구성 그대로 눌러 봄
import 'package:dongne/core/collapse_head.dart';
import 'package:dongne/core/data.dart';
import 'package:dongne/features/bus/go_page.dart';
import 'package:dongne/features/bus/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('단지 앞 버스 그림 머리에 겹쳐 올린 길찾기 칸 윗부분을 눌러도 길찾기 화면이 열림', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final c = Complex(id: 't', name: '시험 단지', addr: '인천 연수구', areaId: '', lat: 37.39, lng: 126.64);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (ctx) {
          final top = MediaQuery.paddingOf(ctx).top;
          return ArtScrollPage(
            fullH: top + 136,
            header: const BusHeader(title: '단지 앞 버스', alignW: 720),
            slimBar: const SlimBar(title: '단지 앞 버스'),
            padding: const EdgeInsets.fromLTRB(0, 18, 0, 30),
            maxWidth: 720,
            overlap: 46, // 실제 화면처럼 그림 머리에 겹쳐 올림
            children: [const SizedBox(height: 4), GoBar(c: c), const SizedBox(height: 600)],
          );
        }),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    final hit = find.text('어디로 가세요?');
    expect(hit, findsOneWidget);
    // 글자(칸 윗부분)를 누름 — 예전 Transform 방식에서는 여기가 안 눌렸음
    await t.tap(hit, warnIfMissed: true);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(GoPage), findsOneWidget);
  });
  testWidgets('[확인용] 예전 Transform 방식 길찾기 칸 윗부분을 눌러도 길찾기 화면이 열림', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final c = Complex(id: 't', name: '시험 단지', addr: '인천 연수구', areaId: '', lat: 37.39, lng: 126.64);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (ctx) {
          final top = MediaQuery.paddingOf(ctx).top;
          return ArtScrollPage(
            fullH: top + 136,
            header: const BusHeader(title: '단지 앞 버스', alignW: 720),
            slimBar: const SlimBar(title: '단지 앞 버스'),
            padding: const EdgeInsets.fromLTRB(0, 18, 0, 30),
            maxWidth: 720,
            children: [Transform.translate(offset: const Offset(0, -46), child: Column(children: [const SizedBox(height: 4), GoBar(c: c)])), const SizedBox(height: 600)],
          );
        }),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    final hit = find.text('어디로 가세요?');
    expect(hit, findsOneWidget);
    // 글자(칸 윗부분)를 누름 — 예전 Transform 방식에서는 여기가 안 눌렸음
    await t.tap(hit, warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(GoPage), findsNothing);
  });
}
