// 공용 부품 (본부 방만 고침): 단추·알약 표시·입력 칸·양식 화면·제목·카드 틀·안내
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'icons.dart';
import 'theme.dart';
import 'back_nav.dart';

Future<void> openUrl(String url, {bool inApp = false}) async {
  try {
    await launchUrl(Uri.parse(url), mode: inApp && !kIsWeb ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> callTel(String tel) async {
  final t = tel.replaceAll(RegExp(r'[^0-9+]'), '');
  if (t.isEmpty) return;
  try {
    await launchUrl(Uri.parse('tel:$t'));
  } catch (_) {}
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg, style: const TextStyle(fontSize: 13.5)), duration: const Duration(milliseconds: 1700)));
}

// 굵은 말 + 가는 말 제목 (예: 「동네」 「전화번호부」)
/// 아이콘 판 카드의 제목 — 앞 아이콘 없이 글만 연한 테두리 땅콩(알약)으로 (12-01 대표님: 아래 입체 아이콘과 겹쳐 정신없음)
class PillTitle extends StatelessWidget {
  final String bold, thin;
  const PillTitle(this.bold, [this.thin = '']) : super();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(13, 5, 13, 5),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(40), border: Border.all(color: kCardLine)),
        child: MixTitle(bold, thin, size: 14),
      );
}

class MixTitle extends StatelessWidget {
  final String bold, thin;
  final double size;
  final Color color;
  const MixTitle(this.bold, this.thin, {super.key, this.size = 15, this.color = kInk});
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w800)),
          if (thin.isNotEmpty) TextSpan(text: ' $thin', style: const TextStyle(fontWeight: FontWeight.w300)),
        ]),
        style: TextStyle(fontSize: size, letterSpacing: -0.4, color: color, height: 1.25),
      );
}

// 카드 틀: 기능이 단지 홈에 붙이는 카드는 모두 이 틀 안에 내용만 넣는다
// 아이콘 이름에 맞는 그림(assets/art)이 있으면 오른쪽 위에 깔고 바탕을 그 그림 색으로 옅게 물들인다 (시안 11-23)
const _art = <String, (String, Color)>{
  'bus': ('assets/art/bus.png', Color(0xFFDCF7E7)),
  'pharm': ('assets/art/pharm.png', Color(0xFFDDF5F1)),
  'deals': ('assets/art/deals.png', Color(0xFFE9FAF0)),
};

class HomeCardBox extends StatelessWidget {
  final String icon;
  final String title;
  final Widget child;
  final String? foot;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const HomeCardBox({super.key, required this.icon, required this.title, required this.child, this.foot, this.onTap, this.padding = const EdgeInsets.all(14)});

  @override
  Widget build(BuildContext context) {
    final art = _art[icon];
    final deco = art == null
        ? homeCardBox()
        : BoxDecoration(
            gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Colors.white, Color.lerp(Colors.white, art.$2, 0.75)!]),
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: kLine, width: 1),
          );
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        LineIcon(icon, size: 24),
        const SizedBox(width: 7),
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.title)),
        const HomeMore(),
      ]),
      const SizedBox(height: 10),
      child,
      if (foot != null) ...[
        const SizedBox(height: 8),
        Text(foot!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
      ],
    ]);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: onTap,
        child: Ink(
          decoration: deco,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(kRadius),
            child: Stack(children: [
              if (art != null)
                Positioned(
                  right: 0,
                  top: 0,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => const LinearGradient(colors: [Color(0x00000000), Color(0x99000000), Color(0xFF000000)], stops: [0, 0.5, 1]).createShader(r),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF000000), Color(0x00000000)], stops: [0.55, 1]).createShader(r),
                      child: Image.asset(art.$1, height: icon == 'deals' ? 64 : 40, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                    ),
                  ),
                ),
              Padding(padding: padding, child: body),
            ]),
          ),
        ),
      ),
    );
  }
}

// 아직 만들지 않은 기능 카드에 들어가는 안내
class ComingSoon extends StatelessWidget {
  final String text;
  const ComingSoon([this.text = '준비하고 있어요', Key? key]) : super(key: key);
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 12, color: kMute, height: 1.35));
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;
  const Pill(this.text, {super.key, this.color = kSub, this.bg = const Color(0xFFF1F3F6)});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color, height: 1.2)),
      );
}

