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
  const BoxTabs({super.key, required this.labels, required this.on, required this.onTap, this.height = 42, this.fontSize = 14});

  static const _off = Color(0xFFF3F5F4);
  static const _line = BorderSide(color: Color(0xFFDDE2DF));

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, t) in labels.indexed)
          Expanded(
            child: Material(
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
                    child: Text(
                      t,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: fontSize,
                        letterSpacing: -0.4,
                        fontWeight: i == on ? FontWeight.w800 : FontWeight.w500,
                        color: i == on ? kBlue : kSub,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]);
}
