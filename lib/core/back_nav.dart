// 이전 화면으로 쉽게 가기 (12-10 대표님: 「이전으로 가려면 위쪽까지 가야 한다」)
// ① 화면 왼쪽 끝에서 오른쪽으로 밀기 — theme.dart 의 FadeInPlaceTransitions (12-11: 전환은 그 자리 페이드인)
// ② 휴대폰·브라우저 「뒤로」 — 앱 안 이전 화면으로 (MaterialApp 기본 동작, 웹은 한 칸씩)
// ③ 화면 왼쪽 아래 떠 있는 작은 「‹ 이전」 단추 — 하위 화면에서만, 글자판·아래 창이 떠 있을 땐 숨김
//    반투명, 꾹 눌러 끌면 원하는 자리로 옮김 (자리 기억)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

final navKey = GlobalKey<NavigatorState>();

/// 이 이름으로 연 화면에서는 아래 「‹ 이전」 단추를 띄우지 않음 — 처음 안내처럼 자기 「이전·다음」이 있는 화면 (12-19 수정 지시서 2-4)
const kNoBackFab = 'no-back-fab';

class BackNavObserver extends NavigatorObserver {
  final depth = ValueNotifier<int>(0); // 홈 위에 쌓인 화면 수
  final popup = ValueNotifier<bool>(false); // 맨 위가 아래 창·알림 창인지
  final _stack = <Route>[];
  Route? get top => _stack.isEmpty ? null : _stack.lastWhere((r) => r is PageRoute, orElse: () => _stack.last);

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
        builder: (_, tab, __) => ValueListenableBuilder<int>(
        valueListenable: pillTick,
        builder: (_, ___, ____) {
          // 홈 첫 화면에서는 절대 안 보임 (눌러도 갈 곳이 바깥뿐이라, 12-10 대표님) — 실제로 돌아갈 화면이 있을 때만
          final canPop = navKey.currentState?.canPop() ?? false;
          // 녹색 알약(PillHead) 머리가 있는 화면·하단바 칸(1~4)은 알약이 대신하므로 숨김 (12-11)
          final pillTop = d > 0 && pillRoutes.contains(backNav.top);
          final noFab = backNav.top?.settings.name == kNoBackFab;
          final show = ((tab == 5 && d == 0) || (d > 0 && canPop && !pillTop && !noFab)) && !pop && !kb;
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
      ),
    );
  }
}

/// 12-11 대표님: 화면 맨 위 왼쪽 끝에서 튀어나온 녹색 알약 — 맨 왼쪽 창 모양 ← 되돌아가기 + 오른쪽 화면 제목
/// 모든 화면 머리를 이것으로 통일. [inset] = 이 알약이 놓인 자리의 왼쪽 여백 (그만큼 당겨 화면 끝에 붙임)
/// 알약이 있는 화면에서는 아래 떠 있는 「‹ 이전」 단추를 숨김
final pillRoutes = <Route>{};
final pillTick = ValueNotifier<int>(0);

/// 이 아래 PillHead 는 그리지 않음 (자리만) — ArtScrollPage 그림 머리용
class PillHide extends InheritedWidget {
  const PillHide({super.key, required super.child});
  @override
  bool updateShouldNotify(PillHide o) => false;
}

class PillHead extends StatefulWidget {
  final String? title;
  final double inset;
  final double maxTitle; // 제목이 길면 말줄임
  final String? count; // 제목 옆 숫자 (예: 병원 473) — 알약 안에 같이
  const PillHead(this.title, {super.key, this.inset = 0, this.maxTitle = 230, this.count});

  @override
  State<PillHead> createState() => _PillHeadState();
}

class _PillHeadState extends State<PillHead> {
  Route? _r;
  double? _dx; // 실제로 화면 왼쪽 끝까지 당길 거리 (가운데 정렬된 넓은 화면에서도 끝에 붙게)

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    // 화면 넘김 동안의 움직임에 흔들리지 않게 그 화면(Scaffold) 기준으로 잼
    final anc = Scaffold.maybeOf(context)?.context.findRenderObject();
    final x = box.localToGlobal(Offset.zero, ancestor: anc is RenderBox ? anc : null).dx;
    if ((x - (_dx ?? -1)).abs() > 0.5) setState(() => _dx = x);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = ModalRoute.of(context);
    if (r != null && r != _r) {
      _r = r;
      pillRoutes.add(r);
      WidgetsBinding.instance.addPostFrameCallback((_) => pillTick.value++);
    }
  }

  @override
  void dispose() {
    final r = _r;
    if (r != null) {
      pillRoutes.remove(r);
      WidgetsBinding.instance.addPostFrameCallback((_) => pillTick.value++);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 12-12: 그림 머리 안의 알약은 숨김 (떠 있는 머리 줄에 같은 알약이 있음)
    if (context.dependOnInheritedWidgetOfExactType<PillHide>() != null) return const SizedBox(height: 43);
    final nav = Navigator.of(context);
    final t = widget.title;
    Widget pill = Material(
      color: const Color(0xFF17924F),
      elevation: 0,
      // 12-11 대표님(밤): 머리 줄 흰 바탕을 투명으로 바꿔 아래 내용과 겹치니 알약 둘레에 2px 흰 테두리,
      // 높이 120%(34→41) · 오른쪽 여백 2배
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(20.5)), side: BorderSide(color: Colors.white, width: 2)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => nav.canPop() ? nav.maybePop() : goHomeTab?.call(),
        child: Container(
          height: 41,
          padding: EdgeInsets.only(left: 11, right: t == null ? 28 : 36),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const CustomPaint(size: Size(34, 18), painter: _SpearArrow()),
            if (t != null) ...[
              const SizedBox(width: 11),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxTitle),
                child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.4, decoration: TextDecoration.none)),
              ),
              if (widget.count != null) ...[
                const SizedBox(width: 6),
                Text(widget.count!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w300, color: Color(0xE6FFFFFF), decoration: TextDecoration.none)),
              ],
            ],
          ]),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final dx = _dx ?? widget.inset;
    if (dx != 0) pill = Transform.translate(offset: Offset(-dx, 0), child: pill);
    return Align(alignment: Alignment.centerLeft, widthFactor: 1, child: pill);
  }
}

/// AppBar 대신 쓰는 투명 머리 (알약 + 오른쪽 단추들)
PreferredSizeWidget pillBar(String title, {List<Widget> actions = const []}) => PreferredSize(
      preferredSize: const Size.fromHeight(50),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 50,
          child: Row(children: [PillHead(title), const Spacer(), ...actions, const SizedBox(width: 6)]),
        ),
      ),
    );

/// 12-11 대표님: 되돌아가기 화살표가 제일 중요 — 머리 2배, 꼬리 3배 긴 창 모양
class _SpearArrow extends CustomPainter {
  const _SpearArrow();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final m = s.height / 2;
    c.drawLine(Offset(1.5, m), Offset(s.width - 1, m), p); // 꼬리
    c.drawPath(Path()
      ..moveTo(9.5, 1.5)
      ..lineTo(1.5, m)
      ..lineTo(9.5, s.height - 1.5), p); // 머리
  }
  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}
