// ① 처음 질문 3개로 홈 맞추기 (본부 방, 12-19 대표님)
// 「기능은 30개가 넘는데 뭐가 있는지 모르는 사람도 있다」 → 처음 켤 때 세 번만 누르면 홈이 그 사람에 맞게 꾸며진다.
// 다니는 방법 · 아이 · 반려동물. 건너뛰면 지금 기본 홈 그대로. 홈 편집 · 내 정보에서 언제든 다시.
import 'package:flutter/material.dart';

import 'back_nav.dart';
import 'data.dart';
import 'home_layout.dart';
import 'icons.dart';
import 'theme.dart';
import 'ui.dart';

const _askedKey = 'home.fitAsked';

/// 처음 한 번 (shell 이 단지 고르기 뒤에 부른다). 이미 홈을 손본 분에겐 묻지 않음.
Future<void> showHomeFitIfNew(BuildContext context) async {
  if (await prefGet(_askedKey) == '1') return;
  await prefSet(_askedKey, '1');
  if (homeLayoutTouched || complex.value == null || !context.mounted) return;
  await openHomeFit(context);
}

/// 홈 편집 · 내 정보의 「내게 맞게 다시 꾸미기」
Future<void> openHomeFit(BuildContext context) async {
  if (complex.value == null) return;
  final prev = await loadHomeFit();
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    settings: const RouteSettings(name: kNoBackFab),
    builder: (_) => HomeFitPage(prev: prev),
  ));
}

class _Opt {
  final String key, icon, label, sub;
  const _Opt(this.key, this.icon, this.label, [this.sub = '']);
}

const _qs = <(String, String, List<_Opt>)>[
  ('주로 어떻게', '다니세요?', [
    _Opt('bus', 'bus', '버스·지하철', '도착·길찾기를 맨 위에'),
    _Opt('car', 'car', '자가용', '주유소·주차·내 차를 앞에'),
    _Opt('ev', 'charger', '전기차', '충전소·주차를 앞에'),
    _Opt('both', 'goroute', '둘 다 타요', '버스·차 정보 모두'),
  ]),
  ('집에 아이가', '있나요?', [
    _Opt('student', 'school', '학교 다니는 아이', '급식·시간표를 홈에'),
    _Opt('little', 'baby', '어린 아이', '육아·소아과를 앞에'),
    _Opt('none', 'apt', '없어요', '아이 칸은 빼 둘게요'),
  ]),
  ('반려동물과', '함께 사나요?', [
    _Opt('yes', 'pet', '네, 함께 살아요', '반려 생활 칸을 홈에'),
    _Opt('no', 'apt', '아니요', '반려동물 칸은 빼 둘게요'),
  ]),
];

class HomeFitPage extends StatefulWidget {
  final HomeFit? prev;
  const HomeFitPage({super.key, this.prev});
  @override
  State<HomeFitPage> createState() => _HomeFitPageState();
}

class _HomeFitPageState extends State<HomeFitPage> {
  int step = 0; // 0·1·2 질문, 3 다 됨
  late final picks = <String?>[widget.prev?.move, widget.prev?.kid, widget.prev == null ? null : (widget.prev!.pet ? 'yes' : 'no')];
  List<String> tops = [];

  Future<void> _pick(String k) async {
    setState(() => picks[step] = k);
    await Future.delayed(const Duration(milliseconds: 220)); // 고른 칸이 눌린 게 보이고 넘어가게
    if (!mounted) return;
    if (step < _qs.length - 1) {
      setState(() => step++);
      return;
    }
    await _apply();
  }

