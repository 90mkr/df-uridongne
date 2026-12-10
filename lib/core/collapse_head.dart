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

/// 접혔을 때 남는 흰 제목 줄 (← · 아이콘 · 제목 · 오른쪽 단추)
class SlimBar extends StatelessWidget {
  final Widget? icon;
  final String title;
  final List<Widget> actions;
  const SlimBar({super.key, this.icon, required this.title, this.actions = const []});

  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, size: 24, color: kInk)),
        if (icon != null) ...[icon!, const SizedBox(width: 8)],
        Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: kInk))),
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
  });

  @override
  State<ArtScrollPage> createState() => _ArtScrollPageState();
}

class _ArtScrollPageState extends State<ArtScrollPage> {
  double? mh; // 지도 높이 (손잡이로 바꾼 값)


  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final slimH = top + 56;
    return LayoutBuilder(builder: (context, box) {
      final vh = box.maxHeight;
      // 넓은 화면에서도 가운데 maxWidth 안에 (글자는 왼쪽 정렬 그대로)
      Widget inner(Widget w, double pad) => Center(child: SizedBox(width: math.min(box.maxWidth - pad, widget.maxWidth), child: w));
      final base = ((vh - widget.fullH) * widget.mapFrac).clamp(220.0, 900.0);
      final hiMax = (vh - slimH - 70).clamp(240.0, 2000.0);
      final h = (mh ?? base).clamp(160.0, hiMax);
      Widget view = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
        slivers: [
          SliverPersistentHeader(pinned: true, delegate: _HeadDelegate(widget.header, widget.fullH, slimH, top, widget.slimBar, widget.bg)),
          if (widget.map != null)
            SliverToBoxAdapter(
              child: inner(Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 0), child: SizedBox(height: h, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: widget.map))),
                // 지도 높이 손잡이 — 끌어서 조절, 누르면 크게 ↔ 기본
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => setState(() => mh = (h + d.delta.dy).clamp(160.0, hiMax)),
                  onTap: () => setState(() => mh = (h - hiMax).abs() < 2 ? base : hiMax),
                  child: SizedBox(
                    height: 24,
                    width: double.infinity,
                    child: Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFC5CDD9), borderRadius: BorderRadius.circular(2)))),
                  ),
                ),
              ]), 0),
            ),
          SliverPadding(
            padding: widget.padding,
            sliver: SliverList(delegate: SliverChildListDelegate([for (final c in widget.children) inner(c, widget.padding.horizontal)])),
          ),
          // 정보가 짧아도 지도·정보를 끝까지 올려 볼 수 있게 아래 여유
          SliverToBoxAdapter(child: SizedBox(height: widget.map == null ? 0 : vh * 0.35)),
        ],
      );
      if (widget.onRefresh != null) view = RefreshIndicator(onRefresh: widget.onRefresh!, edgeOffset: widget.fullH, child: view);
      return view;
    });
  }
}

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
    // 그림은 위로 넘어가며 흐려지고, 다 넘어가면 흰 제목 줄만 남음 (그림 조각을 남기지 않음)
    final fade = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
    return Stack(fit: StackFit.expand, children: [
      ClipRect(
        child: OverflowBox(
          alignment: Alignment.bottomCenter,
          minHeight: full,
          maxHeight: full,
          child: IgnorePointer(ignoring: fade > 0.5, child: header),
        ),
      ),
      if (fade > 0)
        Positioned.fill(
          child: IgnorePointer(
            ignoring: fade < 0.5,
            child: Opacity(
              opacity: fade,
              child: Container(
                decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFEDEFF1)))),
                padding: EdgeInsets.only(top: top),
                alignment: Alignment.centerLeft,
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
