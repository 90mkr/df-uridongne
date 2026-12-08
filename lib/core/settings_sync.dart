// 설정 백업 (본부 방만 고침, 대표님 11-26 「아이콘 배치 등 설정을 저장하려면」)
// 로그인 없이도 설정은 이 휴대폰에 그대로 저장. 로그인해 있으면 서버(dn_my/…/app.settings)에도 저절로 백업되고,
// 다시 깔거나 새 휴대폰에서 로그인하면 우리 단지·홈 배치(크게 보기/아이콘·순서·켜고 끄기)와 _keep 의 내 설정(기념일·알람·우리 아이·즐겨찾기 등)이 되살아난다.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'data.dart';
import 'fb.dart';
import 'home_layout.dart';
import 'mydata.dart';

const _key = 'app.settings';

// 11-30 대표님 「다시 로그인하면 다 딸려오나」 — 홈 배치·우리 집 말고도, 내가 넣어 둔 것들을 같이 백업
// (휴대폰마다 다른 것 — 알림 허락·주차 사진·푸시 표시 등 — 은 뺌. 로또 번호는 따로 백업 중)
const _keep = [
  'anniv.list', 'alarm.list', 'school.mine', 'school.classes', 'pet.kids', 'pet.weights', 'pet.walk', 'pet.lost.alert',
  'bus.pinned', 'bus.favRoutes', 'bus.goApp', 'gas.fuel', 'gas.radius', 'charger.plugs', 'roulette.foods',
  'postcode.addrs', 'benefit.me', 'weather.alarm', 'weather.alarmTime', 'board.blocked', // 주차 위치는 개인정보처리방침대로 휴대폰에만
];
Timer? _later;
String? _lastUid;
bool _started = false;

Future<void> startSettingsSync() async {
  if (_started) return;
  _started = true;
  await fbReady();
  homeLayoutSaved = (_) => _push();
  prefChanged = (k) {
    if (!_keep.contains(k) || me == null) return;
    _later?.cancel();
    _later = Timer(const Duration(seconds: 3), _push); // 여러 번 바뀌어도 한 번만 올림
  };
  complex.addListener(_push);
  authTick.addListener(_onAuth);
  _onAuth();
}

Future<Map<String, dynamic>> _now() async {
  final prefs = <String, String>{};
  for (final k in _keep) {
    final v = await prefGet(k);
    if (v != null && v.isNotEmpty && v.length < 200000) prefs[k] = v;
  }
  return {'home': homeLayoutJson(), if (complex.value != null) 'complex': complex.value!.toJson(), 'prefs': prefs};
}

Future<void> _push() async {
  if (me == null) return;
  putMine(_key, await _now());
}

/// 서버에 백업된 것 되살리기 — 이 휴대폰에 이미 있는 값은 덮지 않음 (처음 로그인이면 서버 것이 우선)
Future<void> _restorePrefs(Map v, bool first) async {
  final p = v['prefs'];
  if (p is! Map) return;
  final keep = prefChanged;
  prefChanged = null;
  for (final e in p.entries) {
    final k = '${e.key}';
    if (!_keep.contains(k)) continue;
    final mine = await prefGet(k);
    if (first || mine == null || mine.isEmpty) await prefSet(k, '${e.value}');
  }
  prefChanged = keep;
}

Future<void> _onAuth() async {
  final u = me;
  if (u == null) {
    _lastUid = null;
    return;
  }
  if (_lastUid == u.uid) return;
  _lastUid = u.uid;
  try {
    final v = await loadMine(_key);
    // 이 휴대폰에서 아직 손대지 않았거나 이 계정으로 처음 로그인했으면 → 서버 설정으로 되살리기
    final first = (await prefGet('my.restored.${u.uid}')) != '1';
    if (v is Map && (first || !homeLayoutTouched)) {
      if (v['home'] is Map) await applyHomeLayout(v['home'] as Map);
      final c = Complex.fromJson(v['complex']);
      if (c != null && (first || complex.value == null)) await setComplex(c);
      await _restorePrefs(v, first);
      await prefSet('my.restored.${u.uid}', '1');
    } else {
      if (v is Map) await _restorePrefs(v, false); // 홈은 이미 손댔어도, 비어 있는 것은 채움
      await prefSet('my.restored.${u.uid}', '1');
      _push(); // 서버에 없으면 지금 설정을 올림
    }
  } catch (e) {
    debugPrint('settings sync: $e');
  }
}