class Btn extends StatelessWidget {
  final String text;
  final String? icon;
  final VoidCallback? onTap;
  final bool primary;
  final double h;
  const Btn(this.text, {super.key, this.icon, this.onTap, this.primary = false, this.h = 46});

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.white : kInk;
    return Material(
      color: primary ? kBlue : Colors.white,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          height: h,
          decoration: primary ? null : BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFD5D9E0))),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              LineIcon(icon!, size: 19, line: fg, fill: primary ? Colors.white.withValues(alpha: 0.25) : kSoft),
              const SizedBox(width: 6),
            ],
            Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
          ]),
        ),
      ),
    );
  }
}

// 기능 상세 화면의 기본 틀 (위 제목 줄 + 흰 바탕 + 가운데 정렬 최대 폭)
class DetailPage extends StatelessWidget {
  final String title;
  final String? icon;
  final List<Widget> actions;
  final Widget body;
  final bool white;
  final bool overlay; // 12-12 대표님: 머리띠를 투명하게 — 알약·단추가 내용(지도) 위에 떠 있게
  const DetailPage({super.key, required this.title, this.icon, this.actions = const [], required this.body, this.white = true, this.overlay = false});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: white ? Colors.white : kBg,
        extendBodyBehindAppBar: overlay,
        appBar: AppBar(
          backgroundColor: overlay ? Colors.transparent : null,
          surfaceTintColor: overlay ? Colors.transparent : null,
          shadowColor: overlay ? Colors.transparent : null,
          elevation: overlay ? 0 : null,
          scrolledUnderElevation: 0, // 내려도 그림자·선 없이
          automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead(title),
          actions: [...actions, const SizedBox(width: 6)],
          // 12-12 대표님: 머리 줄 아래 선 지움
        ),
        body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: body)),
      );
}

// ---- 입력 양식 ----
class FormPage extends StatelessWidget {
  final String title, lead;
  final List<Widget> children;
  final String button;
  final bool sending;
  final VoidCallback onSend;
  const FormPage({super.key, required this.title, required this.lead, required this.children, required this.button, required this.sending, required this.onSend});

  @override
  Widget build(BuildContext context) => DetailPage(
        title: title,
        body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 30), children: [
          Text(lead, style: const TextStyle(fontSize: 13.5, color: kSub, height: 1.45)),
          const SizedBox(height: 18),
          ...children,
          const SizedBox(height: 22),
          Btn(sending ? '보내는 중…' : button, primary: true, onTap: sending ? null : onSend),
          const SizedBox(height: 10),
          const Text('보내 주신 내용은 디자인필 담당자가 확인한 뒤 반영해요.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: kMute)),
        ]),
      );
}

class Field extends StatelessWidget {
  final String label;
  final TextEditingController ctl;
  final String hint;
  final int lines;
  final int max;
  final TextInputType? type;
  final bool need;
  final bool secret;
  const Field(this.label, this.ctl, {super.key, this.hint = '', this.lines = 1, this.max = 60, this.type, this.need = false, this.secret = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (label.isNotEmpty) ...[
            Text.rich(TextSpan(children: [
              TextSpan(text: label),
              if (need) const TextSpan(text: ' *', style: TextStyle(color: kBlue)),
            ]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
          ],
          TextField(
            controller: ctl,
            maxLines: secret ? 1 : lines,
            minLines: secret ? 1 : lines,
            maxLength: max,
            obscureText: secret,
            keyboardType: type,
            style: const TextStyle(fontSize: 14.5),
            decoration: inputDeco(hint),
          ),
        ]),
      );
}

InputDecoration inputDeco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: kMute, fontSize: 14),
      counterText: '',
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kLine)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kLine)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kBlue)),
    );

// 고르기 칩 (네모에 가까운 둥근 칸)
class ChoiceChipBox extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  const ChoiceChipBox(this.text, {super.key, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            color: on ? const Color(0xFFF1FCF6) : Colors.white,
            border: Border.all(color: on ? kBlue : kLine),
          ),
          child: Text(text, style: TextStyle(fontSize: 13, color: on ? kBlue : kInk, fontWeight: FontWeight.w500)),
        ),
      );
}

// 아래 창 손잡이 — 끌어 내려도 닫히고, 한 번 누르면 바로 닫힘 (12-12 대표님: 누르면 한 방에 내려가는 게 편함)
class SheetGrip extends StatelessWidget {
  const SheetGrip({super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).maybePop(),
        child: SizedBox(
          height: 24,
          width: double.infinity,
          child: Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFC5CDD9), borderRadius: BorderRadius.circular(2)))),
        ),
      );
}