  Future<void> _apply() async {
    final c = complex.value;
    if (c == null) return;
    final fit = HomeFit(move: picks[0] ?? 'both', kid: picks[1] ?? 'none', pet: picks[2] == 'yes');
    final base = defaultBlocks(context, c, today: () => const SizedBox(), card: (_) => const SizedBox());
    await applyHomeFit(fit, base);
    if (!mounted) return;
    final names = {for (final b in base) b.id: b.name};
    final plan = homeFitPlan(fit);
    setState(() {
      tops = [for (final id in plan.first) if (names[id] != null && !id.startsWith('i:')) names[id]!].take(4).toList();
      step = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = step >= _qs.length;
    return PopScope(
      canPop: step == 0 || done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => step--);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: w)),
                child: done ? _done(context) : _question(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _question(BuildContext context) {
    final (a, b, opts) = _qs[step];
    return Padding(
      key: ValueKey('q$step'),
      padding: const EdgeInsets.symmetric(horizontal: kPad),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 50,
          child: Row(children: [
            if (step > 0)
              InkWell(onTap: () => setState(() => step--), child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: kSub)))
            else
              const SizedBox(width: 4),
            const SizedBox(width: 6),
            // 진행 표시: 작은 막대 셋 (지금 칸만 녹색)
            for (var i = 0; i < _qs.length; i++)
              Container(
                width: i == step ? 22 : 8,
                height: 6,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(color: i <= step ? kBlue : kLine, borderRadius: BorderRadius.circular(6)),
              ),
            const Spacer(),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('건너뛰기', style: TextStyle(fontSize: 13.5, color: kSub)),
            ),
          ]),
        ),
        const SizedBox(height: 26),
        if (step == 0) ...[
          const Text('홈을 내게 맞게 꾸며 드릴게요 · 세 번만 눌러 주세요', style: TextStyle(fontSize: 12.5, color: kBlue, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
        ],
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '$a\n', style: const TextStyle(fontWeight: FontWeight.w300)),
            TextSpan(text: b, style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          style: const TextStyle(fontSize: 26, color: kInk, letterSpacing: -0.9, height: 1.22),
        ),
        const SizedBox(height: 26),
        LayoutBuilder(builder: (context, box) {
          const gap = 10.0;
          final w = (box.maxWidth - gap) / 2;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final o in opts) SizedBox(width: opts.length == 3 && o == opts.last ? box.maxWidth : w, child: _tile(o)),
          ]);
        }),
        const Spacer(),
        Text('${step + 1} / ${_qs.length} · 고른 뒤에도 홈 편집에서 언제든 바꿀 수 있어요', textAlign: TextAlign.center, style: T.tiny),
        const SizedBox(height: 18),
      ]),
    );
  }

  Widget _tile(_Opt o) {
    final sel = picks[step] == o.key;
    // 12-19: 칸 안 설명이 잘려 보여(「위…」) — 그림을 위에, 이름·설명을 아래 두 줄까지
    return InkWell(
      borderRadius: BorderRadius.circular(kRadius),
      onTap: () => _pick(o.key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
        decoration: BoxDecoration(
          color: sel ? kSoftGreen : Colors.white,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: sel ? kBlue : kCardLine),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            LineIcon(o.icon, size: 46),
            const Spacer(),
            AnimatedOpacity(
              opacity: sel ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: const Icon(Icons.check_circle_rounded, color: kBlue, size: 20),
            ),
          ]),
          const SizedBox(height: 10),
          Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          if (o.sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(o.sub, maxLines: 2, style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.3)),
          ],
        ]),
      ),
    );
  }

  Widget _done(BuildContext context) => Padding(
        key: const ValueKey('done'),
        padding: const EdgeInsets.symmetric(horizontal: kPad),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Spacer(flex: 2),
          const Center(child: Icon(Icons.check_circle_rounded, color: kBlue, size: 54)),
          const SizedBox(height: 16),
          const Text.rich(
            TextSpan(children: [
              TextSpan(text: '내게 맞게\n', style: TextStyle(fontWeight: FontWeight.w300)),
              TextSpan(text: '홈을 꾸몄어요', style: TextStyle(fontWeight: FontWeight.w800)),
            ]),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, color: kInk, letterSpacing: -0.9, height: 1.22),
          ),
          const SizedBox(height: 20),
          if (tops.isNotEmpty) ...[
            const Text('홈 맨 위에 둔 칸', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kSub, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 7, children: [
              for (final n in tops)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                  decoration: BoxDecoration(color: kSoftGreen, borderRadius: BorderRadius.circular(30)),
                  child: Text(n, style: const TextStyle(fontSize: 13, color: kBlue, fontWeight: FontWeight.w700)),
                ),
            ]),
          ],
          const SizedBox(height: 18),
          const Text('나머지 기능은 아래 「생활 도구」 탭에 모두 있어요.\n홈 편집에서 언제든 다시 바꿀 수 있어요.', textAlign: TextAlign.center, style: T.small),
          const Spacer(flex: 3),
          Btn('홈 보러 가기', primary: true, onTap: () => Navigator.of(context).maybePop()),
          const SizedBox(height: 18),
        ]),
      );
}
