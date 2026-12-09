// 리뷰 받기 (본부, 대표님 12-09)
// ① 자동 리뷰 창: 구글·애플 공식 「인앱 리뷰」 — 앱을 벗어나지 않고 그 자리에서 별점·한 줄 후기.
//    설치 3일 이상 + 앱을 5번 이상 열고 + 기능 화면을 3번 이상 보고 나온 직후에만, 30일에 한 번.
//    (창을 실제로 띄울지는 구글이 정한다 — 불러도 안 뜰 수 있음)
// ② 늘 보이는 한 줄: 홈 맨 아래 · 내 정보 — 누르면 스토어 리뷰 칸으로 바로.
// 구글 정책: 「별 5개」 요구·혜택 약속·별점 높은 사람만 스토어로 보내기 금지 → 문구는 「별점으로 응원」만.
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';

import 'data.dart';
import 'theme.dart';
import 'ui.dart';

const _kPlayReview = 'https://play.google.com/store/apps/details?id=kr.designfeel.dongne&showAllReviews=true';

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

int _n(String? s) => int.tryParse(s ?? '') ?? 0;

/// main.dart 에서 앱이 뜰 때 한 번 (기다리지 않음): 첫 실행 날짜·여는 횟수
Future<void> reviewOnLaunch() async {
  if (kIsWeb) return;
  try {
    if ((await prefGet('review.first')) == null) await prefSet('review.first', '${DateTime.now().millisecondsSinceEpoch}');
    await prefSet('review.opens', '${_n(await prefGet('review.opens')) + 1}');
  } catch (_) {}
}

/// 기능 화면을 보고 나왔을 때 (openFeature 에서 부름) — 조건이 맞으면 자동 리뷰 창
Future<void> reviewAfterFeature() async {
  if (!_android && !_ios) return;
  try {
    final views = _n(await prefGet('review.views')) + 1;
    await prefSet('review.views', '$views');
    final now = DateTime.now().millisecondsSinceEpoch;
    final first = _n(await prefGet('review.first'));
    final last = _n(await prefGet('review.asked'));
    final opens = _n(await prefGet('review.opens'));
    const day = 86400000;
    if (first == 0 || now - first < 3 * day) return; // 설치 3일 이상
    if (opens < 5 || views < 3) return; // 5번 이상 열고 기능 화면 3번 이상
    if (last > 0 && now - last < 30 * day) return; // 30일에 한 번
    final r = InAppReview.instance;
    if (!await r.isAvailable()) return;
    await prefSet('review.asked', '$now');
    await Future.delayed(const Duration(milliseconds: 600)); // 화면 넘어가는 움직임이 끝난 뒤
    await r.requestReview();
  } catch (_) {}
}

/// 스토어 리뷰 칸 열기 (② 한 줄을 눌렀을 때)
Future<void> openStoreReview() async {
  if (_android) return openUrl(_kPlayReview);
  if (_ios) {
    try {
      await InAppReview.instance.requestReview(); // 아이폰은 앱스토어 번호가 정해지면 스토어로 바로 보내게 바꿈
    } catch (_) {}
  }
}

/// ② 늘 보이는 한 줄 — 홈 맨 아래, 내 정보에 같은 모양
class RateLine extends StatelessWidget {
  final bool flat; // 내 정보 목록 안에서는 상자 없이
  const RateLine({super.key, this.flat = false});

  @override
  Widget build(BuildContext context) {
    if (!_android) return const SizedBox.shrink(); // 웹(needzkok.com)·아이폰(아직 심사 중, 앱스토어 번호 정해지면 켬)에선 안 보임
    final row = Row(children: [
      const Icon(Icons.star_rounded, size: 21, color: Color(0xFFF2B53A)),
      const SizedBox(width: 10),
      Expanded(
        child: Text.rich(
          TextSpan(children: [
            const TextSpan(text: '니즈콕이 도움이 되셨나요? ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
            const TextSpan(text: '별점으로 응원해 주세요', style: TextStyle(fontSize: 12, color: kSub)),
          ]),
          maxLines: 2,
        ),
      ),
      const SizedBox(width: 6),
      const Icon(Icons.chevron_right_rounded, size: 19, color: kMute),
    ]);
    if (flat) {
      // 내 정보: 다른 줄(_row)과 같은 모양 — 왼쪽 아이콘·진한 제목, 오른쪽 옅은 값
      return InkWell(
        onTap: openStoreReview,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Icon(Icons.star_border_rounded, size: 21, color: kBlue),
            SizedBox(width: 12),
            Text('별점 남기기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
            SizedBox(width: 12),
            Expanded(child: Text('니즈콕을 응원해 주세요', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, color: kMute))),
            SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, size: 19, color: kMute),
          ]),
        ),
      );
    }
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: openStoreReview,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: kCardLine),
            boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 12)],
          ),
          child: row,
        ),
      ),
    );
  }
}
