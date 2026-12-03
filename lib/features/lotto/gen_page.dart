// 로또 번호 만들기 (12-03 대표님): 단순 무작위 + 「고정수(행운 번호)」·「제외수」 정해 두고 뽑기
// 고정수 최대 5개, 제외수는 남는 번호가 6개 이상일 때까지. 정해 둔 값은 휴대폰에 남음.
// 만든 번호는 「다음 회차 내 번호로 담기」로 내 번호 확인 화면에 넘김.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'check_page.dart';
import 'data.dart';
import 'widgets.dart';

class GenPage extends StatefulWidget {
  final Draws draws;
  const GenPage({super.key, required this.draws});
  @override
  State<GenPage> createState() => _GenPageState();
}

class _GenPageState extends State<GenPage> {
  final fixed = <int>{}, banned = <int>{};
  bool banMode = false; // false = 고정수 고르기, true = 제외수 고르기
  int count = 5; // 몇 게임
  List<List<int>> made = [];
  int seed = 0;

  @override
  void initState() {
    super.initState();
    () async {
      List<int> read(String? s) => (s ?? '').split(',').map(int.tryParse).whereType<int>().where((n) => n >= 1 && n <= 45).toList();
      final f = read(await prefGet('lotto.fixed')), b = read(await prefGet('lotto.banned'));
      final c = int.tryParse(await prefGet('lotto.count') ?? '') ?? 5;
      if (mounted) {
        setState(() {
          fixed.addAll(f.take(5));
          banned.addAll(b.where((n) => !fixed.contains(n)));
          count = c.clamp(1, 5);
        });
      }
    }();
  }

  void _keep() {
    prefSet('lotto.fixed', fixed.join(','));
    prefSet('lotto.banned', banned.join(','));
    prefSet('lotto.count', '$count');
  }

  void _tap(int n) {
    setState(() {
      if (banMode) {
        if (banned.remove(n)) return;
        if (45 - banned.length - 1 < 6) return toast(context, '남는 번호가 6개는 있어야 해요');
        fixed.remove(n);
        banned.add(n);
      } else {
        if (fixed.remove(n)) return;
        if (fixed.length >= 5) return toast(context, '고정수는 5개까지예요');
        banned.remove(n);
        fixed.add(n);
      }
    });
    _keep();
  }

  void _make() {
    final rnd = math.Random();
    final pool = [for (var n = 1; n <= 45; n++) if (!banned.contains(n) && !fixed.contains(n)) n];
    setState(() {
      seed++;
      made = [
        for (var i = 0; i < count; i++) ([...fixed, ...(List.of(pool)..shuffle(rnd)).take(6 - fixed.length)]..sort()),
      ];
    });
  }

