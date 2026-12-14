// 우리 단지 게시판 (게시판 담당: 본부, 대표님 요청 11-24)
// 같은 단지 주민끼리: 소식 · 나눔 · 자유 · 업체 추천. 파이어베이스 dn_posts (+ 댓글 dn_posts/{id}/cm)
// 목록은 사진 없이 한 줄 글로 (공지사항처럼, 대표님 11-24). 사진은 글 안에서만.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/foundation.dart';

import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/push.dart' show pingNotify;

// 게시판들 (대표님 11-25: 단체 홈페이지처럼 게시판 여러 개) — (id, 짧은 이름, 게시판 이름)
// 12-02 대표님: 아파트톡처럼 소통방 강화 — 동네 홍보 · 우리 동(몇 동 주민끼리) 게시판 더함
const kBoards = [('free', '자유', '자유게시판'), ('news', '소식', '공지·소식'), ('share', '나눔', '나눔터'), ('rec', '추천', '업체 추천'), ('promo', '홍보', '동네 홍보'), ('dong', '우리 동', '우리 동 게시판'), ('lost', '분실', '분실물')];
// 12-11 대표님: 글이 하나도 없어 당분간 게시판을 하나로 모음 — 우리 단지·우리 동네·분류는 숨기고
// 「자유게시판」(전국 하나) + 「니즈콕 소식」만. 회원이 모이면 false 로 돌려 다시 연다 (숨긴 것은 지우지 않음).
// → 12-11 저녁 대표님: 「소통방 전처럼 우리 단지 등 원래 4개로 복구」 — 다시 네 탭(우리 단지·우리 동네·전국톡·니즈콕 소식). 손님 글쓰기도 함께 꺼짐
const kOneBoard = false;
final kBoardCats = [for (final b in kBoards) (b.$1, b.$2)];
String catName(String id) => kBoards.firstWhere((c) => c.$1 == id, orElse: () => ('', '자유', '자유게시판')).$2;
String boardName(String id) => kBoards.firstWhere((c) => c.$1 == id, orElse: () => ('', '자유', '자유게시판')).$3;

// 12-10 대표님: 관리자가 쓴 글은 「디자인필」이 아니라 「니즈콕」으로 보이게
const kOfficialName = '니즈콕';
String get postName => me == null && isGuest ? guestName : isAdmin ? kOfficialName : (myName == kOfficialName || myName == '디자인필' ? '이웃' : myName);
String shownName(String n) => n == '디자인필' ? kOfficialName : n;

class Post {
  final String id, cid, cat, title, body, uid, name;
  final DateTime at;
  final List<String> photos, thumbs;
  final int comments, views, av; // 조회수 · 프로필 그림 번호(-1 = 정하지 않음)
  final Map<String, int> reacts; // 공감 (감정별 수)
  final String dong; // 우리 동 게시판: 몇 동
  final String area; // 동네 id (관리자 화면에서 지역 이름 찾기)
  final String cn; // 12-10 쓴 사람의 단지 이름 (관리자 「전체 글 보기」용, 옛 글은 빈칸)
  final bool done; // 나눔 완료
  final bool edited; // 12-11 글 수정한 적 있음 (「수정됨」 표시)
  int get reactTotal => reacts.values.fold(0, (a, b) => a + b);
  bool get isNew => DateTime.now().difference(at).inHours < 24;
  const Post({
    required this.id,
    required this.cid,
    required this.cat,
    required this.title,
    required this.body,
    required this.uid,
    required this.name,
    required this.at,
    this.photos = const [],
    this.thumbs = const [],
    this.comments = 0,
    this.views = 0,
    this.av = -1,
    this.reacts = const {},
    this.dong = '',
    this.cn = '',
    this.area = '',
    this.done = false,
    this.edited = false,
  });

  Post copy({bool? done, int? views, Map<String, int>? reacts, int? comments, String? title, String? body, List<String>? photos, List<String>? thumbs, bool? edited}) => Post(
      id: id, cid: cid, cat: cat, title: title ?? this.title, body: body ?? this.body, uid: uid, name: name, at: at, photos: photos ?? this.photos, thumbs: thumbs ?? this.thumbs,
      comments: comments ?? this.comments, views: views ?? this.views, av: av, reacts: reacts ?? this.reacts, dong: dong, cn: cn, area: area, done: done ?? this.done, edited: edited ?? this.edited);

  bool get mine => writer?.uid == uid; // 손님도 자기 글은 지울 수 있게
  Uint8List photo(int i) => base64Decode(photos.length > i ? photos[i] : thumbs[i]);

