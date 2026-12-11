// 설치·이용 집계 (대표님 12-06, 요청: requests/stats-1206-설치-실시간-집계.md) — 관리자 화면 needzkok.com/stats.html
// 설치·이용 집계: 첫 실행 = 설치 1건(dn_installs), 하루 첫 실행 = 이용자 1명(dn_opens).
// 개인정보 없음 — 기기마다 뜻 없는 임의 번호 하나만 쓴다. 실패해도 앱은 그대로.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart' show complex;
import 'fb.dart';

const _kDev = 'dn_dev';
const _kOpenDay = 'dn_open_day';

String _rid() {
  const c = 'abcdefghijkmnpqrstuvwxyz23456789';
  final r = Random.secure();
  return List.generate(20, (_) => c[r.nextInt(c.length)]).join();
}

String _day(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

String _ref = '';

Future<String> _source() async {
  if (defaultTargetPlatform != TargetPlatform.android) return '';
  try {
    final d = await PlayInstallReferrer.installReferrer;
    final raw = d.installReferrer ?? '';
    // 12-11: 「광고 외」로 잡힌 설치가 정말 광고가 아닌지 나중에 확인할 수 있게 받은 꼬리표를 그대로 조금 남김 (개인정보 없음)
    _ref = raw.length > 200 ? raw.substring(0, 200) : raw;
    // 12-10: 구글 광고로 온 설치는 utm_source 대신 gclid 꼬리표가 붙어 와서 「알 수 없음」으로 잡히던 것
    if (raw.contains('gclid') || raw.contains('utm_medium=cpc') || raw.contains('adwords')) return 'google-ads';
    final m = RegExp(r'utm_source=([^&]+)').firstMatch(raw);
    final s = m == null ? '' : Uri.decodeComponent(m.group(1)!);
    return s.length > 40 ? s.substring(0, 40) : s;
  } catch (_) {
    return '';
  }
}

// 앱 판 번호 — 출시할 때 pubspec.yaml 의 version 과 같이 바꾼다 (12-10: 0.2.3 에 묶여 있던 것)
const _kVer = '0.2.5';

/// 앱이 아무것도 저장하기 전에 본 「이미 저장값이 있었나」 — main 맨 앞에서 [snapLaunch] 로 잡는다.
bool _hadPrefs = false;

Future<void> snapLaunch() async {
  if (kIsWeb) return;
  try {
    final p = await SharedPreferences.getInstance();
    _hadPrefs = p.getKeys().isNotEmpty;
  } catch (_) {}
}

/// main.dart 에서 앱이 뜬 뒤 logLaunch(); 로 한 번 부른다 (기다리지 않음).
Future<void> logLaunch() async {
  if (kIsWeb) return;
  try {
    if (!await fbReady()) return;
    final p = await SharedPreferences.getInstance();
    final plat = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    final day = _day(DateTime.now());

    var id = p.getString(_kDev);
    if (id == null) {
      // 이미 다른 저장값이 있으면 업데이트로 넘어온 기존 사용자 → 새 설치 숫자에서 뺀다
      final upgraded = _hadPrefs;
      id = _rid();
      await p.setString(_kDev, id);
      await db.collection('dn_installs').doc(id).set({
        'at': fs.FieldValue.serverTimestamp(),
        'day': day,
        'p': plat,
        'v': _kVer,
        'src': upgraded ? '' : await _source(),
        'ref': upgraded ? '' : _ref,
        'up': upgraded,
      });
    }

    if (p.getString(_kOpenDay) != day) {
      // 12-10: 어느 지역 이용자인지 (고른 단지 주소의 시·도 + 시·군·구, 예 「인천 연수구」) — 단지를 불러올 때까지 잠깐 기다림
      for (var i = 0; i < 12 && complex.value == null; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
      await db.collection('dn_opens').doc('${day}_$id').set({
        'at': fs.FieldValue.serverTimestamp(),
        'day': day,
        'p': plat,
        'v': _kVer,
        'sd': _region(),
      });
      await p.setString(_kOpenDay, day);
    }
  } catch (_) {}
}

String _region() {
  final w = (complex.value?.addr ?? '').trim().split(RegExp(r'\s+'));
  if (w.isEmpty || w.first.isEmpty) return '';
  final r = w.length > 1 ? '${w[0]} ${w[1]}' : w[0];
  return r.length > 20 ? r.substring(0, 20) : r;
}

/// 12-10 기능별 사용 순위: 기능 화면을 열 때 한 번 (한 기기·한 기능·하루 한 건 — 같은 날 여러 번 열어도 1)
/// 개인정보 없음: 뜻 없는 기기 번호 + 기능 이름 + 날짜만.
final _usedToday = <String>{};
Future<void> logUse(String fid) async {
  if (kIsWeb) return;
  try {
    final day = _day(DateTime.now());
    final key = '${day}_$fid';
    if (!_usedToday.add(key)) return;
    if (!await fbReady()) return;
    final p = await SharedPreferences.getInstance();
    final id = p.getString(_kDev);
    if (id == null) return;
    final f = fid.length > 20 ? fid.substring(0, 20) : fid;
    await db.collection('dn_uses').doc('${day}_${id}_$f').set({
      'at': fs.FieldValue.serverTimestamp(),
      'day': day,
      'f': f,
    });
  } catch (_) {}
}
