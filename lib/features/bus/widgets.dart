// 단지 앞 버스 — 화면 부품 (대표님 시안 11-24) (이 폴더는 단지 앞 버스 담당 방만 고침)
import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/remote.dart';
import '../../core/back_nav.dart';

const kBusBlue2 = Color(0xFF1E944F);
const kBusTint = Color(0xFFF1FCF6);
const kBusGrad = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF42C378), kBusBlue2]);

/// 그림 머리 (하늘빛 바탕 + 오른쪽 정류장 그림). 뒤로 가기 · 아이콘 · 제목 · 오른쪽 버튼
class BusHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final List<Widget> actions;
  final bool art;
  final double alignW; // 아래 내용 폭 — 단추 왼쪽을 내용 카드 왼쪽 선에 맞춤 (대표님 12-11)
  const BusHeader({super.key, required this.title, this.trailing, this.actions = const [], this.art = true, this.alignW = 720});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      height: top + (art ? (trailing != null ? 136 : 104) : 64),
      decoration: const BoxDecoration(
        color: Colors.white, // 12-01: 녹색 바탕 빼고 흰색
      ),
      child: Stack(children: [
        // 홈 카드와 같은 그림을 아주 옅게 (대표님 12-01) — 글자 쪽은 하얗게 풀고 글자는 진하게
        if (art) Positioned.fill(child: IgnorePointer(child: Opacity(opacity: 0.78, child: artImage('assets/art/bus_bg.jpg', fit: BoxFit.cover, alignment: Alignment.bottomRight)))), // 12-01: 입체 애니메이션풍 정류장 그림
        if (art)
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xF2FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)], stops: [0, 0.32, 0.55]))),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: top + 6,
          child: Row(children: [
            PillHead(title),
            const Spacer(),
            ...actions,
            if (trailing != null && !art) ...[trailing!, const SizedBox(width: 12)],
          ]),
        ),
        // 사진 머리띠일 때: 단추는 제목 밑 왼쪽 (대표님 11-24 — 오른쪽은 사진과 겹쳐 자리가 어색)
        // 12-11 대표님: 단추 왼쪽 = 아래 정류장 카드 왼쪽 선
        if (trailing != null && art)
          Positioned(
            left: ((MediaQuery.sizeOf(context).width - alignW) / 2).clamp(0.0, double.infinity) + kPad,
            top: top + 60,
            child: trailing!,
          ),
      ]),
    );
  }
}

/// 흰 알약 버튼 (지도 · 전체 노선 보기 · 내 정류장으로)
class BusPillBtn extends StatelessWidget {
  final String text;
  final IconData icon;
  final VoidCallback onTap;
  final Color iconColor;
  final bool glass; // 사진 위: 반투명 흰 유리 단추
  const BusPillBtn(this.text, this.icon, this.onTap, {super.key, this.iconColor = kInk, this.glass = false});
  @override
  Widget build(BuildContext context) => glass
      ? HeadBtn(text, icon: icon, onTap: onTap) // 12-11 대표님: 모든 화면 머리 단추는 공용 HeadBtn 하나
      : Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11), border: Border.all(color: kCardLine), boxShadow: kShadow), // 12-20: 바탕 없으면 그림자가 비쳐 때 탄 듯
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 6),
              Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
            ]),
          ),
        ),
      );
}

/// 파란 노선 번호 칸 (버스 아이콘 · 큰 번호 · 종류 테두리 알약)
class RouteBadge extends StatelessWidget {
  final String no, type;
  final bool vertical; // 세로(노선 화면) / 가로(도착 카드)
  final double width;
  final BorderRadius radius;
  const RouteBadge({super.key, required this.no, required this.type, this.vertical = false, this.width = 140, this.radius = const BorderRadius.all(Radius.circular(6))});

  @override
  Widget build(BuildContext context) {
    final big = no.length <= 4;
    final num = Text(no,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: vertical ? (big ? 34 : 26) : (big ? 26 : 20), fontWeight: FontWeight.w800, letterSpacing: -1, color: Colors.white, height: 1.05));
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white.withValues(alpha: 0.85))),
      child: Text(type, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white, height: 1.3)),
    );
    return Container(
      width: width,
      padding: EdgeInsets.symmetric(horizontal: vertical ? 10 : 12, vertical: vertical ? 16 : 12),
      decoration: BoxDecoration(gradient: kBusGrad, borderRadius: radius),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.directions_bus_outlined, size: 28, color: Colors.white),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: num),
              const SizedBox(height: 6),
              pill,
            ])
          : Row(children: [
              const Icon(Icons.directions_bus_outlined, size: 30, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: num),
                  const SizedBox(height: 5),
                  pill,
                ]),
              ),
            ]),
    );
  }
}

/// 가는 세로 구분선
Widget busVLine({double h = 26}) => Container(width: 1, height: h, color: kLine);

