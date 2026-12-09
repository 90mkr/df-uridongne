// 홈 맨 아래 배너 (본부, 대표님 11-24): 디자인필 홈페이지 제작 → 콕플 앱 … 천천히 넘어감
// 목록·그림은 web/data/banners.json 에서 받음 → 그림만 바꾸면 앱을 새로 깔지 않아도 바뀜
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';

import 'data.dart';
import 'home.dart' show homeRefresh;
import 'theme.dart';
import 'ui.dart';

class HomeBanners extends StatefulWidget {
  const HomeBanners({super.key});
  @override
  State<HomeBanners> createState() => _HomeBannersState();
}

class _HomeBannersState extends State<HomeBanners> {
  List<(String, String, String)> items = const []; // 그림 주소, 누르면 갈 곳, 설명
  final pc = PageController();
  int page = 0;
  Timer? t;

  @override
  void initState() {
    super.initState();
    homeRefresh.addListener(_load); // 홈을 아래로 당겨 새로고침하면 배너도 다시 받음
    _load();
  }

  void _load() {
    t?.cancel();
    // 배너는 바뀌면 바로 보이게: 1분 단위로 새로 받음
    getJson('${dataBase}banners.json?m=${DateTime.now().millisecondsSinceEpoch ~/ 60000}').then((j) {
      if (!mounted || j is! Map) return;
      final l = <(String, String, String)>[
        for (final b in (j['b'] as List? ?? const []))
          if (b is Map && '${b['img'] ?? ''}'.isNotEmpty) ('${b['img']}'.startsWith('http') ? '${b['img']}' : '$dataBase${b['img']}', '${b['url'] ?? ''}', '${b['alt'] ?? ''}'),
      ];
      setState(() => items = l);
      if (l.length > 1) {
        t = Timer.periodic(const Duration(seconds: 4), (_) {
          if (!mounted || !pc.hasClients) return;
          pc.animateToPage((page + 1) % items.length, duration: const Duration(milliseconds: 470), curve: Curves.easeInOutCubic);
        });
      }
    });
  }

  @override
  void dispose() {
    homeRefresh.removeListener(_load);
    t?.cancel();
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      AspectRatio(
        aspectRatio: 1600 / 356, // 12-01 대표님: 높이 ⅔ 로 낮춤 (그림 1600×356)
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: PageView.builder(
            controller: pc,
            scrollDirection: Axis.vertical, // 위아래로 넘어감 (대표님 11-24)
            physics: const NeverScrollableScrollPhysics(), // 손가락은 홈 넘기기에 — 배너는 저절로만
            itemCount: items.length,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (_, i) => Semantics(
              label: items[i].$3,
              button: true,
              child: GestureDetector(
                onTap: items[i].$2.isEmpty ? null : () => openUrl(items[i].$2),
                child: Image.network(items[i].$1, fit: BoxFit.contain, webHtmlElementStrategy: WebHtmlElementStrategy.prefer, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
            ),
          ),
        ),
      ),
      if (items.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(color: i == page ? const Color(0xFF8A94A6) : const Color(0xFFD3D9E3), borderRadius: BorderRadius.circular(1.5)),
              ),
          ]),
        ),
    ]);
  }
}

// 웹 「앱 설치」 바로가기 (대표님 12-09)
// needzkok.com 을 휴대폰·좁은 창 브라우저로 열었을 때만 홈 맨 아래에 보인다.
// 설치한 앱 안에서는 안 보이고, PC 소개 화면의 휴대폰 틀 안(?in=1)도 왼쪽에 이미 설치 단추가 있어 뺀다.
const kPlayUrl = 'https://play.google.com/store/apps/details?id=kr.designfeel.dongne';

class WebInstallBar extends StatelessWidget {
  const WebInstallBar({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || Uri.base.queryParameters['in'] == '1') return const SizedBox.shrink();
    final ios = defaultTargetPlatform == TargetPlatform.iOS; // 아이폰 앱은 아직 심사 중
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: kCardLine),
          boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 12)],
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.network('icons/Icon-192.png', width: 42, height: 42, errorBuilder: (_, __, ___) => const SizedBox(width: 42, height: 42)),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('니즈콕 앱으로 더 편하게', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk, height: 1.25)),
              SizedBox(height: 2),
              Text('바탕화면 위젯·알림까지 쓸 수 있어요', style: TextStyle(fontSize: 11.5, color: kSub, height: 1.3)),
            ]),
          ),
          const SizedBox(width: 8),
          ios
              ? Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border.all(color: kLine), borderRadius: BorderRadius.circular(5)),
                  child: const Text('아이폰 앱 준비 중', style: TextStyle(fontSize: 12, color: kMute, fontWeight: FontWeight.w600)),
                )
              : Material(
                  color: kBlue,
                  borderRadius: BorderRadius.circular(5),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => openUrl(kPlayUrl),
                    child: const SizedBox(
                      height: 34,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Center(child: Text('앱 설치', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w700))),
                      ),
                    ),
                  ),
                ),
        ]),
      ),
    );
  }
}