// 아래 창(직접 만든 것)도 같은 손잡이 — 끌어도 닫히고 누르면 바로 닫힘
Future<T?> showGripSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  Color? backgroundColor,
  ShapeBorder? shape,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      backgroundColor: backgroundColor,
      shape: shape,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetGrip(),
        Flexible(child: builder(ctx)),
      ]),
    );

// 아래에서 올라오는 창의 공통 틀
Future<T?> showSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.12),
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: MediaQuery.of(ctx).size.height * 0.85),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(9))),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetGrip(),
            Flexible(child: builder(ctx)),
          ]),
        ),
      ),
    );


// 단지 홈 본문 한 줄 카드 (「내 차 어디 댔지」·「충전소 찾기」·「제일 싼 주유소」 같은 모양)
// 왼쪽 아이콘 · 굵은+얇은 제목 · 작은 설명 · 오른쪽(단추나 큰 숫자)
class MainRowCard extends StatelessWidget {
  final String icon, bold, thin, sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final int subLines;
  const MainRowCard({super.key, required this.icon, required this.bold, required this.thin, this.sub = '', this.trailing, this.onTap, this.subLines = 2});

  @override
  Widget build(BuildContext context) => homeShadowWrap(Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Ink(
            decoration: homeCardBox(shadow: false),
            padding: EdgeInsets.fromLTRB(14, 13, HomeCardScope.of(context) != null ? kMoreInset : 12, 13), // 12-20: 홈에선 ⋮ 자리만큼 끝 여백을 줄임
            child: Row(children: [
              LineIcon(icon, size: 34),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  // 12-20: 좁은 폰에서 ⋮ 자리만큼 줄어도 제목이 두 줄로 꺾이지 않게 살짝 줄여 한 줄
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MixTitle(bold, thin, size: 15)),
                  if (sub.isNotEmpty) ...[const SizedBox(height: 3), Text(sub, style: T.tiny, maxLines: subLines, overflow: TextOverflow.ellipsis)],
                ]),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              const HomeMore(),
            ]),
          ),
        ),
      ));
}

// 오른쪽 큰 값 (예: 「1,598원」 + 「휘발유」)
class MainValue extends StatelessWidget {
  final String value, label;
  const MainValue(this.value, this.label, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.5, height: 1.15)),
        if (label.isNotEmpty) Text(label, style: T.tiny),
      ]);
}

// 12-01 대표님 1안: 버스·지하철 홈 카드 공통 틀 — 흰 카드 + 아주 연한 머리 + 입체 아이콘이 카드 위로 톡 튀어나옴
// (진한 머리띠는 아래 아이콘들에 밀리고 색이 넓어 걷어 냄. 색은 첫 도착 같은 한 곳에만)
class TransitCard extends StatelessWidget {
  final String icon, bold, thin, sub, action;
  final IconData subIcon;
  final Color tint;
  final VoidCallback onTap;
  final Widget body;
  final Widget? actionWidget;
  const TransitCard({
    super.key,
    required this.icon,
    required this.bold,
    required this.thin,
    required this.sub,
    required this.action,
    required this.onTap,
    required this.body,
    this.subIcon = Icons.place_rounded,
    this.tint = const Color(0xFFF1F8F4),
    this.actionWidget,
  });
  // 아래 내용이 없으면(SizedBox.shrink) 머리줄만 — 머리 아래 모서리도 둥글게, 아래 여백 없음 (12-02)
  bool get _onlyHead => body is SizedBox && (body as SizedBox).height == 0;
  @override
  // 12-11 대표님: 입체 아이콘이 카드 윗선 밖으로 걸쳐 있던 것을 머리줄 상자 안으로
  Widget build(BuildContext context) => homeShadowWrap(Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(kRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    height: 64,
                    margin: const EdgeInsets.all(1),
                    decoration: BoxDecoration(color: tint, borderRadius: _onlyHead ? BorderRadius.circular(kRadius - 1) : const BorderRadius.vertical(top: Radius.circular(kRadius - 1))),
                    padding: EdgeInsets.fromLTRB(10, 0, HomeCardScope.of(context) != null ? kMoreInset - 1 : 12, 0), // 12-20: 홈에선 ⋮ 자리만큼 끝 여백을 줄임
                    child: Row(children: [
                      IgnorePointer(child: LineIcon(icon, size: 48)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MixTitle(bold, thin, size: 17)),
                          const SizedBox(height: 2),
                          // 12-19 수정 지시서 2-1: 정류장 방향(후문·건너편)·호선·거리가 잘리면 뜻이 달라짐 → 두 줄까지
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(subIcon, size: 13, color: kSub),
                            const SizedBox(width: 2),
                            Flexible(child: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.25))),
                          ]),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      actionWidget ??
                          Container(
                            padding: const EdgeInsets.fromLTRB(11, 6, 5, 6),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(action, style: const TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w800)),
                              const Icon(Icons.chevron_right_rounded, color: kBlue, size: 18),
                            ]),
                          ),
                      const HomeMore(),
                    ]),
                  ),
                  if (!_onlyHead) Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 4), child: body),
                ]),
              ),
            ),
          ));
}

