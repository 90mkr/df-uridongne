// 재미 코너 (본부 방, 대표님 요청 12-03): 생활 도구 칸 하나 → 게임 목록 → 게임 하나씩
// 홈 편집에서 끄면 안 보입니다 (선택 사용). 게임은 서버·로그인 없이 이 휴대폰 안에서만.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'games.dart';
import 'gomoku.dart';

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
  _Game('손가락 복불복', '손가락 여러 개를 올리면 한 명을 골라 줘요', 'fun', (_) => const FingerGame()),
  _Game('폭탄 돌리기', '폭탄이 언제 터질지 몰라요. 빨리 넘기세요', 'alarm', (_) => const BombGame()),
  _Game('음식 월드컵', '더 먹고 싶은 쪽을 골라 우승 음식을 찾아요', 'food', (_) => const FoodCupGame()),
  _Game('밸런스 게임', '둘 중 하나만 골라야 해요', 'list', (_) => const BalanceGame()),
  _Game('두뇌 테스트', '잠깐 보이는 숫자를 기억해요', 'search', (_) => const MemoryGame()),
  _Game('오목', '컴퓨터나 둘이서 다섯 알을 먼저 이어요', 'grid', (_) => const GomokuGame()),
  _Game('오늘의 퀴즈', '오늘의 문제를 풀어 봐요', 'book', (_) => const QuizGame()),
  _Game('오늘의 운세', '재미로 보는 오늘의 한마디', 'bell', (_) => const FortuneGame()),
  _Game('오늘 어디 갈까?', '무작위로 골라 주변 지도에서 찾아요', 'map', (c) => WhereGame(c: c)),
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
