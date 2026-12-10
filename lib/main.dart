// 우리동네 — 시작점 (본부 방만 고침)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/back_nav.dart';
import 'core/font_size.dart';
import 'core/home_layout.dart';
import 'core/installstat.dart';
import 'features/anniv/data.dart';
import 'core/nmap.dart';
import 'core/probe.dart';
import 'core/remote.dart';

import 'core/review_ask.dart';
import 'core/shell.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await snapLaunch(); // 설치 집계: 다른 것이 저장하기 전에 「기존 사용자인가」 먼저 봄 (12-06)
  await initNaverMap(); // 휴대폰: 네이버 지도 준비 (웹은 아무것도 안 함)
  await loadRemote(); // 서버 설정(기능 숨기기·머리 그림) — 지난 설정 먼저, 새로 받기는 3초까지만
  await loadHomeLayout();
  await loadFontStep(); // 앱 글자 크기 (내 정보 → 글자 크기)
  loadAnnivs(); // 기념일 알림을 해마다 이어서 다시 맞춤 (기다리지 않음) // 「홈 화면 꾸미기」 설정 (이 휴대폰에 저장된 순서·끈 카드)
  // 12-01 대표님: 휴대폰 맨 위(시계줄)·맨 아래(뒤로 단추줄)가 파랗게 나옴 → 흰 바탕 + 어두운 아이콘
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.white,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.white,
  ));
  runApp(const DongneApp());
  reviewOnLaunch(); // 리뷰 받기: 첫 실행 날짜·여는 횟수 (12-09)
  logLaunch(); // 설치·이용 집계 (기다리지 않음, 실패해도 앱은 그대로)
  if (probeMode) runProbe(); // 전국 자동 점검 (주소에 ?probe=1 일 때만)
}

class DongneApp extends StatelessWidget {
  const DongneApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '$kAppName – 우리 동네, 필요한 것만 콕',
        debugShowCheckedModeBanner: false,
        theme: dongneTheme(),
        navigatorKey: navKey,
        navigatorObservers: [backNav], // 「‹ 이전」 단추가 하위 화면인지 알게 (12-10)
        // 휴대폰 글자 크기를 아주 크게 해 둔 분도 화면이 깨지지 않게 조금만 따라감
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          // 휴대폰 아래 단추 줄(뒤로·홈·최근 앱)에 화면이 가려지지 않게 (대표님 11-27: 알람 넣기 창 단추가 가려짐)
          // 안드로이드 15부터는 앱이 그 줄 밑까지 그려지므로, 앱 전체(모든 화면·아래에서 올라오는 창)를 그 높이만큼 위로 올린다.
          // 글자판이 올라와 있을 때는 그 줄 높이가 0으로 오므로 두 번 올라가지 않는다.
          final nav = mq.padding.bottom;
          return ValueListenableBuilder<int>(
            valueListenable: fontStep,
            builder: (_, __, ___) {
          final s = appTextScale(mq.textScaler.scale(1)); // 휴대폰 설정 × 앱 글자 크기 (최대 1.25배)
          return ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: EdgeInsets.only(bottom: nav),
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(s),
                  padding: mq.padding.copyWith(bottom: 0),
                  viewPadding: mq.viewPadding.copyWith(bottom: (mq.viewPadding.bottom - nav).clamp(0, double.infinity)),
                ),
                // 하위 화면 왼쪽 아래 「‹ 이전」 단추 (12-10 대표님: 위까지 손 안 뻗고 이전으로)
                child: Stack(children: [child!, const BackFab()]),
              ),
            ),
          );
            },
          );
        },
        home: const Shell(),
      );
}