/// 12-11 대표님(밤): 「지도 보기」 단추가 방마다 제각각 — 머리 줄·그림 위에 놓는 단추는 모두 이것 하나로
/// 땅콩(알약) 모양 · 반투명 흰 바탕 · 녹색 1px 테두리 · 녹색 아이콘 + 진한 글자 (단지 앞 버스 「정류장 위치 보기」 기준)
class HeadBtn extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Widget? iconWidget; // 그림 아이콘을 쓸 때 (예: 내 차)
  final VoidCallback onTap;
  const HeadBtn(this.text, {super.key, this.icon, this.iconWidget, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xF2FFFFFF),
        shape: const StadiumBorder(side: BorderSide(color: kBlue)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 7, 17, 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (iconWidget != null) SizedBox(width: 18, height: 18, child: iconWidget) else if (icon != null) Icon(icon, size: 16, color: kBlue),
              if (iconWidget != null || icon != null) const SizedBox(width: 6),
              Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.2)),
            ]),
          ),
        ),
      );
}

/// 지도 ↔ 목록 바꾸기 단추 — 모든 화면 같은 글·같은 아이콘 (지도로 보기 / 목록으로 보기)
class MapToggleBtn extends StatelessWidget {
  final bool onMap; // 지금 지도를 보고 있나
  final VoidCallback onTap;
  final String mapText, listText;
  const MapToggleBtn({super.key, required this.onMap, required this.onTap, this.mapText = '지도로 보기', this.listText = '목록으로 보기'});
  @override
  Widget build(BuildContext context) => HeadBtn(onMap ? listText : mapText, icon: onMap ? Icons.view_list_outlined : Icons.map_outlined, onTap: onTap);
}

/// 12-11 화면 규칙: 흰 바탕 머리 줄 (← 알약 + 오른쪽 단추) — 그림 뒤에 깔지 않고 화면 맨 위에 고정해 쓰는 것
class WhiteHead extends StatelessWidget {
  final String? title;
  final List<Widget> actions;
  final String? count;
  final bool clear; // 12-12: 처음엔 투명 (FloatHeadPage 가 스크롤하면 흰 바탕을 깔아 줌)
  const WhiteHead(this.title, {super.key, this.actions = const [], this.count, this.clear = false});
  @override
  Widget build(BuildContext context) => Container(
        color: clear ? null : Colors.white,
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 6, bottom: 6),
        child: Row(children: [
          PillHead(title, count: count),
          const Spacer(),
          for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 6), a],
          const SizedBox(width: kPad - 8),
        ]),
      );
}

/// 12-11 화면 규칙: 그림이 뒤에 깔린 화면용 — 아래 목록을 올린 만큼 그림도 같이 올라감 (제자리에 깔려 겹치지 않게)
class ScrollArtStack extends StatefulWidget {
  final Widget art;
  final double height;
  final Widget child; // 세로 스크롤 목록
  const ScrollArtStack({super.key, required this.art, required this.height, required this.child});
  @override
  State<ScrollArtStack> createState() => _ScrollArtStackState();
}

class _ScrollArtStackState extends State<ScrollArtStack> {
  final _y = ValueNotifier<double>(0);
  @override
  void dispose() {
    _y.dispose();
    super.dispose();
  }