/// 「｜」 구분 글줄
class BusDotLine extends StatelessWidget {
  final List<InlineSpan> parts;
  final double size;
  const BusDotLine(this.parts, {super.key, this.size = 13});
  @override
  Widget build(BuildContext context) {
    final out = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) out.add(const TextSpan(text: '   |   ', style: TextStyle(color: Color(0xFFC9CED8))));
      out.add(parts[i]);
    }
    return Text.rich(TextSpan(children: out), style: TextStyle(fontSize: size, color: kSub, height: 1.35));
  }
}

// 정류장 번호 꼬리표 — 12-15 대표님: 글자 줄 속에 묻혀 표가 안 나서, 바탕색 없이 둥근 사각 테두리만
class StopNoTag extends StatelessWidget {
  final String no;
  final double size;
  const StopNoTag(this.no, {super.key, this.size = 11.5});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFB9C0CB), width: 1)),
        child: Text(no, style: TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w600, color: const Color(0xFF4A5260), letterSpacing: 0)),
      );
}

/// 글자 줄 속에 넣을 때
InlineSpan stopNoSpan(String no, {double size = 11.5}) =>
    WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopNoTag(no, size: size));

// 노선 번호 버스 모양 꼬리표 — 홈 카드와 같은 모양 (12-11: 흰 바탕 + 1px 종류 색 선, 바퀴 없이 앞 유리 선 하나)
// 12-15 대표님: 상세 화면도 같은 버스 모양, 크기는 글자와 상관없이 늘 같게 — 긴 번호는 글자를 줄여 안에 맞춤
class BusNoBadge extends StatelessWidget {
  final String no;
  final Color col;
  final double scale;
  const BusNoBadge(this.no, this.col, {super.key, this.scale = 1});
  @override
  Widget build(BuildContext context) {
    final k = scale;
    return SizedBox(
      width: 54 * k, // 12-19 수정 지시서 2-2: 네 자리(4402)도 앞 유리 선에 닿지 않게 폭을 늘림
      height: 21 * k,
      child: Stack(children: [
        Positioned.fill(
          child: Container(
            alignment: Alignment.center,
            padding: EdgeInsets.only(left: 4 * k, right: 12 * k), // 오른쪽 앞 유리(8) + 여백 4 — 왼쪽 여백과 같게
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: col, width: 1),
              borderRadius: BorderRadius.only(topLeft: Radius.circular(4 * k), bottomLeft: Radius.circular(4 * k), topRight: Radius.circular(8 * k), bottomRight: Radius.circular(4 * k)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(no, maxLines: 1, style: TextStyle(fontSize: 11.5 * k, fontWeight: FontWeight.w800, color: col, letterSpacing: -0.3, height: 1.1)),
            ),
          ),
        ),
        // 앞 유리: 위 테두리에서 내려오는 세로선 + 가로선 (위쪽 절반만)
        Positioned(right: 0, top: 0, width: 8 * k, height: 11 * k, child: DecoratedBox(decoration: BoxDecoration(border: Border(left: BorderSide(color: col), bottom: BorderSide(color: col))))),
      ]),
    );
  }
}

// 자동 새로고침 진행 막대 — 12-15 대표님: 「몇 초 전 갱신 · 몇 초 뒤 새로고침」 글자가 바뀌며 복잡 →
// 칸이 왼쪽부터 착착 하나씩 차오르다 다 차면 새로 불러옴 (글자 없이 그림으로)
class RefreshTicks extends StatelessWidget {
  final int ago, total; // 지난 초 · 한 바퀴 초
  final bool busy;
  final int n; // (예전 칸 수 — 이제 안 씀, 부르는 곳 그대로 두려고 남김)
  final double h;
  const RefreshTicks({super.key, required this.ago, required this.total, this.busy = false, this.n = 10, this.h = 6});
  @override
  Widget build(BuildContext context) {
    // 12-17 대표님 「점선 칸 막대가 너무 눈에 띄고 답답」: 칸 10개 → 아주 가는 한 줄이 조용히 차오름 (옅은 녹색)
    final f = busy ? 1.0 : (total <= 0 ? 0.0 : (ago / total).clamp(0.0, 1.0));
    final th = h > 3 ? 2.0 : h;
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(th),
        child: Container(
          height: th,
          color: const Color(0xFFEEF1EF),
          alignment: Alignment.centerLeft,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 900),
            curve: Curves.linear,
            widthFactor: f,
            child: Container(color: kBlue.withValues(alpha: busy ? 0.18 : 0.38)),
          ),
        ),
      ),
    );
  }
}

// 노선 종류 색 (광역 빨강 · 간선 파랑 · 지선·마을 초록) — 12-11 홈 카드와 같은 색 (선·글자에만 씀)
Color busTypeColor(String t) {
  if (t.contains('광역') || t.contains('급행') || t.contains('좌석')) return const Color(0xFFD9474B);
  if (t.contains('지선') || t.contains('마을')) return const Color(0xFF1E944F);
  return const Color(0xFF2F6FD6);
}

