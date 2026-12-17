// 그림 머리 + 지도 + 정보가 한 번에 스크롤되는 화면 (12-10 대표님)
// 「처음엔 위 그림이 보이고, 스크롤하면 그림을 넘어 지도가 그 자리까지 올라가고, 정보도 지도 위로 올라오게.
//   그림 일부만 띠처럼 남겨 두면 없는 것보다 못하다」
// - 처음: 그림 머리 전체가 보임
// - 위로 스크롤: 그림 머리는 위로 넘어가고, 맨 위에는 흰 얇은 제목 줄(←·제목·단추)만 남음 (그림 조각을 남기지 않음)
// - 지도 아래 손잡이: 끌거나 눌러서 지도 높이 조절
// - 정보(목록)는 지도 아래에 이어져서, 올리면 지도를 밀고 위로 올라옴 (지도 밑으로 숨지 않음)
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'back_nav.dart';

/// 접혔을 때 남는 흰 제목 줄 (← · 아이콘 · 제목 · 오른쪽 단추)
class SlimBar extends StatelessWidget {
  final Widget? icon;
  final String title;
  final List<Widget> actions;
  const SlimBar({super.key, this.icon, required this.title, this.actions = const []});

  @override
  Widget build(BuildContext context) => Row(children: [
        PillHead(title),
        const Spacer(),
        ...actions,
        const SizedBox(width: 8),
      ]);
}

class ArtScrollPage extends StatefulWidget {
  final Widget header; // 높이 fullH 인 그림 머리
  final double fullH; // 상태줄 포함
  final Widget slimBar;
  final Widget? map; // 없으면 그림 머리 + 정보만
  final double mapFrac; // 처음 지도 높이 = (화면 - 그림 머리) × 이 비율
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double maxWidth;
  final EdgeInsets padding;
  final Color bg;
  // 12-17 대표님 「길찾기 칸 눌러도 안 됨」: 내용을 그림 머리 아래쪽에 겹쳐 올리는 만큼 (지도 없는 화면만).
  // 예전엔 화면마다 Transform 으로 올려서 보이는 자리와 누르는 자리가 어긋나 윗부분이 안 눌렸음 → 머리 칸을 줄이고 그림은 아래로 넘쳐 그리게
  final double overlap;
  const ArtScrollPage({
    super.key,
    required this.header,
    required this.fullH,
    required this.slimBar,
    this.map,
    this.mapFrac = 0.62,
    required this.children,
    this.onRefresh,
    this.maxWidth = 900,
    this.padding = const EdgeInsets.fromLTRB(kPad, 4, kPad, 30),
    this.bg = kBg,
    this.overlap = 0,
  });

  @override
  State<ArtScrollPage> createState() => _ArtScrollPageState();
}

class _ArtScrollPageState extends State<ArtScrollPage> {
  double? mh; // 지도 높이 (손잡이로 바꾼 값)
  int _onMap = 0; // 지도 위에 닿아 있는 손가락 수 (그동안 화면 스크롤 멈춤)
  final _a = ValueNotifier<double>(0); // 머리 줄 흰 바탕 진하기 (스크롤)
  final _sc = ScrollController();

