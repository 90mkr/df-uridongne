// 휴대폰 알림 받기 (본부 방만 고침) — 파이어베이스 메시징 「주제」 구독
// 게시판 알림 고르기 (대표님 11-25): 게시판·범위마다 켜고 끄기. 처음엔 공지·소식만 켜짐.
//   주제 이름: dn_b_<게시판키>_<분류>  (게시판키 = 단지 id 또는 a_<동네id>)
//             dn_u_<회원id>            (내 글에 댓글)
// 보내는 쪽은 서버(깃허브 「알림 보내기」)가 새 글을 보고 그 주제로 보낸다.
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'data.dart';
import 'fb.dart';
import 'keys.dart';

// 게시판 분류 (board/data.dart 의 kBoards 와 같게)
const kPushCats = ['news', 'share', 'free', 'rec', 'promo', 'dong', 'lost'];

String _safe(String s) => s.replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');

String boardTopic(String boardKey, String cat) => _safe('dn_b_${boardKey}_$cat');
String userTopic(String uid) => _safe('dn_u_$uid');
// 비 오기 전 알림 (12-10): 동네(시군구) 단위 — 서버가 매시 그 동네 예보를 보고 하루 한 번 보냄 (collector/rain_push.py)
String rainTopic(String areaId) => _safe('dn_rain_$areaId');

// 기본값: 공지·소식만 켜짐, 내 글 댓글 켜짐
bool defaultOn(String key) => key.endsWith('.news') || key == 'mycomment';

Future<bool> pushOn(String key) async {
  final v = await prefGet('push.$key');
  return v == null ? defaultOn(key) : v == '1';
}

Future<bool> _ready() async {
  if (kIsWeb || const bool.fromEnvironment('SHOT')) return false; // 스크린샷 촬영 때는 알림 허용 창을 띄우지 않음
  if (!await fbReady()) return false;
  try {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus != AuthorizationStatus.denied;
  } catch (_) {
    return false;
  }
}

Future<void> setPush(String key, String topic, bool on) async {
  await prefSet('push.$key', on ? '1' : '0');
  if (!await _ready()) return;
  try {
    if (on) {
      await FirebaseMessaging.instance.subscribeToTopic(topic);
    } else {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
    }
  } catch (_) {}
}

// 단지를 고르거나 앱을 켤 때: 저장된 켜기/끄기대로 다시 구독 (단지가 바뀌면 옛 단지 주제는 끔)
Future<void> syncPush(Complex c, [List<String> cats = kPushCats]) async {
  if (!await _ready()) return;
  final prev = await prefGet('push.complex') ?? '';
  final keys = <String>[if (!c.isHome) c.id, if (c.areaId.isNotEmpty) 'a_${c.areaId}'];
  try {
    if (prev.isNotEmpty && prev != c.id) {
      for (final k in prev.split('|')) {
        for (final cat in cats) {
          await FirebaseMessaging.instance.unsubscribeFromTopic(boardTopic(k, cat));
        }
      }
    }
    for (final k in keys) {
      final scope = k.startsWith('a_') ? 'town' : 'complex';
      for (final cat in cats) {
        final on = await pushOn('$scope.$cat');
        final t = boardTopic(k, cat);
        on ? await FirebaseMessaging.instance.subscribeToTopic(t) : await FirebaseMessaging.instance.unsubscribeFromTopic(t);
      }
    }
    // 비 오기 전 알림 — 동네가 바뀌면 옛 동네 주제는 끔
    final prevArea = await prefGet('push.rainArea') ?? '';
    if (prevArea.isNotEmpty && prevArea != c.areaId) await FirebaseMessaging.instance.unsubscribeFromTopic(rainTopic(prevArea));
    if (c.areaId.isNotEmpty) {
      await pushOn('rain') ? await FirebaseMessaging.instance.subscribeToTopic(rainTopic(c.areaId)) : await FirebaseMessaging.instance.unsubscribeFromTopic(rainTopic(c.areaId));
      await prefSet('push.rainArea', c.areaId);
    }
    final u = me;
    if (u != null) {
      final t = userTopic(u.uid);
      await pushOn('mycomment') ? await FirebaseMessaging.instance.subscribeToTopic(t) : await FirebaseMessaging.instance.unsubscribeFromTopic(t);
    }
    // 관리자: 오류·개선 의견이 들어오면 바로 알림 (대표님 11-28)
    isAdmin ? await FirebaseMessaging.instance.subscribeToTopic('dn_admin') : await FirebaseMessaging.instance.unsubscribeFromTopic('dn_admin');
    await prefSet('push.complex', keys.join('|'));
  } catch (_) {}
}

/// 글·댓글·의견을 올린 직후 「중간 다리」에 알림을 부탁 (다리가 문서를 직접 확인하고 보냄). 실패해도 그냥 넘어감
void pingNotify(String docPath) {
  if (kDataProxy.isEmpty) return;
  http.post(Uri.parse('$kDataProxy/notify?doc=${Uri.encodeQueryComponent(docPath)}'), headers: const {'X-App': 'dongne'}).timeout(const Duration(seconds: 15)).then((_) {}, onError: (_) {});
}