  Future<void> _toMine() async {
    final next = (widget.draws.latest?.no ?? 0) + 1;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CheckPage(draws: widget.draws, ticket: Ticket(next, [for (final g in made) Game(g, fixed.isEmpty ? '자동' : '반자동')])),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final left = 45 - banned.length - fixed.length;
    return DetailPage(
      title: '로또 번호 만들기',
      icon: 'lotto',
      white: false,
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 16, kPad, 34), children: [
        const MixTitle('번호', '만들기'),
        const SizedBox(height: 4),
        const Text('행운 번호는 꼭 넣고, 싫은 번호는 빼고 뽑아요.', style: TextStyle(fontSize: 12.5, color: kSub)),
        const SizedBox(height: 12),
        Container(
          decoration: cardBox(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // 무엇을 고를지 (고정수 / 제외수)
            Row(children: [
              for (final (ban, label, n) in [(false, '고정수', fixed.length), (true, '제외수', banned.length)]) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => setState(() => banMode = ban),
                    child: Container(
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: banMode == ban ? (ban ? kInk : const Color(0xFFFFF4D6)) : Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: banMode == ban ? (ban ? kInk : const Color(0xFFE8B730)) : kLine),
                      ),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: ban ? '  $n개' : '  $n/5', style: const TextStyle(fontWeight: FontWeight.w500)),
                      ]), style: TextStyle(fontSize: 13.5, color: banMode == ban && ban ? Colors.white : kInk)),
                    ),
                  ),
                ),
                if (!ban) const SizedBox(width: 8),
              ],
            ]),
            const SizedBox(height: 8),
            Text(banMode ? '번호를 누르면 뽑기에서 빠져요. (남는 번호 $left개)' : '번호를 누르면 모든 게임에 꼭 들어가요. (행운 번호, 5개까지)', style: T.tiny),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (ctx, box) {
              const cols = 7;
              final cell = math.min(42.0, (box.maxWidth - (cols - 1) * 6) / cols);
              return Wrap(spacing: 6, runSpacing: 6, children: [
                for (var n = 1; n <= 45; n++)
                  GestureDetector(
                    onTap: () => _tap(n),
                    child: fixed.contains(n)
                        ? Stack(clipBehavior: Clip.none, children: [
                            Ball(n, size: cell),
                            const Positioned(right: -2, top: -3, child: Icon(Icons.push_pin_rounded, size: 13, color: Color(0xFFE0A21A))),
                          ])
                        : Container(
                            width: cell,
                            height: cell,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: banned.contains(n) ? const Color(0xFFF1F2F4) : Colors.white,
                              border: Border.all(color: kLine),
                            ),
                            child: banned.contains(n)
                                ? Stack(alignment: Alignment.center, children: [
                                    Text('$n', style: TextStyle(fontSize: cell * 0.34, color: const Color(0xFFC3C7CE))),
                                    Icon(Icons.close_rounded, size: cell * 0.7, color: const Color(0xFFB0B5BD)),
                                  ])
                                : Text('$n', style: TextStyle(fontSize: cell * 0.36, color: kInk, fontWeight: FontWeight.w500)),
                          ),
                  ),
              ]);
            }),
            if (fixed.isNotEmpty || banned.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    setState(() {
                      fixed.clear();
                      banned.clear();
                    });
                    _keep();
                  },
                  child: const Padding(padding: EdgeInsets.all(4), child: Text('고정수·제외수 모두 지우기', style: TextStyle(fontSize: 12, color: kSub))),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 14),
        // 몇 게임
        Row(children: [
          const Text('게임 수', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const Spacer(),
          for (var i = 1; i <= 5; i++)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () {
                  setState(() => count = i);
                  _keep();
                },
                child: Container(
                  width: 36,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: count == i ? kInk : Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: count == i ? kInk : kLine)),
                  child: Text('$i', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: count == i ? Colors.white : kInk)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Btn(made.isEmpty ? '번호 만들기' : '다시 만들기', primary: true, h: 50, onTap: _make),
        if (made.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            decoration: cardBox(),
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(children: [
              for (final (i, g) in made.indexed)
                TweenAnimationBuilder<double>(
                  key: ValueKey('$seed-$i'),
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 260 + i * 90),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: 0.85 + 0.15 * v, child: child)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(border: i == made.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFEEF0F3)))),
                    child: Row(children: [
                      SizedBox(width: 22, child: Text(String.fromCharCode(65 + i), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kSub))),
                      for (final n in g)
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Stack(clipBehavior: Clip.none, children: [
                            Ball(n, size: 34),
                            if (fixed.contains(n)) const Positioned(right: -3, top: -4, child: Icon(Icons.push_pin_rounded, size: 12, color: Color(0xFFE0A21A))),
                          ]),
                        ),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Btn('다음 회차 내 번호로 담기', h: 46, onTap: _toMine),
          const SizedBox(height: 10),
          const Text('번호는 무작위로 뽑아요. 당첨 확률은 어떤 번호든 같아요.', style: T.tiny, textAlign: TextAlign.center),
        ],
      ]),
    );
  }
}
