// 재미 코너 (본부 방, 대표님 요청 12-03): 생활 도구 칸 하나 → 게임 목록 → 게임 하나씩
// 홈 편집에서 끄면 안 보입니다 (선택 사용). 게임은 서버·로그인 없이 이 휴대폰 안에서만.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'gomoku.dart';
import 'slide_puzzle.dart';

class FunFeature extends Feature {
  @override
  String get id => 'fun';
  @override
  String get name => '재미';
  @override
  String get icon => 'fun';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 70;
  @override
  String get version => '0.1.0';
  @override
  bool get ready => true;

  @override
  Widget page(BuildContext context, Complex c) => _FunHub(c: c);
}

class _Game {
  final String name, sub, icon;
  final Widget Function(Complex c) build;
  const _Game(this.name, this.sub, this.icon, this.build);
}

final _games = <_Game>[
  _Game('오목', '컴퓨터나 둘이서 다섯 알을 먼저 이어요', 'grid', (_) => const GomokuGame()),
  _Game('그림 맞추기', '칸을 밀어서 무지개 그림을 완성해요', 'fun', (_) => const SlidePuzzleGame()),
];

class _FunHub extends StatelessWidget {
  final Complex c;
  const _FunHub({required this.c});

  @override
  Widget build(BuildContext context) => DetailPage(
        title: '재미',
        icon: 'fun',
        body: ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _games.length,
          separatorBuilder: (ctx, idx) => const Divider(height: 1, thickness: 1, color: kLine, indent: 20, endIndent: 20),
          itemBuilder: (context, i) {
            final g = _games[i];
            return InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => DetailPage(title: g.name, icon: 'fun', body: g.build(c)),
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Row(children: [
                  LineIcon(g.icon, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.name, style: T.title),
                      const SizedBox(height: 3),
                      Text(g.sub, style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  const Text('›', style: TextStyle(fontSize: 22, color: kMute)),
                ]),
              ),
            );
          },
        ),
      );
}
