// 복권 — 공 굴려 번호 뽑기 (이 폴더는 복권 담당 방만 고침)
// 12-03 대표님: 재미코너에서 옮겨 옴 — 재미가 아니라 복권 생활 기능이라 복권 칸 안에 둔다.
// 번호는 1~45 에서 무작위 6개. 재미용이고 당첨 가능성과는 상관없음.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'widgets.dart';

final _rnd = math.Random();

class BallPickPage extends StatefulWidget {
  const BallPickPage({super.key});
  @override
  State<BallPickPage> createState() => _BallPickPageState();
}

class _BallPickPageState extends State<BallPickPage> {
  final List<List<int>> games = []; // 뽑은 줄 (최신이 맨 앞)
  List<int> rolling = []; // 지금 굴러 나오는 줄
  bool busy = false;

  Future<void> _pick() async {
    if (busy || games.length >= 5) return;
    final pool = List.generate(45, (i) => i + 1)..shuffle(_rnd);
    final pick = pool.take(6).toList();
    setState(() {
      busy = true;
      rolling = [];
    });
    for (final b in pick) {
      await Future.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() => rolling = [...rolling, b]);
    }
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      games.insert(0, [...pick]..sort());
      rolling = [];
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DetailPage(
      title: '공 굴려 번호 뽑기',
      body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 40), children: [
        // 추첨기 칸
        Container(
          decoration: cardBox(),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Column(children: [
            const Text.rich(TextSpan(children: [
              TextSpan(text: '추첨기처럼 ', style: TextStyle(fontWeight: FontWeight.w300)),
              TextSpan(text: '공을 굴려', style: TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: ' 뽑아요', style: TextStyle(fontWeight: FontWeight.w300)),
            ]), style: TextStyle(fontSize: 17, letterSpacing: -0.5)),
            const SizedBox(height: 16),
            SizedBox(
              height: 44,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 6; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: i < rolling.length
                        ? TweenAnimationBuilder<double>(
                            key: ValueKey('${games.length}-$i'),
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 380),
                            curve: Curves.easeOutBack,
                            builder: (_, v, child) => Transform.translate(offset: Offset((1 - v) * -40, 0), child: Transform.scale(scale: v.clamp(0, 1.2), child: child)),
                            child: Ball(rolling[i], size: 40),
                          )
                        : Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF4F6F8), border: Border.all(color: kLine)),
                          ),
                  ),
              ]),
            ),
            const SizedBox(height: 18),
            Btn(busy ? '뽑는 중…' : games.length >= 5 ? '다섯 줄을 다 뽑았어요' : games.isEmpty ? '번호 뽑기' : '한 줄 더 뽑기', primary: true, onTap: busy || games.length >= 5 ? null : _pick),
          ]),
        ),
        if (games.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(children: [
            const MixTitle('뽑은', '번호', size: 14.5),
            const Spacer(),
            TextButton(
              onPressed: () {
                final t = [for (var i = 0; i < games.length; i++) '${String.fromCharCode(65 + i)}  ${games[games.length - 1 - i].join(', ')}'].join('\n');
                Clipboard.setData(ClipboardData(text: '[니즈콕 로또 번호 뽑기]\n$t'));
                toast(context, '번호를 복사했어요');
              },
              child: const Text('복사', style: TextStyle(fontSize: 12.5, color: kSub)),
            ),
            TextButton(onPressed: busy ? null : () => setState(games.clear), child: const Text('지우기', style: TextStyle(fontSize: 12.5, color: kSub))),
          ]),
          Container(
            decoration: cardBox(),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Column(children: [
              for (var i = 0; i < games.length; i++) ...[
                if (i > 0) Container(height: 1, color: const Color(0xFFF0F1F4)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    SizedBox(width: 22, child: Text(String.fromCharCode(65 + games.length - 1 - i), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kSub))),
                    for (final b in games[i]) Padding(padding: const EdgeInsets.only(right: 5), child: Ball(b, size: 30)),
                  ]),
                ),
              ],
            ]),
          ),
        ],
        const SizedBox(height: 14),
        const Text('번호는 매번 무작위로 뽑아요. 당첨 가능성과는 상관없는 재미용이에요.', textAlign: TextAlign.center, style: T.tiny),
      ]),
    );
  }
}
