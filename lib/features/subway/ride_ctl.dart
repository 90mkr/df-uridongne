// 「가는 중」 켜기·끄기·맞추기 (12-24). 안드로이드: 알림 서비스(tool/ride/RideService.kt)가 주인이고 앱은 그 상태를 읽어 보여 줌.
// 아이폰: 앱이 내릴 때 알림을 미리 걸어 둠. 웹: 화면에서만.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/data.dart' show prefGet, prefSet;
import '../../core/notify.dart';
import 'ride.dart';

/// 「지하철 안내 시작」 켜고 끄는 스위치 — 0.3.3 부터 켬 (대표님 12-31 「업데이트 뜨면 바로 지하철알림버전으로」).
/// 끄려면 defaultValue 를 false 로: 단추·아래 한 줄·안드로이드 알림 서비스와 권한(tool/patch_ride.py 가 이 줄을 읽음)이 함께 빠짐.
const _ride = bool.fromEnvironment('RIDE', defaultValue: true);

/// 아이폰은 고정 알림이 없고 시험도 안 해 아직 끔 (1-1)
bool get kRideGuide => _ride && (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS);

const _ch = MethodChannel('dongne/ride');
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

int rideSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// 지금 안내 중인 것 (없으면 null) — 값이 바뀌거나 시간이 흐르면 다시 그림
final rideNow = ValueNotifier<Ride?>(null);

/// 5초마다 오르는 값 (남은 시간 다시 그리기)
final rideTick = ValueNotifier<int>(0);
Timer? _t;
int _hold = 0; // 방금 누른 것이 서비스에 저장되기 전 옛 상태로 되돌아가지 않게

void _watch() {
  _t ??= Timer.periodic(const Duration(seconds: 2), (_) => rideRefresh());
}

/// 켜져 있는 안내를 읽어 옴 (앱을 켤 때 · 2초마다)
Future<void> rideRefresh() async {
  if (!kRideGuide) return;
  if (_android) {
    if (rideSec() < _hold) {
      rideTick.value++;
      return;
    }
    try {
      final s = await _ch.invokeMethod<String>('get');
      if (rideSec() < _hold) return;
      rideNow.value = Ride.parse(s);
    } catch (_) {}
  } else if (rideNow.value == null) {
    rideNow.value = Ride.parse(await prefGet('subway.ride'));
  }
  final r = rideNow.value;
  if (r == null) {
    _t?.cancel();
    _t = null;
    return;
  }
  _watch();
  if (!_android) {
    final n = r.resolve(rideSec());
    if (n.phase == RidePhase.done && rideSec() - n.arrive > 90) {
      await rideStop();
      return;
    }
  }
  rideTick.value++;
}

/// 안내 시작. 돌려주는 값: 알림을 띄울 수 있나
Future<bool> rideStart(Ride r) async {
  final ok = kIsWeb ? false : await askNotePermission();
  _hold = rideSec() + 2;
  rideNow.value = r;
  if (_android) {
    try {
      await _ch.invokeMethod('start', {'json': r.toJsonText()});
    } catch (_) {}
  }
  await _keep();
  _watch();
  return ok;
}

Future<void> _keep() async {
  if (_android) return;
  final r = rideNow.value;
  await prefSet('subway.ride', r?.toJsonText() ?? '');
  if (_ios) await _iosNotes(r);
}

// 아이폰: 구간마다 「다음 역이에요」「지금 내리세요」 두 개를 정해진 때에 (앱을 꺼도 울림)
Future<void> _iosNotes(Ride? r) async {
  for (var k = 0; k < 12; k++) {
    await cancelNote(7230 + k);
  }
  if (r == null) return;
  final p = r.picks();
  for (var i = r.from; i < p.length && i < 6; i++) {
    final l = r.legs[i];
    final fin = i == r.legs.length - 1;
    final stop = stn(l.stops.last), next = fin ? '' : ' (${r.legs[i + 1].line} 갈아타기)';
    DateTime at(int s) => DateTime.fromMillisecondsSinceEpoch(s * 1000);
    await scheduleNote(7230 + i * 2, at(r.time(i, p[i], l.last - 1)), '다음 역이 $stop이에요$next', '내릴 준비 하세요', channel: 'ride_alert', channelName: '지하철 내릴 때 알림');
    await scheduleNote(7231 + i * 2, at(r.time(i, p[i], l.last) - 30), '이번 역은 $stop이에요$next', fin ? '지금 내리세요' : '지금 내려서 갈아타세요', channel: 'ride_alert', channelName: '지하철 내릴 때 알림');
  }
}

Future<void> _act(String m, Map<String, int> a) async {
  _hold = rideSec() + 2;
  rideTick.value++;
  if (_android) {
    try {
      await _ch.invokeMethod(m, a);
    } catch (_) {}
  }
  await _keep();
}

/// 「지금 이 역」 (j=0 이면 「지금 탔어요」)
Future<void> rideAt(int i, int j) async {
  rideNow.value?.at(i, j, rideSec());
  await _act('at', {'i': i, 'j': j});
}

/// 놓쳤어요·다음 열차
Future<bool> rideMiss(int i) async {
  final ok = rideNow.value?.miss(i, rideSec()) ?? false;
  if (ok) await _act('miss', {'i': i});
  return ok;
}

/// 통째로 바꿔 넣기 (되돌리기 · 앞 열차)
Future<void> rideSet(Ride r) async {
  _hold = rideSec() + 2;
  rideNow.value = r;
  rideTick.value++;
  if (_android) {
    try {
      await _ch.invokeMethod('set', {'json': r.toJsonText()});
    } catch (_) {}
  }
  await _keep();
}

Future<void> rideStop() async {
  _hold = rideSec() + 2;
  rideNow.value = null;
  if (_android) {
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
  }
  await _keep();
}
