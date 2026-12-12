// 글자 크기 (본부 방만 고침) — 대표님 12-02: 기본 글자가 조금 작아 보여 「조금 더 크게」만 고를 수 있게.
// 화면 배치가 깨지지 않는 범위까지만(최대 약 1.25배). 휴대폰 글자 크기 설정과 곱해지지만 전체는 1.25배를 넘지 않음.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'ui.dart';

// 12-12 대표님: 박스를 빼서 글자 자리가 생김 → 예전 「크게」(1.08)를 기본(가장 작은 단계)으로, 한 단계 더 큰 것 추가
const kFontSteps = [(1.08, '기본'), (1.16, '크게'), (1.24, '더 크게')];
const kFontMax = 1.34; // 휴대폰 설정과 합쳐도 이 이상은 키우지 않음 (배치 유지)

final fontStep = ValueNotifier<int>(0);

Future<void> loadFontStep() async {
  final v = (await SharedPreferences.getInstance()).getInt('font_step') ?? 0;
  fontStep.value = v.clamp(0, kFontSteps.length - 1);
}

Future<void> setFontStep(int i) async {
  fontStep.value = i;
  await (await SharedPreferences.getInstance()).setInt('font_step', i);
}

/// 휴대폰 설정(0.9~1.15만 따라감) × 앱 설정 → 최대 1.25
double appTextScale(double phone) => (phone.clamp(0.9, 1.15) * kFontSteps[fontStep.value].$1).clamp(0.95, kFontMax);

String fontStepName() => kFontSteps[fontStep.value].$2;

/// 고르는 창 — 누르면 바로 바뀌어 화면에서 크기를 보며 고름
Future<void> pickFontStep(BuildContext context) => showGripSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (c) => ValueListenableBuilder<int>(
        valueListenable: fontStep,
        builder: (c, cur, _) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('글자 크기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('누르면 바로 바뀌어요. 화면이 깨지지 않는 데까지만 커져요.', style: const TextStyle(fontSize: 12.5, color: kMute)),
              const SizedBox(height: 14),
              Row(children: [
                for (var i = 0; i < kFontSteps.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setFontStep(i),
                      child: Container(
                        height: 74,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: i == cur ? kSoft : Colors.white,
                          border: Border.all(color: i == cur ? kBlue : kCardLine),
                        ),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          // 미리보기 글자는 고른 배율과 상관없이 각 단계 크기로 보여 줌
                          MediaQuery.withNoTextScaling(child: Text('가', style: TextStyle(fontSize: 18 * kFontSteps[i].$1, fontWeight: FontWeight.w700, color: kInk))),
                          const SizedBox(height: 4),
                          Text(kFontSteps[i].$2, style: TextStyle(fontSize: 12.5, fontWeight: i == cur ? FontWeight.w700 : FontWeight.w400, color: i == cur ? kBlue : kSub)),
                        ]),
                      ),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 6),
            ]),
          ),
        ),
      ),
    );
