// 머리 그림 접기 · 지도 위로 올라오는 정보 창 (12-10 대표님)
// 「지도 화면에서 위 배경 그림이 자리를 차지하고 앉아 있다 — 지도를 올리면 그 위로 올라가고,
//   지도 밑 정보를 올리면 지도 위로 올라와야지 밑으로 들어가면 안 된다」
//
// CollapseHead: 머리(그림 띠)를 본문을 위로 끄는 순간 얇은 제목 줄로 접는다.
//   - 본문(목록·지도)에서 손가락을 위로 끌면 접힘, 목록 맨 위에서 아래로 당기면 다시 펼침
//   - 접힌 머리 줄을 아래로 끌거나 눌러도 펼침
// MapSheet: 지도 위에 정보 창을 올린다. 창을 끌어 올리면 지도를 덮으며 올라오고(지도 밑으로 숨지 않음),
//   창 안 목록을 올려도 먼저 창이 올라온다. 지도는 창 위로 보이는 만큼만 차지해서 지도 단추가 가려지지 않는다.
import 'package:flutter/material.dart';

class CollapseHead extends StatefulWidget {
  final Widget header; // 높이 fullH 인 머리 (제목 줄은 맨 위 slimH 안에 있어야 함)
  final double fullH, slimH;
  final Widget body;
  final Widget? slimAction; // 접혔을 때 제목 줄 오른쪽에 보일 단추 (그림 띠 아래쪽에 있던 「지도로 보기」 등이 접히며 가려지므로)
  const CollapseHead({super.key, required this.header, required this.fullH, required this.slimH, required this.body, this.slimAction});

  @override
  State<CollapseHead> createState() => _CollapseHeadState();
}

class _CollapseHeadState extends State<CollapseHead> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 240)); // 0 펼침 · 1 접힘
  double? _downY;
  bool _fired = false;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _collapse() {
    if (_t.value < 1 && _t.status != AnimationStatus.forward) _t.animateTo(1, curve: Curves.easeOutCubic);
  }

  void _expand() {
    if (_t.value > 0 && _t.status != AnimationStatus.reverse) _t.animateBack(0, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final span = (widget.fullH - widget.slimH).clamp(1.0, 2000.0);
    return Column(children: [
      GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (d) => _t.value = (_t.value - d.delta.dy / span).clamp(0.0, 1.0),
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          (v > 300 || (v.abs() <= 300 && _t.value < 0.5)) ? _expand() : _collapse();
        },
        child: AnimatedBuilder(
          animation: _t,
          builder: (_, child) {
            final t = Curves.easeOut.transform(_t.value);
            final h = widget.fullH - span * t;
            return SizedBox(
              height: h,
              child: Stack(children: [
                ClipRect(
                  child: OverflowBox(alignment: Alignment.topCenter, minHeight: widget.fullH, maxHeight: widget.fullH, child: child),
                ),
                if (widget.slimAction != null && t > 0.5)
                  Positioned(
                    right: 12,
                    top: MediaQuery.paddingOf(context).top + 6,
                    height: 48,
                    child: Opacity(opacity: ((t - 0.5) / 0.5).clamp(0.0, 1.0), child: Center(child: widget.slimAction!)),
                  ),
                // 접힌 상태: 아래 끝에 옅은 선 + 가운데 손잡이 (끌어 내리면 그림이 다시 나옴)
                if (t > 0.6)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: ((t - 0.6) / 0.4).clamp(0.0, 1.0),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 30, height: 3, decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(2))),
                          const SizedBox(height: 3),
                          Container(height: 1, color: const Color(0x14000000)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            );
          },
          child: widget.header,
        ),
      ),
      Expanded(
        child: Listener(
          onPointerDown: (e) {
            _downY = e.position.dy;
            _fired = false;
          },
          onPointerMove: (e) {
            final y0 = _downY;
            if (y0 == null || _fired) return;
            if (y0 - e.position.dy > 26) {
              _fired = true;
              _collapse(); // 본문을 위로 끌면 (목록을 올리거나 지도를 위로 밀면) 그림 띠를 접음
            }
          },
          onPointerUp: (_) => _downY = null,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.axis != Axis.vertical) return false;
              // 목록 맨 위에서 아래로 더 당기면 다시 펼침
              if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) _expand();
              if (n is ScrollUpdateNotification && n.dragDetails != null && n.metrics.pixels <= 0 && (n.scrollDelta ?? 0) < 0) _expand();
              return false;
            },
            child: widget.body,
          ),
        ),
      ),
    ]);
  }
}

/// 지도 + 위로 끌어 올리는 정보 창
class MapSheet extends StatefulWidget {
  final Widget map;
  final Widget Function(ScrollController sc) sheet; // 창 안 목록 — 꼭 sc 를 써야 함 (맨 앞에 MapSheet.handle 을 넣으면 손잡이)
  final double initial, min, max;
  final List<double> snaps;
  final Color color;
  const MapSheet({super.key, required this.map, required this.sheet, this.initial = 0.45, this.min = 0.16, this.max = 0.9, this.snaps = const [0.45, 0.7], this.color = const Color(0xFFF6F8F7)});

  static Widget handle([VoidCallback? onTap]) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 24,
          child: Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFC5CDD9), borderRadius: BorderRadius.circular(2)))),
        ),
      );

  @override
  State<MapSheet> createState() => _MapSheetState();
}

class _MapSheetState extends State<MapSheet> {
  late double ext = widget.initial;
  final ctl = DraggableScrollableController();

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final h = box.maxHeight;
        return Stack(children: [
          // 지도는 창 위로 보이는 만큼만 (지도 단추가 창에 가려지지 않게) — 창이 아주 높이 오르면 지도는 그 아래 그대로
          Positioned(left: 0, right: 0, top: 0, height: (h * (1 - ext) + 14).clamp(h * (1 - widget.max) + 14, h), child: widget.map),
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) {
              if ((n.extent - ext).abs() > 0.002) setState(() => ext = n.extent);
              return false;
            },
            child: DraggableScrollableSheet(
              controller: ctl,
              initialChildSize: widget.initial,
              minChildSize: widget.min,
              maxChildSize: widget.max,
              snap: true,
              snapSizes: [for (final s in widget.snaps) if (s > widget.min && s < widget.max) s],
              builder: (context, sc) => DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                  boxShadow: const [BoxShadow(color: Color(0x1F124F2B), blurRadius: 16)],
                ),
                child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(12)), child: widget.sheet(sc)),
              ),
            ),
          ),
        ]);
      });
}