// 움직이는 버스 둘레로 원이 퍼져 나가는 효과 (대표님 11-25: 달리는 느낌)
class BusPulse extends StatefulWidget {
  final Widget child;
  final double size; // 안쪽 그림 크기
  final Color color;
  const BusPulse({super.key, required this.child, this.size = 22, this.color = kBlue});
  @override
  State<BusPulse> createState() => _BusPulseState();
}

class _BusPulseState extends State<BusPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, child) {
          Widget ring(double t) {
            final v = Curves.easeOut.transform(t % 1);
            return Opacity(
              opacity: (1 - v) * 0.55,
              child: Container(
                width: widget.size * (1 + v * 0.9),
                height: widget.size * (1 + v * 0.9),
                decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(widget.size * 0.4 * (1 + v * 0.9))),
              ),
            );
          }

          return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [ring(_a.value), ring(_a.value + 0.5), child!]);
        },
        child: widget.child,
      );
}

// ───────────────────────────────────────────────────────────────
// 정부 서버 사정 안내 (12-13 대표님): 버스가 그냥 로딩처럼 멈춰 있으면 제일 답답함 —
// 늦어지면 공지처럼 작게 딱 띄워 「니즈콕 문제가 아니라 정부 서버 사정」임을 바로 알게.
// 글자는 아주 작게, 줄 사이는 붙여서 화면이 정신없지 않게.
const kBusSlowTitle = '정부 버스 정보 서버 응답이 늦어요';
const kBusSlowSub = '니즈콕 오류가 아니에요. 국토교통부 서버에서 들어오는 대로 바로 보여 드려요.';

class BusGovNote extends StatelessWidget {
  final String title;
  final String? sub;
  final EdgeInsets margin;
  const BusGovNote(this.title, {this.sub, this.margin = const EdgeInsets.fromLTRB(14, 8, 14, 8), super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kLine)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.campaign_outlined, size: 13, color: kSub)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kInk, height: 1.2, letterSpacing: -0.2)),
              if (sub != null && sub!.isNotEmpty) Text(sub!, style: const TextStyle(fontSize: 10, color: kSub, height: 1.2, letterSpacing: -0.2)),
            ]),
          ),
        ]),
      );
}

/// 불러오는 중이 [after] 넘게 이어지면 위에 안내를 띄움 (불러오는 화면은 그대로 둠)
class BusSlow extends StatefulWidget {
  final Widget child;
  final Duration after;
  const BusSlow({required this.child, this.after = const Duration(seconds: 3), super.key});
  @override
  State<BusSlow> createState() => _BusSlowState();
}

class _BusSlowState extends State<BusSlow> {
  Timer? _t;
  var slow = false;
  @override
  void initState() {
    super.initState();
    if (widget.after == Duration.zero) {
      slow = true;
    } else {
      _t = Timer(widget.after, () {
        if (mounted) setState(() => slow = true);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        if (slow) const BusGovNote(kBusSlowTitle, sub: kBusSlowSub),
        widget.child,
      ]);
}

/// 정류장 표지판 — 세로로 긴 버스 정류장 팻말 (12-15 대표님: 위치 핀보다 「정류장」이 바로 전달되게, 자리 아끼게 세로형)
/// 위: 둥근 네모 팻말 안에 흰 버스 · 아래: 기둥 + 받침
class BusStopSign extends StatelessWidget {
  final double height;
  final Color color;
  const BusStopSign({super.key, this.height = 24, this.color = kBlue});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: height * 0.5, height: height, child: CustomPaint(painter: _StopSignPainter(color)));
}

class _StopSignPainter extends CustomPainter {
  final Color color;
  _StopSignPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = color..isAntiAlias = true;
    final line = Paint()
      ..color = color
      ..strokeWidth = (w * 0.13).clamp(1.2, 2.2)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    // 팻말 (위쪽 58%)
    final sign = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h * 0.58), Radius.circular(w * 0.22));
    canvas.drawRRect(sign, fill);
    // 팻말 안 흰 버스 (앞모습)
    final white = Paint()..color = Colors.white..isAntiAlias = true;
    final bx = w * 0.22, by = h * 0.11, bw = w * 0.56, bh = h * 0.34;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), Radius.circular(bw * 0.22)), white);
    // 앞 유리 (팻말 색으로 비움)
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx + bw * 0.16, by + bh * 0.16, bw * 0.68, bh * 0.36), Radius.circular(bw * 0.08)), fill);
    // 전조등 두 점
    final r = bw * 0.08;
    canvas.drawCircle(Offset(bx + bw * 0.27, by + bh * 0.76), r, fill);
    canvas.drawCircle(Offset(bx + bw * 0.73, by + bh * 0.76), r, fill);
    // 기둥 + 받침
    final cx = w / 2;
    canvas.drawLine(Offset(cx, h * 0.58), Offset(cx, h - line.strokeWidth / 2), line);
    canvas.drawLine(Offset(cx - w * 0.28, h - line.strokeWidth / 2), Offset(cx + w * 0.28, h - line.strokeWidth / 2), line);
  }

  @override
  bool shouldRepaint(_StopSignPainter o) => o.color != color;
}
