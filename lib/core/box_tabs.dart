// 상자 탭 (대표님 12-09: 「글자+밑줄은 탭이 아니다. 테두리가 들어간 탭으로」)
// 고른 칸은 흰 바탕에 테두리가 위·옆만 — 아래 내용과 이어져 보임 / 나머지 칸은 옅은 회색 바탕 + 아랫줄
// 학교 생활 · 소통방 등 앱 안 탭은 이것으로 통일
import 'package:flutter/material.dart';

import 'theme.dart';

class BoxTabs extends StatelessWidget {
  final List<String> labels;
  final int on;
  final ValueChanged<int> onTap;
  final double height, fontSize;
  final Set<int> badges; // 「N」 표시할 칸 (새 글 있을 때, 12-11 니즈콕 소식 탭)
  final Widget? trailing; // 12-12 대표님: 오른쪽 빈자리(아랫줄만 이어짐)에 「지금 영업 중」 같은 켜고 끄기 · 개수
  final double? tabWidth; // 정해진 폭(정렬 탭처럼 칸이 적을 때) — 없으면 줄 전체를 똑같이 나눔
  const BoxTabs({super.key, required this.labels, required this.on, required this.onTap, this.height = 42, this.fontSize = 14, this.badges = const {}, this.trailing, this.tabWidth});

  static const _off = Color(0xFFF3F5F4);
  static const _line = BorderSide(color: Color(0xFFDDE2DF));

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, t) in labels.indexed)
          _slot(
            Material(
              color: i == on ? Colors.white : _off,
              child: InkWell(
                onTap: () => onTap(i),
                child: Container(
                  height: height,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    border: Border(
                      top: _line,
                      left: i == 0 || i == on ? _line : BorderSide.none,
                      right: i == on - 1 ? BorderSide.none : _line,
                      bottom: i == on ? BorderSide.none : _line,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                        t,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: fontSize,
                          letterSpacing: -0.4,
                          fontWeight: i == on ? FontWeight.w800 : FontWeight.w500,
                          color: i == on ? kBlue : kSub,
                        ),
                      ),
                      if (badges.contains(i))
                        Container(
                          margin: const EdgeInsets.only(left: 4),
                          width: 15,
                          height: 15,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: Color(0xFFFF5A4E), shape: BoxShape.circle),
                          child: const Text('N', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w900, height: 1)),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        if (trailing != null || tabWidth != null)
          Expanded(
            child: Container(
              height: height,
              alignment: Alignment.centerRight,
              decoration: const BoxDecoration(border: Border(bottom: _line)),
              child: trailing,
            ),
          ),
      ]);

  Widget _slot(Widget w) => tabWidth != null ? SizedBox(width: tabWidth, child: w) : Expanded(child: w);
}
