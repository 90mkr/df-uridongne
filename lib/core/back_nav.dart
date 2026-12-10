// 이전 화면으로 쉽게 가기 (12-10 대표님: 「이전으로 가려면 위쪽까지 가야 한다」)
// ① 화면 왼쪽 끝에서 오른쪽으로 밀기 — theme.dart 의 pageTransitionsTheme (아이폰식 넘김)
// ② 휴대폰·브라우저 「뒤로」 — 앱 안 이전 화면으로 (MaterialApp 기본 동작, 웹은 한 칸씩)
// ③ 화면 왼쪽 아래 떠 있는 작은 「‹ 이전」 단추 — 하위 화면에서만, 글자판·아래 창이 떠 있을 땐 숨김
import 'package:flutter/material.dart';

final navKey = GlobalKey<NavigatorState>();

class BackNavObserver extends NavigatorObserver {
  final depth = ValueNotifier<int>(0); // 홈 위에 쌓인 화면 수
  final popup = ValueNotifier<bool>(false); // 맨 위가 아래 창·알림 창인지
  final _stack = <Route>[];

  void _sync() {
    depth.value = _stack.whereType<PageRoute>().length - 1;
    popup.value = _stack.isNotEmpty && _stack.last is PopupRoute;
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    _stack.add(route);
    _sync();
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    _stack.remove(route);
    _sync();
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    _stack.remove(route);
    _sync();
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      _stack[i] = newRoute;
    } else if (newRoute != null) {
      _stack.add(newRoute);
    }
    _sync();
  }
}

final backNav = BackNavObserver();

/// MaterialApp.builder 안에서 화면 위에 겹쳐 놓는 「‹ 이전」 단추
class BackFab extends StatelessWidget {
  const BackFab({super.key});

  @override
  Widget build(BuildContext context) {
    final kb = MediaQuery.of(context).viewInsets.bottom > 0;
    return ValueListenableBuilder<int>(
      valueListenable: backNav.depth,
      builder: (_, d, __) => ValueListenableBuilder<bool>(
        valueListenable: backNav.popup,
        builder: (_, pop, __) {
          final show = d > 0 && !pop && !kb;
          return Positioned(
            left: 14,
            bottom: 16,
            child: IgnorePointer(
              ignoring: !show,
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: Material(
                  color: Colors.white.withValues(alpha: 0.96),
                  shape: const StadiumBorder(side: BorderSide(color: Color(0xFFE3E6E8))),
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => navKey.currentState?.maybePop(),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.only(left: 10, right: 14),
                      decoration: const ShapeDecoration(
                        shape: StadiumBorder(),
                        shadows: [BoxShadow(color: Color(0x14000000), blurRadius: 12)],
                      ),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.chevron_left_rounded, size: 22, color: Color(0xFF3A4046)),
                        SizedBox(width: 1),
                        Text('이전', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF3A4046), letterSpacing: -0.2)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
