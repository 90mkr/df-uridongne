// 애플 심사용 시연 영상 (12-07): 가상 아이폰에서 앱을 켜 평소 쓰는 흐름을 스스로 눌러 보임 — ios-demo 제작에서만 돌림
// 순서: 홈 → 날씨·약국·버스·지하철 → 내 정보·로그인(심사용 계정) → 동네 이야기(신고·차단) → 회원 탈퇴 창(취소)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dongne/core/fb.dart';
import 'package:dongne/main.dart' as app;

const _email = String.fromEnvironment('REVIEW_EMAIL', defaultValue: 'review@needzkok.com');
const _pass = String.fromEnvironment('REVIEW_PASS');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<bool> tap(WidgetTester t, Finder f, {int after = 2500}) async {
    for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    if (f.evaluate().isEmpty) return false;
    try {
      await t.ensureVisible(f.first);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(f.first, warnIfMissed: false);
    } catch (_) {
      return false;
    }
    await wait(t, after);
    return true;
  }

  Future<void> back(WidgetTester t) async {
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    if (nav.canPop()) nav.pop();
    await wait(t, 1500);
  }

  Future<void> scroll(WidgetTester t, double dy) async {
    final s = find.byType(Scrollable);
    if (s.evaluate().isEmpty) return;
    try {
      await t.fling(s.first, Offset(0, dy), 900);
    } catch (_) {}
    await wait(t, 1800);
  }

  testWidgets('심사용 시연', (t) async {
    // 심사용 계정 준비 (없으면 만들기) — 화면 밖에서 먼저 하고 로그아웃
    // 지도 부품의 개발용 경고(디버그 빌드 전용)가 시연을 멈추지 않게 — 기록만 하고 계속
    final keep = FlutterError.onError;
    FlutterError.onError = (d) => debugPrint('무시한 경고: ${d.exceptionAsString()}');
    app.main();
    await wait(t, 6000);
    if (_pass.isNotEmpty) {
      final e = await signInEmail(_email, _pass);
      if (e != null) await signInEmail(_email, _pass, join: true, nick: '심사용');
      await signOut();
    }
    await wait(t, 1500);

    // 1) 홈 둘러보기
    await scroll(t, -700);
    await scroll(t, -700);
    await scroll(t, 1400);
    await wait(t, 1500);

    // 2) 생활 도구 몇 가지
    for (final name in ['오늘 날씨', '지금 문 연 약국', '단지 앞 버스', '지하철 시간표']) {
      if (await tap(t, find.text(name), after: 4500)) {
        await scroll(t, -500);
        await back(t);
      }
    }

    // 3) 전화번호부·생활 도구 탭
    await tap(t, find.text('전화번호부'), after: 4000);
    await tap(t, find.text('생활 도구'), after: 3500);

    // 4) 내 정보 → 로그인 (심사용 이메일 계정)
    await tap(t, find.text('내 정보'), after: 2500);
    if (await tap(t, find.text('로그인'), after: 2500)) {
      final fields = find.byType(TextField);
      if (fields.evaluate().length >= 2) {
        await t.enterText(fields.at(fields.evaluate().length - 2), _email);
        await wait(t, 800);
        await t.enterText(fields.last, _pass);
        await wait(t, 800);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await wait(t, 800);
        await tap(t, find.text('이메일로 로그인'), after: 5000);
      }
    }
    await wait(t, 2000);

    // 5) 동네 이야기: 이웃 글 열기 → 메뉴(신고하기·이 이웃 차단하기) 보여 주기
    await tap(t, find.text('동네 이야기'), after: 4000);
    var rows = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Row');
    // 우리 단지에 글이 없으면 우리 동네 → 전국톡 순으로 이웃 글을 찾아 엶
    for (final tab in ['우리 동네', '전국톡']) {
      if (rows.evaluate().isNotEmpty) break;
      await tap(t, find.text(tab), after: 5000);
      rows = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Row');
    }
    if (await tap(t, rows, after: 3500)) {
      if (await tap(t, find.byIcon(Icons.more_vert_rounded), after: 3000)) {
        // 신고하기를 눌러 흐름을 보여 줌 (실제 신고 접수까지)
        await tap(t, find.text('신고하기'), after: 3500);
        if (await tap(t, find.byIcon(Icons.more_vert_rounded), after: 2500)) {
          await tap(t, find.text('이 이웃 차단하기'), after: 3500);
        }
      }
      await back(t);
    }

    // 6) 내 정보 → 회원 탈퇴 창 (보여 주기만 하고 취소)
    await tap(t, find.text('내 정보'), after: 2000);
    await scroll(t, -1200);
    if (await tap(t, find.text('회원 탈퇴'), after: 4000)) {
      await tap(t, find.text('닫기'), after: 2000);
    }
    await wait(t, 3000);
    FlutterError.onError = keep;
  }, timeout: const Timeout(Duration(minutes: 10)));
}
