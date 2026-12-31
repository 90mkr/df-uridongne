// 구글 플레이 「포그라운드 서비스 권한」 신고용 사용 장면 (12-31): 가상 안드로이드에서 「지하철 안내 시작」을 실제로 눌러 보임 — ride-video 제작에서만
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dongne/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester t, String s, {int after = 2500, bool show = false}) async {
    final f = find.textContaining(s);
    for (var i = 0; i < 300 && f.hitTestable().evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (show && i > 20 && f.evaluate().isNotEmpty) {
        try {
          await t.ensureVisible(f.first);
        } catch (_) {}
      }
    }
    final ok = f.hitTestable().evaluate().isNotEmpty;
    debugPrint('MARK:tap $s ${ok ? 'ok' : 'NOT FOUND'}');
    if (!ok) {
      debugPrint('MARK:texts ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? '').where((x) => x.isNotEmpty).take(80).join(' / ')}');
      return;
    }
    await t.tap(f.hitTestable().last, warnIfMissed: false);
    await wait(t, after);
  }

  testWidgets('지하철 안내 시연', (t) async {
    final keep = FlutterError.onError;
    FlutterError.onError = (d) => debugPrint('무시한 경고: ${d.exceptionAsString()}');
    app.main();
    await wait(t, 12000);
    await tap(t, '노선도 보기', after: 6000);
    debugPrint('MARK:REC');
    await wait(t, 3000);
    await tap(t, '도착역 찾기', after: 2000);
    await t.enterText(find.byType(TextField).last, '예술회관');
    await wait(t, 1500);
    await tap(t, '예술회관역', after: 5000);
    await tap(t, '지하철 안내 시작', after: 6000, show: true);
    await tap(t, '지금 탔어요', after: 4000);
    debugPrint('MARK:SHADE1'); // 밖에서: 홈으로 나가 알림창 · 잠금 화면 · 돌아오기
    await wait(t, 34000);
    await tap(t, '인천터미널역', after: 3000, show: true);
    debugPrint('MARK:SHADE2');
    await wait(t, 16000);
    await tap(t, '안내 끝내기', after: 3000);
    debugPrint('MARK:SHADE3');
    await wait(t, 12000);
    debugPrint('MARK:END');
    await wait(t, 6000);
    FlutterError.onError = keep;
  }, timeout: const Timeout(Duration(minutes: 12)));
}
