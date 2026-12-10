// 이전 화면으로 쉽게 가기 (12-10 대표님: 「이전으로 가려면 위쪽까지 가야 한다」)
// ① 화면 왼쪽 끝에서 오른쪽으로 밀기 — theme.dart 의 pageTransitionsTheme (아이폰식 넘김)
// ② 휴대폰·브라우저 「뒤로」 — 앱 안 이전 화면으로 (MaterialApp 기본 동작, 웹은 한 칸씩)
// ③ 화면 왼쪽 아래 떠 있는 작은 「‹ 이전」 단추 — 하위 화면에서만, 글자판·아래 창이 떠 있을 땐 숨김
//    반투명, 꾹 눌러 끌면 원하는 자리로 옮김 (자리 기억)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

// 하단바 칸 (0 = 홈). 홈이 아닌 칸에서도 「‹ 이전」 단추가 나와 홈으로 돌아가게 (12-10 대표님)
final shellTab = ValueNotifier<int>(0);
VoidCallback? goHomeTab;

/// MaterialApp.builder 안에서 화면 위에 겹쳐 놓는 「‹ 이전」 단추
/// 12-10 대표님: 반투명으로, 꾹 눌러서 원하는 자리로 옮길 수 있게 (옮긴 자리는 이 휴대폰에 기억)
class BackFab extends StatefulWidget {
  const BackFab({super.key});

  @override
  State<BackFab> createState() => _BackFabState();
}

class _BackFabState extends State<BackFab> {
  static const _w = 76.0, _h = 40.0, _key = 'back_fab_pos';
  Offset? _pos; // 화면 안 비율 (0~1), 없으면 왼쪽 아래 기본 자리
  bool _drag = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getStringList(_key);
      if (v != null && v.length == 2 && mounted) {
        setState(() => _pos = Offset(double.tryParse(v[0]) ?? 0, double.tryParse(v[1]) ?? 1));
      }
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    final o = _pos;
    if (o != null) await p.setStringList(_key, ['${o.dx}', '${o.dy}']);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final kb = mq.viewInsets.bottom > 0;
    final size = mq.size;
    final minY = mq.padding.top + 8, maxY = size.height - _h - 16;
    final maxX = size.width - _w - 8;
    // 비율 → 실제 위치 (화면 크기가 바뀌어도 같은 쪽에 남게)
    final left = _pos == null ? 14.0 : (8 + _pos!.dx * (maxX - 8)).clamp(8.0, maxX);
    final top = _pos == null ? maxY : (minY + _pos!.dy * (maxY - minY)).clamp(minY, maxY);
    return ValueListenableBuilder<int>(
      valueListenable: backNav.depth,
      builder: (_, d, __) => ValueListenableBuilder<bool>(
        valueListenable: backNav.popup,
        builder: (_, pop, __) => ValueListenableBuilder<int>(
        valueListenable: shellTab,
        builder: (_, tab, __) {
          // 홈 첫 화면에서는 절대 안 보임 (눌러도 갈 곳이 바깥뿐이라, 12-10 대표님) — 실제로 돌아갈 화면이 있을 때만
          final canPop = navKey.currentState?.canPop() ?? false;
          final show = (tab != 0 || (d > 0 && canPop)) && !pop && !kb;
          // 하단바가 있는 칸(전화번호부 등)에서는 하단바 위로 띄움
          final y = (d > 0 && canPop) ? top : top.clamp(minY, (size.height - _h - 88).clamp(minY, size.height));
          return Positioned(
            left: left,
            top: y,
            child: IgnorePointer(
              ignoring: !show,
              child: AnimatedOpacity(
                // 평소엔 반투명, 누르거나 옮기는 동안만 또렷하게
                opacity: !show ? 0 : (_drag ? 1 : 0.62),
                duration: const Duration(milliseconds: 160),
                child: GestureDetector(
                  onTap: () => (navKey.currentState?.canPop() ?? false) ? navKey.currentState?.maybePop() : goHomeTab?.call(),
                  onLongPressStart: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _drag = true);
                  },
                  onLongPressMoveUpdate: (e) {
                    final nx = (e.globalPosition.dx - _w / 2).clamp(8.0, maxX);
                    final ny = (e.globalPosition.dy - _h / 2).clamp(minY, maxY);
                    setState(() => _pos = Offset(
                          maxX > 8 ? (nx - 8) / (maxX - 8) : 0,
                          maxY > minY ? (ny - minY) / (maxY - minY) : 1,
                        ));
                  },
                  onLongPressEnd: (_) {
                    setState(() => _drag = false);
                    _save();
                  },
                  child: AnimatedScale(
                    scale: _drag ? 1.08 : 1,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      width: _w,
                      height: _h,
                      decoration: ShapeDecoration(
                        color: Colors.white,
                        shape: const StadiumBorder(side: BorderSide(color: Color(0xFFDDE1E4))),
                        shadows: [BoxShadow(color: Color(_drag ? 0x26000000 : 0x14000000), blurRadius: _drag ? 18 : 12)],
                      ),
                      child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.chevron_left_rounded, size: 22, color: Color(0xFF3A4046)),
                        SizedBox(width: 1),
                        Text('이전', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF3A4046), letterSpacing: -0.2, decoration: TextDecoration.none)),
                        SizedBox(width: 4),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}