  @override
  void dispose() {
    _a.dispose();
    _sc.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final slimH = top + 56;
    return LayoutBuilder(builder: (context, box) {
      final vh = box.maxHeight;
      // 넓은 화면에서도 가운데 maxWidth 안에 (글자는 왼쪽 정렬 그대로)
      Widget inner(Widget w, double pad) => Center(child: SizedBox(width: math.min(box.maxWidth - pad, widget.maxWidth), child: w));
      final base = ((vh - widget.fullH) * widget.mapFrac).clamp(220.0, 900.0);
      // 12-12 대표님: 「크게」 해도 손잡이와 그 밑 정보 한 줄은 화면 안에 남아 있어야 함
      // (손잡이가 화면 밖으로 내려가면 스크롤해서 찾아야 함 — 지도는 그 안에서 움직이니 화면을 벗어날 필요 없음)
      // 지도 위 여백 10 + 손잡이 24 + 아래 정보가 보이는 두께 76
      const keep = 10.0 + 24.0 + 76.0;
      final hiMax = (vh - slimH - keep).clamp(240.0, 2000.0);
      final mapTop = widget.fullH + 10; // 스크롤 맨 위에서 지도 칸이 시작하는 자리
      final h = (mh ?? base).clamp(160.0, hiMax);
      Widget view = CustomScrollView(
        controller: _sc,
        // 12-14 대표님: 설치 앱(네이버 지도)에서 지도가 손으로 안 움직이고 단추로만 됨 — 손가락이 지도 위에 있는 동안은 화면 스크롤을 멈춰 지도가 손동작을 다 받게
        physics: _onMap > 0 ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
        slivers: [
          // 12-15 대표님 화면: 그림 머리에 겹쳐 올린 칸(길찾기)이 그림 밑으로 깔림 — 스크롤 칸은 앞 칸이 위에 그려지므로,
          // 지도가 없는 화면은 그림 머리와 내용을 한 목록에 넣어 내용이 그림 위에 그려지게
          if (widget.map == null)
            SliverList(
              delegate: SliverChildListDelegate([
                SizedBox(
              height: widget.fullH + 10 - widget.overlap,
              child: widget.overlap > 0
                  ? OverflowBox(alignment: Alignment.topCenter, minHeight: widget.fullH, maxHeight: widget.fullH, child: PillHide(child: widget.header))
                  : ClipRect(child: OverflowBox(alignment: Alignment.topCenter, minHeight: widget.fullH, maxHeight: widget.fullH, child: PillHide(child: widget.header))),
            ),
                SizedBox(height: widget.padding.top),
                for (final c in widget.children) Padding(padding: EdgeInsets.only(left: widget.padding.left, right: widget.padding.right), child: inner(c, widget.padding.horizontal)),
                SizedBox(height: widget.padding.bottom),
              ]),
            ),
          if (widget.map != null)
            SliverToBoxAdapter(
            child: SizedBox(
              height: widget.fullH + 10,
              child: ClipRect(child: OverflowBox(alignment: Alignment.topCenter, minHeight: widget.fullH, maxHeight: widget.fullH, child: PillHide(child: widget.header))),
            ),
          ),
          if (widget.map != null)
            SliverToBoxAdapter(
              child: inner(Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 0),
                  child: Listener(
                    onPointerDown: (_) => setState(() => _onMap++),
                    onPointerUp: (_) => setState(() => _onMap = math.max(0, _onMap - 1)),
                    onPointerCancel: (_) => setState(() => _onMap = math.max(0, _onMap - 1)),
                    child: SizedBox(height: h, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: widget.map)),
                  ),
                ),
                // 지도 높이 손잡이 — 끌어서 조절, 누르면 크게 ↔ 기본
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => setState(() => mh = (h + d.delta.dy).clamp(160.0, hiMax)),
                  onTap: () {
                    final big = (h - hiMax).abs() >= 2;
                    setState(() => mh = big ? hiMax : base);
                    // 크게 할 때는 지도 윗줄을 제목 줄 바로 밑으로 올려 → 지도·손잡이·아래 정보 한 줄이 한 화면에
                    if (big && _sc.hasClients) {
                      final to = (mapTop - slimH).clamp(0.0, _sc.position.maxScrollExtent + hiMax);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_sc.hasClients) _sc.animateTo(to.clamp(0.0, _sc.position.maxScrollExtent), duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
                      });
                    }
                  },
                  child: SizedBox(
                    height: 24,
                    width: double.infinity,
                    child: Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFC5CDD9), borderRadius: BorderRadius.circular(2)))),
                  ),
                ),
              ]), 0),
            ),
          if (widget.map != null)
            SliverPadding(
            padding: widget.padding,
            sliver: SliverList(delegate: SliverChildListDelegate([for (final c in widget.children) inner(c, widget.padding.horizontal)])),
          ),
          // 정보가 짧아도 지도·정보를 끝까지 올려 볼 수 있게 아래 여유
          SliverToBoxAdapter(child: SizedBox(height: widget.map == null ? 0 : vh * 0.35)),
        ],
      );
      if (widget.onRefresh != null) view = RefreshIndicator(onRefresh: widget.onRefresh!, edgeOffset: MediaQuery.paddingOf(context).top + 56, child: view);
      return Stack(children: [
        Positioned.fill(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0 && n.metrics.axis == Axis.vertical) _a.value = (n.metrics.pixels / 24).clamp(0.0, 1.0);
              return false;
            },
            child: view,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: slimH,
          child: ValueListenableBuilder<double>(
            valueListenable: _a,
            builder: (_, v, child) => Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: v), // 12-12: 아래 선 없이
              ),
              padding: EdgeInsets.only(top: top + 6),
              alignment: Alignment.topLeft,
              child: child,
            ),
            child: widget.slimBar,
          ),
        ),
      ]);
    });
  }
}