  @override
  // 12-12 대표님 화면: 올라간 그림이 위 흰 제목 줄을 덮지 않게 이 칸 안에서 잘라 냄
  Widget build(BuildContext context) => ClipRect(child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: widget.height,
          child: ValueListenableBuilder<double>(
            valueListenable: _y,
            builder: (_, y, child) => Transform.translate(offset: Offset(0, -y), child: child),
            child: IgnorePointer(child: widget.art),
          ),
        ),
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0 && n.metrics.axis == Axis.vertical) _y.value = n.metrics.pixels < 0 ? 0 : n.metrics.pixels;
            return false;
          },
          child: widget.child,
        ),
      ]));
}


// 12-12 대표님 「어디가 어딘지 구분이」: 상자를 뺀 화면의 구간 나눔 — 화면 끝까지 닿는 옅은 회색 띠 8px
// (kPad 좌우 여백이 있는 목록 안에서 써도 양옆 끝까지 닿음)
class SectionBand extends StatelessWidget {
  final double gap;
  final bool paper; // 12-12 대표님 시험: 띠를 2배(16)로 넓히고 종이 두 장 사이처럼 위아래 끝에 옅은 그림자
  const SectionBand({super.key, this.gap = 22, this.paper = true}); // 12-12 대표님 good → 모든 화면 기본
  @override
  Widget build(BuildContext context) {
    final h = paper ? 16.0 : 8.0;
    // 12-12 고침: 목록 안에서 높이가 끝없이 늘어나 아래가 안 그려지던 것 → 높이 고정
    return Padding(
      padding: EdgeInsets.symmetric(vertical: gap),
      child: SizedBox(
        height: h,
        child: LayoutBuilder(
          builder: (_, box) => OverflowBox(
            maxWidth: box.maxWidth + 2 * kPad,
            minWidth: box.maxWidth + 2 * kPad,
            maxHeight: h,
            minHeight: h,
            child: paper
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        // 위: 윗장 밑으로 살짝 드리운 그림자 · 아래: 아랫장 가장자리 옅은 그늘
                        colors: [Color(0xFFE3E7EB), Color(0xFFF1F3F5), Color(0xFFF3F5F7), Color(0xFFF3F5F7), Color(0xFFECEFF2)],
                        stops: [0, 0.28, 0.45, 0.8, 1],
                      ),
                    ),
                  )
                : const ColoredBox(color: Color(0xFFF3F5F7)),
          ),
        ),
      ),
    );
  }
}


/// 머리 줄 높이 (상태 표시줄 + 알약 줄)
double floatHeadH(BuildContext c) => MediaQuery.paddingOf(c).top + 56;

/// 12-12 대표님: 지도 손잡이를 눌러 「크게」 해도 손잡이와 그 밑 정보 한 줄은 화면 안에 남아야 함
/// (손잡이가 화면 밖으로 내려가면 스크롤해서 다시 찾아야 함 — 지도는 그 안에서 움직이니 화면을 벗어날 필요 없음)
/// 크게 높이 = 화면 - 머리 줄 - 지도 위 여백 - 손잡이 - 아래 정보 두께(76)
double mapBigH(BuildContext c, {double handle = 26}) =>
    (MediaQuery.sizeOf(c).height - floatHeadH(c) - MediaQuery.paddingOf(c).bottom - 8 - handle - 76).clamp(240.0, 2000.0);

/// 크게 한 뒤 지도 윗줄을 머리 줄 바로 밑으로 올림 → 지도·손잡이·아래 한 줄이 한 화면에
void bringMapUp(GlobalKey mapKey, {double gap = 8}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final ctx = mapKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    final pos = Scrollable.maybeOf(ctx)?.position;
    final box = ctx.findRenderObject();
    if (pos == null || box is! RenderBox || !box.attached) return;
    final y = box.localToGlobal(Offset.zero).dy;
    final to = (pos.pixels + y - floatHeadH(ctx) - gap).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    pos.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
  });
}

/// 12-12 대표님 「해더 때문에 가려서 보기 싫은데 — 처음엔 투명이다가 스크롤하면 흰색 배경」
/// 머리 줄이 화면 위에 떠 있고, 맨 위에선 투명(그림이 뒤로 보임) → 내리면 흰 바탕이 깔림.
/// 안쪽 화면에는 MediaQuery 위 여백 = 머리 줄 높이로 알려 줌 (그림 칸이 그만큼 위로 늘어나 머리 뒤까지 채움)
class FloatHeadPage extends StatefulWidget {
  final String? title;
  final List<Widget> actions;
  final String? count;
  final Widget child;
  const FloatHeadPage({super.key, required this.title, this.actions = const [], this.count, required this.child});
  @override
  State<FloatHeadPage> createState() => _FloatHeadPageState();
}

