// 12-31 애플 심사 2.3.6: 복권 정보가 있으면 「도박」 등급 → 아이폰 앱에서는 복권을 어디에도 두지 않는다
import 'package:dongne/features/registry.dart';
import 'package:dongne/features/subway/ride_ctl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('아이폰에는 복권이 없다', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(featureById('lotto'), isNull);
    expect(features.any((f) => f.id == 'lotto'), isFalse);
    expect(features.length, allFeatures.length - 1);
  });

  test('안드로이드에는 복권이 그대로 있다', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(featureById('lotto'), isNotNull);
  });

  test('지하철 안내 알림은 꺼져 있다', () => expect(kRideGuide, isFalse));
}
