// 단지 홈 「오늘 배출」 한 줄 카드 (대표님 12-06)
// 「오늘 배출」 + 종류 아이콘(이름 작게) + 시간 + 내일 한 줄 (12-14)
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/here.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'trash_icons.dart';

class TrashRowCard extends StatelessWidget {
  final Complex c;
  final VoidCallback onTap;
  const TrashRowCard({super.key, required this.c, required this.onTap});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: trashTick,
        builder: (context, _, __) => FutureBuilder<TrashInfo>(
          key: ValueKey('row-${c.id}-${trashTick.value}'),
          future: trashOf(c),
          builder: (context, snap) => _card(snap.data),
        ),
      );

  Widget _card(TrashInfo? i) {
    final now = DateTime.now();
    final kinds = i == null || i.empty ? const <String>[] : i.kindsOn(now);
    final h = kinds.isEmpty ? '' : rangeText(i!.hoursOf(kinds.first));

    // 내일(없으면 다음 배출) 한 줄
    var next = '';
    if (i != null && !i.empty) {
      final tmr = now.add(const Duration(days: 1));
      final tk = i.kindsOn(tmr);
      if (tk.isNotEmpty) {
        next = '내일(${dayChar(tmr)}) ${tk.map((k) => kKindShort[k]).join('·')} 배출';
      } else {
        final n = i.nextDay(tmr);
        if (n != null) next = '다음 배출 ${n.month}/${n.day}(${dayChar(n)}) ${i.kindsOn(n).map((k) => kKindShort[k]).join('·')}';
      }
    }

    InlineSpan title;
    String sub;
    if (i == null) {
      title = const TextSpan(text: '배출일을 확인하고 있어요');
      sub = '';
    } else if (i.empty && i.needPick) {
      title = const TextSpan(children: [
        TextSpan(text: '배출 구역', style: TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: '을 골라 주세요'),
      ]);
      sub = '${i.gov!.gu}는 구역마다 배출 요일이 달라요';
    } else if (i.empty && (c.isHere || c.isHome)) {
      title = const TextSpan(text: '이 지역 배출 정보를 찾지 못했어요');
      sub = '지자체 자료가 아직 없거나 늦어지고 있어요';
    } else if (i.empty) {
      title = const TextSpan(children: [
        TextSpan(text: '우리 단지 ', style: TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: '배출 요일을 알려 주세요'),
      ]);
      sub = '관리사무소가 정한 요일을 넣으면 이웃과 함께 봐요';
    } else if (kinds.isEmpty) {
      title = const TextSpan(children: [
        TextSpan(text: '오늘은 '),
        TextSpan(text: '배출하지 않는 날', style: TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: '이에요'),
      ]);
      sub = '오늘은 내놓지 말고 다음 배출일에 내 주세요';
    } else {
      // 12-14 대표님: 「오늘은 일반·음식물·재활용 배출일이에요」 글 두 줄 → 「오늘 배출」 + 종류 아이콘(아래 이름 작게)
      title = const TextSpan(text: '');
      sub = h.isEmpty ? '정해진 장소에 내 주세요' : '$h 사이에 내 주세요';
    }

    return homeShadowWrap(Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: onTap,
        child: Ink(
          decoration: homeCardBox(shadow: false),
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // 12-14 대표님: 「오늘 배출」은 오른쪽 줄 대신 쓰레기통 아래 두 줄(문 연 약국처럼 「오늘」 굵게 · 「배출」 가늘게)
            Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: LineIcon('trash', size: 34)),
              if (kinds.isNotEmpty) ...[
                const SizedBox(height: 4),
                const Text('오늘', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5, height: 1.15)),
                const Text('배출', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w400, color: kInk, letterSpacing: -0.5, height: 1.15)),
              ],
            ]),
            const SizedBox(width: 17), // 12-14 대표님: 아이콘과 글 사이 1.5배
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (kinds.isEmpty) Text.rich(title, style: const TextStyle(fontSize: 15.5, color: kInk, letterSpacing: -0.5, height: 1.3)),
                // 12-15 대표님: 오늘 내는 것만 보이면 오른쪽이 비어 허전함 → 종류 아이콘은 늘 다 한 줄로 두고,
                //   오늘 내는 것만 진하게 · 나머지는 아주 옅게 (한눈에 「오늘은 이것」이 보이게)
                if (kinds.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Wrap(spacing: 16, runSpacing: 6, children: [
                    for (final k in kKinds)
                      if (kinds.contains(k))
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          TrashIcon(k, size: 30, line: const Color(0xFF3F464E), fill: kSoft, weight: 1.6),
                          const SizedBox(height: 2),
                          Text(kKindShort[k] ?? '', style: const TextStyle(fontSize: 11.5, color: kInk, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.1)),
                        ])
                      else
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          TrashIcon(k, size: 30, line: const Color(0xFFD5D9DE), fill: Colors.white, weight: 1.3),
                          const SizedBox(height: 2),
                          Text(kKindShort[k] ?? '', style: const TextStyle(fontSize: 11.5, color: Color(0xFFC3C8CE), fontWeight: FontWeight.w400, letterSpacing: -0.3, height: 1.1)),
                        ]),
                  ]),
                  const SizedBox(height: 3),
                ],
                // 12-24 대표님: 현위치 기준이면 어느 동네 배출표인지 한눈에
                if (c.isHere && (i?.where ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('현위치 · ${i!.where}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                ],
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(fontSize: 12, color: kSub, letterSpacing: -0.3)),
                ],
                if (next.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Container(height: 1, color: kLine),
                  const SizedBox(height: 8),
                  Row(children: [
                    const TrashIcon('time', size: 14, line: kSub, fill: Colors.white),
                    const SizedBox(width: 5),
                    Expanded(child: Text(next, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kInk, fontWeight: FontWeight.w600, letterSpacing: -0.3))),
                  ]),
                ],
              ]),
            ),
            const SizedBox(width: 6),
            const Padding(padding: EdgeInsets.only(top: 8), child: Icon(Icons.chevron_right_rounded, color: kSub)),
            const Padding(padding: EdgeInsets.only(top: 5), child: HomeMore()), // 12-20 홈 카드 ⋮
          ]),
        ),
      ),
    ));
  }
}
