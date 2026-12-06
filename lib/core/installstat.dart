// 설치·이용 집계 (대표님 12-06, 요청: requests/stats-1206-설치-실시간-집계.md) — 관리자 화면 needzkok.com/stats.html
// 설치·이용 집계: 첫 실행 = 설치 1건(dn_installs), 하루 첫 실행 = 이용자 1명(dn_opens).
// 개인정보 없음 — 기기마다 뜻 없는 임의 번호 하나만 쓴다. 실패해도 앱은 그대로.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Future<String> _source() async {
  if (defaultTargetPlatform != TargetPlatform.android) return '';
  try {
    final d = await PlayInstallReferrer.installReferrer;
    final raw = d.installReferrer ?? '';
    final m = RegExp(r'utm_source=([^&]+)').firstMatch(raw);
    final s = m == null ? '' : Uri.decodeComponent(m.group(1)!);
    return s.length > 40 ? s.substring(0, 40) : s;
  } catch (_) {
    return '';
  }
}

const _kVer = '0.2.3';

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
        'up': upgraded,
      });
    }

    if (p.getString(_kOpenDay) != day) {
      await db.collection('dn_opens').doc('${day}_$id').set({
        'at': fs.FieldValue.serverTimestamp(),
        'day': day,
        'p': plat,
      });
      await p.setString(_kOpenDay, day);
    }
  } catch (_) {}
}