class _FloatHeadPageState extends State<FloatHeadPage> {
  final _a = ValueNotifier<double>(0);
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final hh = floatHeadH(context);
    return Stack(children: [
      Positioned.fill(
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0 && n.metrics.axis == Axis.vertical) _a.value = (n.metrics.pixels / 24).clamp(0.0, 1.0);
            return false;
          },
          child: MediaQuery(data: mq.copyWith(padding: mq.padding.copyWith(top: hh)), child: widget.child),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: ValueListenableBuilder<double>(
          valueListenable: _a,
          builder: (_, v, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: v),
            ),
            child: child,
          ),
          child: WhiteHead(widget.title, actions: widget.actions, count: widget.count, clear: true),
        ),
      ),
    ]);
  }
}

/// 홈 카드 ⋮ 의 오른쪽 끝 자리 (카드 바깥선에서 안쪽으로) — 12-20 대표님: 「내 차」 카드 기준으로 모든 카드 같게
const double kMoreInset = 5;

// ---- 12-20 대표님: 홈 큰 카드 오른쪽 위 연한 ⋮ (맨 위로 · 아이콘으로 · 숨기기) ----
// 홈이 카드를 HomeCardScope 로 감싸 줄 때만 보인다 (다른 화면에서 같은 카드를 써도 안 보임).
// 카드는 맨 위 줄 오른쪽 끝에 `const HomeMore()` 를 두어 ⋮ 자리만 비워 둔다(단추와 겹치지 않게).
// 실제 ⋮ 는 홈이 그 줄 높이에 맞춰 카드 오른쪽 끝에서 kMoreInset 자리에 그린다 — 카드마다 끝 여백이 달라도 세로로 한 줄.
// 카드에 HomeMore 가 없으면 카드 오른쪽 위 모서리에 그린다.
class HomeCardScope extends InheritedWidget {
  final VoidCallback onMenu;
  final ValueNotifier<HomeMoreAnchor?> anchor; // 이 카드 안의 ⋮ 자리
  const HomeCardScope({super.key, required this.onMenu, required this.anchor, required super.child});
  static HomeCardScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<HomeCardScope>();
  @override
  bool updateShouldNotify(HomeCardScope old) => old.onMenu != onMenu;
}

/// ⋮ 자리 (그려진 위치 · 색)
class HomeMoreAnchor {
  final RenderBox box;
  final Color color;
  const HomeMoreAnchor(this.box, this.color);
}

class HomeMore extends StatefulWidget {
  final Color color;
  final double gap; // 앞 단추와 띄울 간격
  const HomeMore({super.key, this.color = const Color(0xFFB9C0C8), this.gap = 2});
  @override
  State<HomeMore> createState() => _HomeMoreState();
}

class _HomeMoreState extends State<HomeMore> {
  ValueNotifier<HomeMoreAnchor?>? _a;

  void _report() {
    if (!mounted) return;
    final a = HomeCardScope.of(context)?.anchor;
    final r = context.findRenderObject();
    if (a == null || r is! RenderBox || !r.attached) return;
    _box = r;
    final cur = a.value;
    if (cur == null || cur.box != r || cur.color != widget.color) a.value = HomeMoreAnchor(r, widget.color);
  }

  RenderBox? _box; // 마지막으로 알린 자리 (닫힐 때는 findRenderObject 를 못 씀)

  @override
  void dispose() {
    final a = _a;
    final r = _box;
    if (a != null && r != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (a.value?.box == r) a.value = null;
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = HomeCardScope.of(context);
    _a = s?.anchor;
    if (s == null) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return SizedBox(width: 18 + widget.gap, height: 30);
  }
}

/// ⋮ 그림 + 누르는 자리 (폭 18 — 좁은 휴대폰에서도 옆 단추를 밀어내지 않게)
class HomeMoreDots extends StatelessWidget {
  final VoidCallback onTap;
  final Color color;
  const HomeMoreDots({super.key, required this.onTap, this.color = const Color(0xFFB9C0C8)});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '카드 메뉴',
        child: InkResponse(
          onTap: onTap,
          radius: 18,
          child: SizedBox(
            width: 18,
            height: 30,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(height: 3),
                Container(width: 3.4, height: 3.4, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              ],
            ]),
          ),
        ),
      );
}
