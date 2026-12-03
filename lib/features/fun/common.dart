// 재미 코너 공통 단추·글 (본부, 12-03)
import 'package:flutter/material.dart';

import '../../core/theme.dart';

// 공통 단추: 흰 바탕 + 옅은 테두리 (강조는 파랑 한 가지)
Widget funBtn(String label, VoidCallback onTap, {bool strong = false}) => Material(
      color: strong ? kBlue : Colors.white,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: strong ? kBlue : kCardLine)),
          child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: strong ? Colors.white : kInk)),
        ),
      ),
    );
