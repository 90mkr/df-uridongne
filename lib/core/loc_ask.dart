// 위치 허용 — 처음 한 번 이유를 보여 주고 바로 허용 창 / 「내 정보」의 위치 사용 줄 (본부, 대표님 12-05)
// 「위치를 허용해 주세요」만 띄우고 어떻게 하는지 없던 것을 고침:
//  - 허용 창이 뜰 수 있으면 → 안드로이드 허용 창을 바로 띄움
//  - 예전에 「허용 안 함」을 눌러 더는 안 뜨면 → 니즈콕 권한 설정 화면을 바로 열고 무엇을 누를지 알려 줌
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'data.dart';
import 'nav.dart' show isIOS;
import 'theme.dart';
import 'ui.dart';

/// 지금 위치를 쓸 수 있는지
Future<bool> locationOk() async {
  if (kIsWeb) return true;
  try {
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  } catch (_) {
    return false;
  }
}

/// 위치 켜기: 허용 창 → (안 뜨면) 설정 화면
/// 아이폰(애플 심사 5.1.1, 12-15): 「허용 안 함」 뒤에 설정으로 데려가지 않는다.
/// 이미 거절해 창이 안 뜨는 경우에만, 사용자가 직접 누를 수 있는 「설정 열기」 안내를 보여 준다.
Future<bool> turnOnLocation(BuildContext context) async {
  if (kIsWeb) return true;
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (isIOS) {
        if (context.mounted) toast(context, '휴대폰 「위치 서비스」가 꺼져 있어요. 설정 → 개인정보 보호에서 켤 수 있어요');
        return false;
      }
      if (context.mounted) toast(context, '휴대폰 「위치」가 꺼져 있어요. 켜고 돌아와 주세요');
      await Geolocator.openLocationSettings();
      return false;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
      if (p == LocationPermission.always || p == LocationPermission.whileInUse) {
        myLocation(ask: false);
        return true;
      }
      if (isIOS) return false; // 방금 「허용 안 함」 — 그 결정을 그대로 둔다
    }
    if (p == LocationPermission.always || p == LocationPermission.whileInUse) {
      myLocation(ask: false);
      return true;
    }
    if (p == LocationPermission.deniedForever) {
      if (isIOS) {
        if (context.mounted) await _settingsInfo(context);
        return false;
      }
      if (context.mounted) toast(context, '「권한」 → 「위치」 → 「앱 사용 중에만 허용」을 눌러 주세요');
      await Geolocator.openAppSettings();
    }
  } catch (_) {}
  return false;
}

// 아이폰: 위치를 이미 꺼 둔 사람이 「위치 사용」 줄을 눌렀을 때만 — 설정 앱 링크는 사용자가 고르게
Future<void> _settingsInfo(BuildContext context) => showSheet(
      context,
      (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const MixTitle('위치', '꺼져 있어요', size: 17),
          const SizedBox(height: 8),
          const Text('가까운 버스·지하철·약국을 찾는 기능은 위치가 있어야 동작해요.\n위치는 설정 앱의 니즈콕 항목에서 바꿀 수 있어요.', style: TextStyle(fontSize: 13, color: kSub, height: 1.4)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Btn('닫기', h: 46, onTap: () => Navigator.pop(ctx))),
            const SizedBox(width: 10),
            Expanded(
              child: Btn('설정 열기', primary: true, h: 46, onTap: () async {
                Navigator.pop(ctx);
                await Geolocator.openAppSettings();
              }),
            ),
          ]),
        ]),
      ),
    );

/// 처음 한 번: 왜 위치가 필요한지 보여 주고 허용 (단지를 고른 뒤)
/// 아이폰(애플 심사 5.1.1, 12-15): 안내 단추는 「계속」 하나뿐이고, 창을 어떻게 닫든 바로 아이폰 허용 창으로 넘어간다.
Future<void> askLocationOnce(BuildContext context) async {
  if (kIsWeb || await locationOk()) return;
  if ((await prefGet('loc.asked')) == '1') return;
  await prefSet('loc.asked', '1');
  if (!context.mounted) return;
  if (isIOS) {
    await showSheet(
      context,
      (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const MixTitle('위치', '사용 안내', size: 17),
          const SizedBox(height: 8),
          const Text('니즈콕은 위치로 가까운 버스·지하철·약국·주차장을 찾고,\n내 차 세운 자리를 남겨요. 위치는 휴대폰 안에서만 써요.', style: TextStyle(fontSize: 13, color: kSub, height: 1.4)),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: Btn('계속', primary: true, h: 46, onTap: () => Navigator.pop(ctx))),
        ]),
      ),
    );
    try {
      final p = await Geolocator.requestPermission();
      if (p == LocationPermission.always || p == LocationPermission.whileInUse) myLocation(ask: false);
    } catch (_) {}
    return;
  }
  if (!context.mounted) return;
  await showSheet(
    context,
    (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const MixTitle('위치', '사용 허용', size: 17),
        const SizedBox(height: 8),
        const Text('니즈콕은 위치로 가까운 버스·지하철·약국·주차장을 찾고,\n내 차 세운 자리를 남겨요. 위치는 휴대폰 안에서만 써요.', style: TextStyle(fontSize: 13, color: kSub, height: 1.4)),
        const SizedBox(height: 6),
        const Text('다음 창에서 「앱 사용 중에만 허용」을 눌러 주세요.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk, height: 1.4)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Btn('나중에', h: 46, onTap: () => Navigator.pop(ctx))),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Btn('위치 허용하기', primary: true, h: 46, onTap: () async {
              Navigator.pop(ctx);
              await turnOnLocation(context);
            }),
          ),
        ]),
      ]),
    ),
  );
}