/// 흰 바탕 고정 머리 줄 (12-11 화면 규칙) — 12-12 떠 있는 머리 줄로 바뀌어 지금은 안 씀
// ignore: unused_element
class _WhiteBar extends SliverPersistentHeaderDelegate {
  final double h, top;
  final Widget bar;
  _WhiteBar(this.h, this.top, this.bar);
  @override
  double get maxExtent => h;
  @override
  double get minExtent => h;
  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(
        color: Colors.white,
        padding: EdgeInsets.only(top: top + 6),
        alignment: Alignment.topLeft,
        child: bar,
      );
  @override
  bool shouldRebuild(_WhiteBar o) => o.bar != bar || o.h != h || o.top != top;
}

// ignore: unused_element
class _HeadDelegate extends SliverPersistentHeaderDelegate {
  final Widget header, slimBar;
  final double full, slim, top;
  final Color bg;
  _HeadDelegate(this.header, this.full, this.slim, this.top, this.slimBar, this.bg);

  @override
  double get maxExtent => full;
  @override
  double get minExtent => slim;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final t = (shrink / (full - slim).clamp(1.0, 9999.0)).clamp(0.0, 1.0);
    // 12-11 대표님(밤): 스크롤할 때 ← 알약이 위로 올라갔다가 다시 내려오지 말고 그 자리에 딱 고정
    // - 그림 머리는 위로 밀려 올라가지 않고 제자리에서 아래쪽부터 잘리며 흐려짐 (알약 자리가 안 움직임)
    // - 접힐 때 나오는 제목 줄의 알약은 그림 머리 알약과 같은 자리(상태줄 + 6)에, 그림이 흐려지기 전에 먼저 완전히 나타남
    //   → 두 알약이 반투명으로 겹쳐 깜빡이지 않음
    final fade = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
    final slimIn = ((t - 0.45) / 0.1).clamp(0.0, 1.0);
    return Stack(fit: StackFit.expand, children: [
      ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: full,
          maxHeight: full,
          child: IgnorePointer(ignoring: fade > 0.5, child: Opacity(opacity: 1 - fade, child: header)),
        ),
      ),
      if (slimIn > 0)
        Positioned.fill(
          child: IgnorePointer(
            ignoring: slimIn < 1,
            child: Opacity(
              opacity: slimIn,
              child: Container(
                // 흰 바탕 줄 없이 투명 — 알약·단추만 내용 위에 떠 있음 (알약은 흰 테두리로 구분)
                padding: EdgeInsets.only(top: top + 6),
                alignment: Alignment.topLeft,
                child: slimBar,
              ),
            ),
          ),
        ),
    ]);
  }

  @override
  bool shouldRebuild(_HeadDelegate o) => o.header != header || o.slimBar != slimBar || o.full != full || o.slim != slim;
}