  static Post of(String id, Map<String, dynamic> d) => Post(
        id: id,
        cid: '${d['cid'] ?? ''}',
        cat: '${d['cat'] ?? 'free'}',
        title: '${d['t'] ?? ''}',
        body: '${d['b'] ?? ''}',
        uid: '${d['uid'] ?? ''}',
        name: shownName('${d['name'] ?? ''}'),
        at: (d['at'] is fs.Timestamp) ? (d['at'] as fs.Timestamp).toDate() : DateTime.now(),
        photos: [for (final x in (d['ph'] as List? ?? const [])) '$x'],
        thumbs: [for (final x in (d['th'] as List? ?? const [])) '$x'],
        comments: (d['n'] as num?)?.toInt() ?? 0,
        views: (d['v'] as num?)?.toInt() ?? 0,
        av: (d['av'] as num?)?.toInt() ?? -1,
        reacts: {for (final e in ((d['r'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num?)?.toInt() ?? 0},
        dong: '${d['dong'] ?? ''}',
        cn: '${d['cn'] ?? ''}',
        area: '${d['area'] ?? ''}',
        done: d['done'] == true,
        edited: d['ea'] != null,
      );
}

// ---------------- 프로필 그림 (12-02 대표님: 귀여운 3D 그림 10개 넘게 중에서 고름) ----------------
const kAvatarCount = 16;
String avatarPath(int i) => 'assets/art/av_${(i % kAvatarCount).toString().padLeft(2, '0')}.png';
// 고르지 않은 사람(옛 글 포함)은 이름·아이디로 정해진 그림 하나
int avatarOf(int av, String uid) => av >= 0 ? av % kAvatarCount : (uid.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0x7fffffff)) % kAvatarCount;
final myAvatarTick = ValueNotifier<int>(-1);
Future<int> myAvatar() async {
  if (myAvatarTick.value >= 0) return myAvatarTick.value;
  final v = int.tryParse(await prefGet('board.av') ?? '') ?? -1;
  myAvatarTick.value = v;
  return v;
}

Future<void> setMyAvatar(int i) async {
  myAvatarTick.value = i;
  await prefSet('board.av', '$i');
}

// 우리 동 (몇 동인지) — 「우리 동 게시판」은 이 동 글만
Future<String> myDong(Complex c) async => await prefGet('board.dong.${c.id}') ?? '';
Future<void> setMyDong(Complex c, String d) => prefSet('board.dong.${c.id}', d);

// ---------------- 공감 (감정 아이콘) ----------------
// (id, 이름, 그림) — 멍냥 소통방 감정 그림을 함께 씀
const kReacts = [('like', '좋아요', 'rx_love'), ('lol', '웃겨요', 'rx_lol'), ('wow', '놀라워요', 'rx_wow'), ('sad', '슬퍼요', 'rx_sad'), ('cheer', '응원해요', 'rx_cheer')]; // 12-05 대표님: 반려동물 그림은 감정이 안 보여 → 만화식 표정 얼굴

class Comment {
  final String id, body, uid, name;
  final DateTime at;
  final int av;
  const Comment(this.id, this.body, this.uid, this.name, this.at, [this.av = -1]);
}

String agoText(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return '방금';
  if (d.inMinutes < 60) return '${d.inMinutes}분 전';
  if (d.inHours < 24) return '${d.inHours}시간 전';
  if (d.inDays < 7) return '${d.inDays}일 전';
  return '${t.month}.${t.day}';
}

final boardTick = ValueNotifier<int>(0);

// 게시판 두 층 (대표님 11-25): 우리 단지(같은 단지끼리) · 우리 동네(동네 id 하나 — 아파트·주택 주민 함께)
// 동네 글은 cid 를 「a_<동네id>」로 저장한다 (규칙·색인 바꾸지 않고 같은 dn_posts 에)
// 12-02: 세 번째 층 「전국톡」 — 전국 이용자 모두 (cid 「all」)
String boardKey(Complex c, bool town, {bool nation = false}) => nation ? 'all' : town ? 'a_${c.areaId}' : c.id;
bool hasTownBoard(Complex c) => c.areaId.isNotEmpty;

// 12-14 대표님(사용량): 한 번 열 때 글을 최대 300개 읽던 것 → 최신 kPostPage 개씩 나눠 읽고, 아래 「더 보기」로 다음 묶음
// (파이어베이스는 꺼내 온 글 하나하나를 1번으로 셈 — 글이 쌓이면 열 때마다 300번씩 나가던 것)
// 「cid + at 최신순」 색인이 없으면(만들기 전) 예전 방식으로 받아 화면이 비지 않게 한다.
const kPostPage = 30;
bool _noIndex = false;

Future<List<Post>> postsOf(Complex c, {bool town = false, bool nation = false, int limit = kPostPage, DateTime? before}) async {
  if (!await fbReady()) return const [];
  if (town && !nation && !hasTownBoard(c)) return const [];
  final key = boardKey(c, town, nation: nation);
  if (!_noIndex) {
    try {
      fs.Query<Map<String, dynamic>> q = db.collection('dn_posts').where('cid', isEqualTo: key).orderBy('at', descending: true);
      if (before != null) q = q.startAfter([fs.Timestamp.fromDate(before)]);
      final r = await q.limit(limit).get();
      return [for (final d in r.docs) Post.of(d.id, d.data())];
    } catch (e) {
      debugPrint('게시판 최신순 읽기 실패 (색인 없음?) → 예전 방식: $e');
      _noIndex = true;
    }
  }
  try {
    // 색인 없이: 단지(또는 동네)로만 거르고 시간 순은 앱에서 (예전 방식 — 색인이 생기면 쓰지 않음)
    if (before != null) return const [];
    final q = await db.collection('dn_posts').where('cid', isEqualTo: key).limit(300).get();
    final l = [for (final d in q.docs) Post.of(d.id, d.data())]..sort((a, b) => b.at.compareTo(a.at));
    return l;
  } catch (e) {
    debugPrint('게시판 읽기 실패: $e');
    return const [];
  }
}

Future<String?> writePost({required Complex c, bool town = false, bool nation = false, String dong = '', required String cat, required String title, required String body, required List<Uint8List> photos, required List<Uint8List> thumbs}) async {
  final u = writer;
  if (u == null) return '로그인이 필요해요';
  if (u.isAnonymous && !(kOneBoard && nation && cat == 'free')) return '로그인이 필요해요'; // 손님은 자유게시판만
  if (!await fbReady()) return '서버에 연결하지 못했어요';
  try {
    final doc = <String, dynamic>{
      'cid': boardKey(c, town, nation: nation),
      'area': c.areaId,
      'cat': cat,
      't': title,
      'b': body,
      'uid': u.uid,
      'name': postName,
      'at': fs.FieldValue.serverTimestamp(),
      'n': 0,
      'done': false,
      'ph': [for (final p in photos) base64Encode(p)],
      'th': [for (final p in thumbs) base64Encode(p)],
      'av': await myAvatar(),
      'dong': dong,
      'v': 0,
      'cn': c.name.length > 40 ? c.name.substring(0, 40) : c.name,
    };
    // 새 칸(프로필 그림·동·조회수) 규칙이 아직 게시 전이면 옛 모양으로 한 번 더 (12-02)
    fs.DocumentReference<Map<String, dynamic>> ref;
    try {
      ref = await db.collection('dn_posts').add(doc);
    } catch (_) {
      if (cat == 'promo' || cat == 'dong') rethrow;
      ref = await db.collection('dn_posts').add(doc..remove('av')..remove('dong')..remove('v')..remove('cn'));
    }
    pingNotify(ref.path); // 바로 알림 (11-28)
    boardTick.value++;
    return null;
  } catch (e) {
    return cat == 'promo' || cat == 'dong' ? '이 게시판은 준비 중이에요. 잠시 뒤 다시 올려 주세요' : '올리지 못했어요';
  }
}

Future<bool> deletePost(Post p) async {
  try {
    await db.collection('dn_posts').doc(p.id).delete();
    boardTick.value++;
    return true;
  } catch (_) {
    return false;
  }
}

// 12-11 대표님: 글 수정 — 쓴 사람(또는 관리자)이 제목·내용·사진만 고침. 조회수·댓글·공감은 그대로
Future<(Post?, String?)> updatePost(Post p, {required String title, required String body, required List<Uint8List> photos, required List<Uint8List> thumbs}) async {
  if (writer == null) return (null, '로그인이 필요해요');
  if (!await fbReady()) return (null, '서버에 연결하지 못했어요');
  final ph = [for (final x in photos) base64Encode(x)], th = [for (final x in thumbs) base64Encode(x)];
  try {
    await db.collection('dn_posts').doc(p.id).update({'t': title, 'b': body, 'ph': ph, 'th': th, 'ea': fs.FieldValue.serverTimestamp()});
    boardTick.value++;
    return (p.copy(title: title, body: body, photos: ph, thumbs: th, edited: true), null);
  } catch (e) {
    final code = e is fs.FirebaseException ? ' (${e.code})' : '';
    return (null, '고치지 못했어요$code');
  }
}

Future<bool> setDone(Post p, bool v) async {
  try {
    await db.collection('dn_posts').doc(p.id).update({'done': v});
    boardTick.value++;
    return true;
  } catch (_) {
    return false;
  }
}

// 조회수: 12-09 대표님 — 동네 이야기가 아직 한산해서 당분간 모든 글(내 글 포함)이 열 때마다 +1
// 다시 「한 휴대폰에서 한 글은 한 번만」으로 돌리려면 everyClick 을 false 로
const everyClick = true;
Future<Post> countView(Post p) async {
  final k = 'board.seen.${p.id}';
  if (!everyClick && await prefGet(k) != null) return p;
  try {
    await db.collection('dn_posts').doc(p.id).update({'v': fs.FieldValue.increment(1)});
    await prefSet(k, '1');
    return p.copy(views: p.views + 1);
  } catch (_) {
    return p;
  }
}

// 공감: 한 사람이 한 글에 하나 (다른 걸 누르면 바꿈, 같은 걸 다시 누르면 취소)
Future<String> myReact(Post p) async => await prefGet('board.react.${p.id}') ?? '';
Future<Post?> toggleReact(Post p, String key) async {
  if (me == null) return null;
  final old = await myReact(p);
  final r = Map<String, int>.of(p.reacts);
  try {
    final ref = db.collection('dn_posts').doc(p.id);
    if (old.isNotEmpty) {
      await ref.update({'r.$old': fs.FieldValue.increment(-1)});
      r[old] = ((r[old] ?? 1) - 1).clamp(0, 1 << 30);
    }
    if (old != key) {
      await ref.update({'r.$key': fs.FieldValue.increment(1)});
      r[key] = (r[key] ?? 0) + 1;
    }
    await prefSet('board.react.${p.id}', old == key ? '' : key);
    boardTick.value++;
    return p.copy(reacts: r);
  } catch (_) {
    return null;
  }
}

Future<List<Comment>> commentsOf(Post p) async {
  try {
    final q = await db.collection('dn_posts').doc(p.id).collection('cm').limit(200).get();
    final l = [
      for (final d in q.docs)
        Comment(d.id, '${d.data()['b'] ?? ''}', '${d.data()['uid'] ?? ''}', shownName('${d.data()['name'] ?? ''}'),
            (d.data()['at'] is fs.Timestamp) ? (d.data()['at'] as fs.Timestamp).toDate() : DateTime.now(), (d.data()['av'] as num?)?.toInt() ?? -1),
    ]..sort((a, b) => a.at.compareTo(b.at));
    return l;
  } catch (_) {
    return const [];
  }
}

/// 손님(비회원)도 쓸 수 있는 글인지 — 게시판을 하나로 모은 동안의 자유게시판
bool guestOk(Post p) => kOneBoard && p.cid == 'all' && p.cat == 'free';

Future<String?> addComment(Post p, String body) async {
  final u = writer;
  if (u == null) return '로그인이 필요해요';
  if (u.isAnonymous && !guestOk(p)) return '로그인이 필요해요';
  try {
    final ref = db.collection('dn_posts').doc(p.id);
    final cm = <String, dynamic>{'b': body, 'uid': u.uid, 'name': postName, 'at': fs.FieldValue.serverTimestamp(), 'av': await myAvatar()};
    fs.DocumentReference<Map<String, dynamic>> cref;
    try {
      cref = await ref.collection('cm').add(cm);
    } catch (_) {
      cref = await ref.collection('cm').add(cm..remove('av'));
    }
    pingNotify(cref.path); // 바로 알림 (11-28)
    try {
      // ca: 마지막 댓글 시각 — 서버가 「내 글 댓글」 알림을 찾을 때 씀
      await ref.update({'n': fs.FieldValue.increment(1), 'ca': fs.FieldValue.serverTimestamp()});
    } catch (_) {
      await ref.update({'n': fs.FieldValue.increment(1)});
    }
    boardTick.value++;
    return null;
  } catch (_) {
    return '댓글을 남기지 못했어요';
  }
}

Future<bool> deleteComment(Post p, Comment c) async {
  try {
    final ref = db.collection('dn_posts').doc(p.id);
    await ref.collection('cm').doc(c.id).delete();
    await ref.update({'n': fs.FieldValue.increment(-1)});
    boardTick.value++;
    return true;
  } catch (_) {
    return false;
  }
}

// 신고: 관리자에게 (사장님 신고와 같은 dn_reqs 에 넣지 않고 따로)
Future<bool> reportPost(Post p, String why) async {
  final u = me;
  if (u == null || !await fbReady()) return false;
  try {
    await db.collection('dn_post_reports').add({'pid': p.id, 'cid': p.cid, 'why': why, 'uid': u.uid, 'at': fs.FieldValue.serverTimestamp()});
    return true;
  } catch (_) {
    return false;
  }
}

// 12-10 관리자 「전체 글 보기」: 전국 모든 단지·동네·전국톡 글 최신순 (니즈콕 소식 제외)
Future<List<Post>> allPostsForAdmin() async {
  if (!await fbReady()) return const [];
  try {
    final q = await db.collection('dn_posts').orderBy('at', descending: true).limit(200).get();
    return [for (final d in q.docs) Post.of(d.id, d.data())].where((p) => p.cid != 'nk_news').toList();
  } catch (e) {
    debugPrint('전체 글 읽기 실패: $e');
    return const [];
  }
}
