// 우리 단지 게시판 화면: 위 분류 칸 · 한 줄 목록(사진 없이) · 글쓰기 · 글 보기(사진·댓글)
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/feature.dart';
import '../../core/feedback.dart';
import '../../core/icons.dart';
import '../../features/registry.dart' show featureById;
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'fun.dart';
import 'news.dart';
import 'noti.dart';
import '../../core/back_nav.dart';

class BoardPage extends StatefulWidget {
  final Complex c;
  final String cat;
  final bool town; // 처음부터 「우리 동네」 칸
  const BoardPage({super.key, required this.c, this.cat = '', this.town = false});
  @override
  State<BoardPage> createState() => _BoardPageState();
}

// 12-02 대표님: 아파트톡처럼 — 세 층(우리 단지 · 우리 동네 · 전국톡) · 분류 알약 · 전체 N개 · 두 보기 · 조회·공감·댓글 수
class _BoardPageState extends State<BoardPage> {
  late String cat = kOneBoard ? '' : widget.cat; // '' = 전체
  late int scope = kOneBoard ? 2 : widget.c.isHome || widget.town ? 1 : 0; // 0 단지 · 1 동네 · 2 전국
  List<Post>? all;
  List<Post> extra = const []; // 글이 적을 때 아래에 잇는 전국톡 인기 글
  bool more = false; // 더 읽을 글이 남았는지 (12-14 나눠 읽기)
  bool moreBusy = false;
  DateTime? lastAt; // 지금까지 받은 글 중 가장 오래된 시각
  bool preview = true; // 본문 몇 줄 미리보기 (12-11 기본)
  List<Post> news = const []; // 니즈콕 소식 — 「전체」에 같이 (12-11 대표님)
  String dong = '';
  String get townName => widget.c.area?.name.split('/').first ?? '우리 동네';
  bool get town => scope == 1;
  bool get nation => scope == 2;

  @override
  void initState() {
    super.initState();
    boardTick.addListener(_load);
    authTick.addListener(_load);
    blockTick.addListener(_load);
    () async {
      preview = await prefGet('board.view') != 'l'; // 12-11 대표님: 기본은 내용 몇 줄 보이는 방명록식
      dong = await myDong(widget.c);
      if (kOneBoard || (widget.c.isHome && !hasTownBoard(widget.c))) scope = 2;
      _load();
    }();
  }

  @override
  void dispose() {
    boardTick.removeListener(_load);
    authTick.removeListener(_load);
    blockTick.removeListener(_load);
    super.dispose();
  }

  void _pick(String id) async {
    if (id == 'dong' && dong.isEmpty) {
      final d = await _askDong(context, widget.c);
      if (!mounted) return;
      if (d == null) {
        // 12-19 수정 지시서 2-8: 동 번호 창을 그냥 닫으면 전체로 되돌림 (이전 거르기 이름·숫자가 남아 헷갈리지 않게)
        setState(() => cat = '');
        return;
      }
      dong = d;
    }
    setState(() => cat = id);
  }

  Future<void> _load() async {
    final sc = scope;
    final l = await postsOf(widget.c, town: sc == 1, nation: sc == 2);
    final b = await blockedUids(); // 차단한 이웃 글은 안 보임 (대표님 11-28)
    final nw = await newsList(fresh: true);
    var ex = <Post>[];
    if (sc < 2 && l.length < 8) {
      // 단지·동네 글이 적으면 빈 화면 대신 전국톡 인기 글을 이어 보여 줌 (최근 2주, 공감·댓글 많은 순)
      final n = await postsOf(widget.c, nation: true);
      final since = DateTime.now().subtract(const Duration(days: 14));
      ex = n.where((p) => !b.contains(p.uid) && p.at.isAfter(since)).toList()
        ..sort((a, x) => (x.reactTotal * 2 + x.comments + x.views ~/ 10).compareTo(a.reactTotal * 2 + a.comments + a.views ~/ 10));
      ex = ex.take(5).toList();
    }
    if (mounted && sc == scope) {
      setState(() {
        all = l.where((p) => !b.contains(p.uid)).toList();
        news = nw;
        extra = ex;
        more = l.length >= kPostPage;
        lastAt = l.isEmpty ? null : l.last.at;
      });
    }
  }

  // 아래 「더 보기」: 다음 묶음만 읽어 붙임 (12-14 사용량 — 처음부터 다 읽지 않게)
  Future<void> _more() async {
    if (moreBusy || lastAt == null) return;
    final sc = scope;
    setState(() => moreBusy = true);
    final l = await postsOf(widget.c, town: sc == 1, nation: sc == 2, before: lastAt);
    final b = await blockedUids();
    if (!mounted || sc != scope) return;
    setState(() {
      final ids = {for (final p in all ?? const <Post>[]) p.id};
      all = [...?all, ...l.where((p) => !b.contains(p.uid) && !ids.contains(p.id))];
      more = l.length >= kPostPage;
      if (l.isNotEmpty) lastAt = l.last.at;
      moreBusy = false;
    });
  }

  Future<void> _write() async {
    // 로그인 + 이메일 가입이면 메일 인증 확인 (대표님 11-28)
    if (!await (kOneBoard && nation ? canWriteGuest(context) : canWrite(context)) || !mounted) return; // 12-11 자유게시판은 비회원도
    await Navigator.push(context, MaterialPageRoute(builder: (_) => _WritePage(c: widget.c, town: town, nation: nation, cat: cat.isEmpty ? 'free' : cat)));
  }

  void _open(Post p) => Navigator.push(context, MaterialPageRoute(builder: (_) => PostReadPage(p: p)));

  List<(String, String)> get _cats => [('', '전체'), for (final b in kBoardCats) if (!(nation && (b.$1 == 'dong' || b.$1 == 'news'))) b];

  @override
  Widget build(BuildContext context) {
    final l = (all ?? const <Post>[]).where((p) => cat.isEmpty || (p.cat == cat && (cat != 'dong' || p.dong == dong))).toList();
    // 12-11 대표님: 니즈콕 소식(관리자 글)도 「전체」에는 단지·동네·전국톡 어디서나 같이 나오게
    if (cat.isEmpty && news.isNotEmpty) {
      final ids = {for (final p in l) p.id};
      l
        ..addAll(news.where((p) => !ids.contains(p.id)))
        ..sort((a, b) => b.at.compareTo(a.at));
    }
    final scopes = kOneBoard ? [(2, '자유게시판'), (3, '니즈콕 소식')] : [if (!widget.c.isHome) (0, '우리 단지'), if (hasTownBoard(widget.c)) (1, '우리 동네'), (2, '전국톡'), (3, '니즈콕 소식')]; // 12-11 대표님: 재미코너 탭 자리를 니즈콕 소식으로 (재미코너는 위 오른쪽 단추)
    final band = switch (scope) {
      0 => ('${widget.c.name} 주민', '에게만 보이는 공간이에요'),
      1 => ('$townName 이웃', '과 함께 보는 공간이에요'),
      _ => ('전국 니즈콕 이웃', '이 함께 보는 공간이에요'),
    };
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
         // 하단바 칸일 때 왼쪽에 붙지 않게 (대표님 11-28)
        actions: [
          // 12-12 대표님: 위 재미코너 단추 뺌 (재미는 생활 도구에서)
          IconButton(tooltip: '내 프로필 그림', icon: const _MyAvatar(size: 28), onPressed: () => pickAvatar(context)),
          IconButton(
            tooltip: '알림 설정',
            icon: const _RingBell(size: 30), // 12-05 대표님: 홈과 같은 입체 종
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoardNotiPage(c: widget.c))),
          ),
        ],
        automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('동네 이야기'),
      ),
      floatingActionButton: scope == 3
          ? (isAdmin ? const NewsWriteFab() : null)
          : FloatingActionButton(
        onPressed: _write,
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        child: const Icon(Icons.edit_rounded, size: 24),
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 12-03 대표님: 굵은 글씨+두꺼운 밑줄은 정신없음 → 가는 선 가로 탭, 칸 폭 똑같이 · 네 번째 「재미코너」
        // 12-09 대표님: 글자+밑줄 말고 테두리 있는 상자 탭으로
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 8, kPad, 0),
          child: ValueListenableBuilder<int>(
            valueListenable: newsTick,
            builder: (_, __, ___) => FutureBuilder<bool>(
              future: newsList().then(newsUnseen),
              builder: (_, u) => BoxTabs(
            badges: {if (u.data == true && scope != 3) scopes.indexWhere((x) => x.$1 == 3)},
            labels: [for (final (_, label) in scopes) label],
            on: scopes.indexWhere((x) => x.$1 == scope).clamp(0, scopes.length - 1).toInt(),
            height: 42,
            fontSize: 14.5,
            onTap: (i) {
              final v = scopes[i].$1;
              if (scope == v) return;
              setState(() {
                scope = v;
                if (v == 3) return;
                all = null;
                extra = const [];
                if (v == 2 && (cat == 'dong' || cat == 'news')) cat = '';
              });
              if (v != 3) _load();
            },
          ),
            ),
          ),
        ),
        if (scope == 3) const Expanded(child: NewsTab()),
        if (scope != 3)
        Container(
          color: Colors.white, // 고른 탭(흰 바탕)과 이어지게 (12-09 상자 탭)
          padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 4),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: band.$1, style: const TextStyle(color: kBlue, fontWeight: FontWeight.w700)),
            TextSpan(text: band.$2),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kSub)),
        ),
        // 12-11 대표님: 니즈콕 소식은 탭으로 옮겨서 목록 위 한 줄은 뺌
        // 분류 칸 (옆으로 밀기) — 12-02 대표님: 둥글기는 메인 위젯처럼 아주 작게(5)
        if (scope != 3 && !kOneBoard)
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(kPad, 10, kPad, 6),
            children: [
              for (final t in _cats) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => _pick(t.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cat == t.$1 ? kInk : Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: cat == t.$1 ? kInk : const Color(0xFFD7DCE3)),
                    ),
                    child: Text(t.$1 == 'dong' && dong.isNotEmpty ? '$dong동' : t.$2,
                        style: TextStyle(fontSize: 13, fontWeight: cat == t.$1 ? FontWeight.w800 : FontWeight.w600, color: cat == t.$1 ? Colors.white : kInk)),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        // 전체 N개 + 보기 바꾸기
        if (scope != 3)
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 4, kPad - 6, 2),
          child: Row(children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: kOneBoard ? '자유게시판 ' : cat.isEmpty ? '전체 ' : '${cat == 'dong' && dong.isNotEmpty ? '$dong동' : boardName(cat)} '),
              TextSpan(text: '${l.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: '개'),
            ]), style: const TextStyle(fontSize: 13, color: kInk)),
            if (cat == 'dong')
              TextButton(
                onPressed: () async {
                  final d = await _askDong(context, widget.c);
                  if (d != null) setState(() => dong = d);
                },
                child: const Text('동 바꾸기', style: TextStyle(fontSize: 12, color: kSub)),
              ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: const Color(0xFFF1F3F6), borderRadius: BorderRadius.circular(5)),
              child: Row(children: [
                for (final (v, ic) in [(false, Icons.format_list_bulleted_rounded), (true, Icons.view_agenda_outlined)])
                  InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () {
                      setState(() => preview = v);
                      prefSet('board.view', v ? 'p' : 'l');
                    },
                    child: Container(
                      width: 36,
                      height: 28,
                      decoration: BoxDecoration(color: preview == v ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(4), boxShadow: preview == v ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4)] : null),
                      child: Icon(ic, size: 18, color: preview == v ? kInk : kMute),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
        if (scope != 3)
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator(color: kBlue))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(0, 0, 0, 96),
                    children: [
                      if (me == null && !(kOneBoard && nation))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(kPad, 8, kPad, 4),
                          child: Text('글쓰기·댓글은 로그인한 주민만 할 수 있어요', style: T.small),
                        ),
                      if (l.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(kPad, 28, kPad, 20),
                          child: Text(
                              cat == 'share'
                                  ? '아직 나눔 글이 없어요.\n안 쓰는 물건을 이웃과 나눠 보세요.'
                                  : cat == 'dong'
                                      ? '$dong동 이웃 글이 아직 없어요.\n같은 동 이웃에게 첫 인사를 남겨 보세요.'
                                      : '아직 글이 없어요.\n첫 이야기를 남겨 주세요.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13.5, color: kSub, height: 1.5)),
                        ),
                      for (final p in l) _Row(p: p, preview: preview, showCat: cat.isEmpty, onTap: () => _open(p)),
                      if (more)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 4),
                          child: Center(
                            child: moreBusy
                                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: kBlue))
                                : _SmallBtn('이전 글 더 보기', _more),
                          ),
                        ),
                      if (extra.isNotEmpty && cat.isEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(kPad, 22, kPad, 4),
                          child: Row(children: [
                            const Text.rich(TextSpan(children: [
                              TextSpan(text: '전국톡 ', style: TextStyle(fontWeight: FontWeight.w800)),
                              TextSpan(text: '인기 글', style: TextStyle(fontWeight: FontWeight.w300)),
                            ]), style: TextStyle(fontSize: 16, letterSpacing: -0.4)),
                            const Spacer(),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  scope = 2;
                                  all = null;
                                  extra = const [];
                                });
                                _load();
                              },
                              child: const Text('전국톡 가기 ›', style: TextStyle(fontSize: 12.5, color: kSub)),
                            ),
                          ]),
                        ),
                        for (final p in extra) _Row(p: p, preview: preview, showCat: true, onTap: () => _open(p)),
                      ],
                      const Padding(padding: EdgeInsets.fromLTRB(kPad, 16, kPad, 0), child: Text('광고·비방 글은 신고해 주세요. 여러 번 신고된 글은 가려져요.', style: T.tiny, textAlign: TextAlign.center)),
                      // 12-02 대표님: 지원금·오류 신고 큰 녹색 상자는 부담 → 맨 아래 작은 단추 둘
                      Padding(
                        padding: const EdgeInsets.fromLTRB(kPad, 12, kPad, 0),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          if (featureById('benefit') != null) ...[
                            _SmallBtn('${widget.c.area?.gu ?? '우리 동네'} 지원금·혜택', () {
                              final f = featureById('benefit')!;
                              Navigator.push(context, MaterialPageRoute(builder: (ctx) => f.page(ctx, widget.c)));
                            }),
                            const SizedBox(width: 8),
                          ],
                          _SmallBtn('오류 신고·개선 제안', () => openFeedback(context, area: widget.c.areaId)),
                        ]),
                      ),
                      FutureBuilder<Set<String>>(
                        future: blockedUids(),
                        builder: (_, b) => (b.data?.isEmpty ?? true)
                            ? const SizedBox()
                            : Center(
                                child: TextButton(
                                  onPressed: () async {
                                    await unblockAll();
                                    if (mounted) toast(context, '차단을 모두 풀었어요');
                                  },
                                  child: Text('차단한 이웃 ${b.data!.length}명 · 모두 풀기', style: const TextStyle(fontSize: 12, color: kSub)),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
        ),
      ]),
    );
  }
}

class _SmallBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SmallBtn(this.label, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 6, 7, 6),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDDE1E8))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: kSub, fontWeight: FontWeight.w600)),
            const Icon(Icons.chevron_right_rounded, size: 16, color: kMute),
          ]),
        ),
      );
}

// 「우리 동 게시판」: 몇 동인지 묻기 (숫자만)
Future<String?> _askDong(BuildContext context, Complex c) async {
  final ctl = TextEditingController(text: await myDong(c));
  if (!context.mounted) return null;
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: const Text('몇 동에 사세요?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('같은 동 이웃 글만 모아 보여 드려요.', style: TextStyle(fontSize: 13, color: kSub)),
        const SizedBox(height: 10),
        TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 5,
          decoration: const InputDecoration(counterText: '', suffixText: '동', hintText: '예) 106'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기', style: TextStyle(color: kSub))),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.replaceAll(RegExp(r'[^0-9]'), '')), child: const Text('정하기', style: TextStyle(color: kBlue, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  if (r == null || r.isEmpty) return null;
  await setMyDong(c, r);
  return r;
}

// ---------------- 프로필 그림 ----------------
class Avatar extends StatelessWidget {
  final int av;
  final String uid;
  final double size;
  final String name; // 「니즈콕」(관리자 글)이면 앱 아이콘 (12-10 대표님)
  const Avatar({super.key, required this.av, required this.uid, this.size = 22, this.name = ''});
  @override
  Widget build(BuildContext context) => name == kOfficialName
      ? ClipRRect(borderRadius: BorderRadius.circular(size * 0.24), child: Image.asset('assets/art/av_needzkok.png', width: size, height: size, fit: BoxFit.cover))
      : Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Color(0xFFF3F5F8), shape: BoxShape.circle),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(avatarPath(avatarOf(av, uid)), fit: BoxFit.cover, filterQuality: FilterQuality.medium),
      );
}

class _MyAvatar extends StatelessWidget {
  final double size;
  const _MyAvatar({this.size = 28});
  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
        future: myAvatar(),
        builder: (_, __) => ValueListenableBuilder<int>(valueListenable: myAvatarTick, builder: (_, v, __) => Avatar(av: v, uid: me?.uid ?? '', size: size)),
      );
}

// 프로필 그림 고르는 창 (16개)
Future<void> pickAvatar(BuildContext context) async {
  final cur = avatarOf(await myAvatar(), me?.uid ?? '');
  if (!context.mounted) return;
  await showGripSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('내 프로필 그림', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          const Text('글과 댓글 이름 옆에 보여요', style: TextStyle(fontSize: 12.5, color: kSub)),
          const SizedBox(height: 14),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (var i = 0; i < kAvatarCount; i++)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    setMyAvatar(i);
                    Navigator.pop(ctx);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: i == cur ? kBlue : Colors.transparent, width: 2.5)),
                    child: Avatar(av: i, uid: '', size: 66),
                  ),
                ),
            ],
          ),
        ]),
      ),
    ),
  );
}

// 글 한 칸 (12-02 아파트톡처럼): 제목 · (미리보기면 본문 두 줄 + 작은 사진) · 프로필 그림+이름 · 조회·공감·댓글 · 시각 + 새 글 N
class _Row extends StatelessWidget {
  final Post p;
  final bool showCat, preview;
  final VoidCallback onTap;
  const _Row({required this.p, required this.showCat, required this.onTap, this.preview = false});
  @override
  Widget build(BuildContext context) {
    final hasPh = p.photos.isNotEmpty || p.thumbs.isNotEmpty;
    Widget stat(IconData ic, int n) => Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(children: [Icon(ic, size: 14, color: kMute), const SizedBox(width: 3), Text('$n', style: const TextStyle(fontSize: 12, color: kSub))]),
        );
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF0F3)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                  TextSpan(children: [
                    if (showCat) TextSpan(text: '${p.cid == kNewsCid ? '니즈콕 소식' : p.cat == 'dong' && p.dong.isNotEmpty ? '${p.dong}동' : catName(p.cat)}  ', style: const TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w700)),
                    if (p.cat == 'share' && p.done) const TextSpan(text: '[완료] ', style: TextStyle(color: kMute)),
                    TextSpan(text: p.title),
                  ]),
                  maxLines: preview ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.35, color: p.done ? kSub : kInk),
                ),
                if (preview && p.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(newsPlain(p.body).replaceAll(RegExp(r'\n\s*\n+'), '\n'), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: kSub, height: 1.4)),
                ],
              ]),
            ),
            if (preview && hasPh) ...[
              const SizedBox(width: 10),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.memory(p.thumbs.isNotEmpty ? base64Decode(p.thumbs.first) : p.photo(0), width: 58, height: 58, fit: BoxFit.cover)),
            ] else if (hasPh)
              const Padding(padding: EdgeInsets.only(left: 6, top: 2), child: Icon(Icons.image_outlined, size: 16, color: kMute)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Avatar(av: p.av, uid: p.uid, size: 20, name: p.name),
            const SizedBox(width: 6),
            Flexible(child: Text(p.name.isEmpty ? '이웃' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kSub))),
            // 12-11 대표님: 게시판을 전국 하나로 모은 동안 쓴 사람 동네(구)를 작게 — 단지 이름은 사는 곳이 드러나 안 씀
            if (kOneBoard && p.cid != kNewsCid && (areaById(p.area)?.gu ?? '').isNotEmpty)
              Text(' · ${areaById(p.area)!.gu}', maxLines: 1, style: const TextStyle(fontSize: 12, color: kMute)),
            const SizedBox(width: 12),
            stat(Icons.visibility_outlined, p.views),
            stat(Icons.sentiment_satisfied_alt_rounded, p.reactTotal),
            stat(Icons.chat_bubble_outline_rounded, p.comments),
            const Spacer(),
            Text(agoText(p.at), style: const TextStyle(fontSize: 11.5, color: kMute)),
            if (p.isNew)
              Container(
                margin: const EdgeInsets.only(left: 5),
                width: 15,
                height: 15,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xFFFF5A4E), shape: BoxShape.circle),
                child: const Text('N', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w900, height: 1)),
              ),
          ]),
        ]),
      ),
    );
  }
}

// ---------------- 글 보기 ----------------
class PostReadPage extends StatefulWidget {
  final Post p;
  const PostReadPage({super.key, required this.p});
  @override
  State<PostReadPage> createState() => _ReadPageState();
}

class _ReadPageState extends State<PostReadPage> {
  late Post p = widget.p;
  List<Comment>? cms;
  final ctl = TextEditingController();
  bool busy = false;

  String mine = ''; // 내가 누른 공감

  @override
  void initState() {
    super.initState();
    _load();
    () async {
      final v = await countView(p);
      final m = await myReact(p);
      if (mounted) setState(() {
        p = v;
        mine = m;
      });
    }();
  }

  Future<void> _react(String k) async {
    if (me == null) return toast(context, '로그인하면 공감할 수 있어요');
    final r = await toggleReact(p, k);
    if (!mounted) return;
    if (r == null) return toast(context, '지금은 공감을 남기지 못했어요');
    setState(() {
      p = r;
      mine = mine == k ? '' : k;
    });
  }

  Future<void> _load() async {
    final l = await commentsOf(p);
    final b = await blockedUids();
    if (mounted) setState(() => cms = l.where((c) => !b.contains(c.uid)).toList());
  }

  Future<void> _send() async {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    if (!await (guestOk(p) ? canWriteGuest(context) : canWrite(context)) || !mounted) return; // 12-11 자유게시판은 비회원도
    setState(() => busy = true);
    final e = await addComment(p, t);
    if (!mounted) return;
    setState(() => busy = false);
    if (e != null) return toast(context, e);
    ctl.clear();
    FocusScope.of(context).unfocus();
    _load();
  }

  Future<void> _menu() async {
    final r = await showGripSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(9))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (p.mine && p.cat == 'share') ListTile(title: Text(p.done ? '나눔 다시 열기' : '나눔 완료로 표시'), onTap: () => Navigator.pop(ctx, 'done')),
          if (p.mine || isAdmin) ListTile(title: const Text('글 수정'), onTap: () => Navigator.pop(ctx, 'edit')),
          if (p.mine || isAdmin) ListTile(title: const Text('글 지우기', style: TextStyle(color: Color(0xFFE5484D))), onTap: () => Navigator.pop(ctx, 'del')),
          if (!p.mine) ListTile(title: const Text('신고하기'), onTap: () => Navigator.pop(ctx, 'report')),
          if (!p.mine) ListTile(title: const Text('이 이웃 차단하기'), subtitle: const Text('이 사람의 글과 댓글이 더는 보이지 않아요', style: TextStyle(fontSize: 12)), onTap: () => Navigator.pop(ctx, 'block')),
        ]),
      ),
    );
    if (!mounted || r == null) return;
    if (r == 'edit') {
      final np = await Navigator.push<Post>(context, MaterialPageRoute(builder: (_) => p.cid == kNewsCid ? NewsWritePage(edit: p) : _WritePage(edit: p, cat: p.cat)));
      if (np != null && mounted) {
        setState(() => p = np);
        toast(context, '고쳤어요');
      }
      return;
    }
    if (r == 'done') {
      if (await setDone(p, !p.done) && mounted) {
        setState(() => p = p.copy(done: !p.done));
      }
    } else if (r == 'del') {
      if (await deletePost(p) && mounted) Navigator.pop(context);
    } else if (r == 'block') {
      await blockUser(p.uid);
      if (!mounted) return;
      toast(context, '차단했어요. 동네 이야기 맨 아래에서 풀 수 있어요');
      Navigator.pop(context);
    } else if (r == 'report') {
      final ok = await reportPost(p, '이용자 신고');
      if (mounted) toast(context, ok ? '신고했어요. 확인할게요' : (me == null ? '로그인하면 신고할 수 있어요' : '신고하지 못했어요'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = p.photos.isNotEmpty ? p.photos.length : p.thumbs.length;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        
        automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead(p.cid == 'nk_news' ? '니즈콕 소식' : p.cid == 'all' ? (kOneBoard ? '자유게시판' : '전국톡 · ${boardName(p.cat)}') : p.cat == 'dong' && p.dong.isNotEmpty ? '${p.dong}동 게시판' : boardName(p.cat)),
        actions: [IconButton(onPressed: _menu, icon: const Icon(Icons.more_vert_rounded))],
      ),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 20), children: [
            Text(p.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.35)),
            const SizedBox(height: 10),
            Row(children: [
              Avatar(av: p.av, uid: p.uid, size: 30, name: p.name),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name.isEmpty ? '이웃' : p.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  Text('${agoText(p.at)}${p.edited ? ' · 수정됨' : ''} · 조회 ${p.views}${p.done ? ' · 나눔 완료' : ''}', style: T.tiny),
                ]),
              ),
            ]),
            const Divider(height: 26, color: kLine),
            if (p.body.isNotEmpty) p.cid == kNewsCid ? newsRich(p.body, size: 15, height: 1.6) : Text(p.body, style: const TextStyle(fontSize: 15, height: 1.6)),
            for (var i = 0; i < n; i++)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(p.photo(i), fit: BoxFit.fitWidth, width: double.infinity)),
              ),
            const SizedBox(height: 22),
            // 공감 (감정 그림 다섯) — 한 사람 하나, 다시 누르면 취소
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final (k, label, img) in kReacts)
                InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => _react(k),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 60,
                    padding: const EdgeInsets.fromLTRB(2, 7, 2, 6),
                    decoration: BoxDecoration(
                      color: mine == k ? const Color(0xFFFFF4E0) : Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: mine == k ? const Color(0xFFF2B54A) : const Color(0xFFE6E9EE)),
                    ),
                    child: Column(children: [
                      AnimatedScale(scale: mine == k ? 1.12 : 1, duration: const Duration(milliseconds: 180), child: Image.asset('assets/art/$img.png', width: 34, height: 34)),
                      const SizedBox(height: 2),
                      Text(label, style: TextStyle(fontSize: 10.5, color: mine == k ? kInk : kSub, fontWeight: mine == k ? FontWeight.w800 : FontWeight.w500)),
                      Text('${p.reacts[k] ?? 0}', style: TextStyle(fontSize: 11, color: mine == k ? const Color(0xFFD9821A) : kMute, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 24),
            Text('댓글 ${cms?.length ?? p.comments}', style: T.title),
            const SizedBox(height: 8),
            if (cms == null)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: kBlue, strokeWidth: 2)))
            else
              for (final c in cms!)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F2F5)))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Avatar(av: c.av, uid: c.uid, size: 26, name: c.name),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${c.name}${c.uid == p.uid ? ' (글쓴이)' : ''} · ${agoText(c.at)}', style: T.tiny),
                        const SizedBox(height: 3),
                        Text(c.body, style: const TextStyle(fontSize: 14, height: 1.45)),
                      ]),
                    ),
                    if (c.uid != me?.uid && me != null)
                      InkWell(
                        onTap: () async {
                          await blockUser(c.uid);
                          if (mounted) toast(context, '차단했어요. 이 사람 댓글은 더 보이지 않아요');
                          _load();
                        },
                        child: const Padding(padding: EdgeInsets.all(4), child: Text('차단', style: TextStyle(fontSize: 11, color: kMute))),
                      ),
                    if (c.uid == writer?.uid || isAdmin)
                      InkWell(
                        onTap: () async {
                          if (await deleteComment(p, c)) _load();
                        },
                        child: const Padding(padding: EdgeInsets.all(4), child: Text('지우기', style: TextStyle(fontSize: 11, color: kMute))),
                      ),
                  ]),
                ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kLine))),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: me == null && !guestOk(p) ? '로그인하고 댓글 남기기' : '댓글을 남겨 주세요',
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF5F9F7),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              IconButton(onPressed: busy ? null : _send, icon: const Icon(Icons.send_rounded, color: kBlue)),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------- 글쓰기 ----------------
const _photoCh = MethodChannel('dongne/photo');

class _PickedPhoto {
  final Uint8List full, thumb;
  _PickedPhoto(this.full, this.thumb);
}

class _WritePage extends StatefulWidget {
  final Complex? c; // 새 글일 때만 (수정은 글이 있던 게시판 그대로)
  final bool town, nation;
  final String cat;
  final Post? edit; // 12-11 대표님: 글 수정 — 있으면 쓰던 내용을 채워 열고 「고치기」
  const _WritePage({this.c, this.town = false, this.nation = false, required this.cat, this.edit});
  @override
  State<_WritePage> createState() => _WritePageState();
}

class _WritePageState extends State<_WritePage> {
  late String cat = widget.cat;
  String dong = '';
  final title = TextEditingController(), body = TextEditingController();

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      title.text = e.title;
      body.text = e.body;
      dong = e.dong;
      final n = e.photos.isNotEmpty ? e.photos.length : e.thumbs.length;
      for (var i = 0; i < n && i < 3; i++) {
        final full = e.photo(i);
        photos.add(_PickedPhoto(full, i < e.thumbs.length ? base64Decode(e.thumbs[i]) : full));
      }
      return;
    }
    myDong(widget.c!).then((d) => mounted ? setState(() => dong = d) : null);
  }

  // 게시판 고르기: 아래에서 올라오는 창 (12-02 아파트톡처럼)
  Future<void> _pickCat() async {
    final cats = kOneBoard ? [for (final b in kBoards) if (b.$1 == 'free') b] : [for (final b in kBoards) if (!(widget.nation && (b.$1 == 'dong' || b.$1 == 'news')) && !(b.$1 == 'dong' && (widget.town || widget.c!.isHome))) b];
    final r = await showGripSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('게시판을 골라 주세요', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            for (final b in cats)
              ListTile(
                title: Text(b.$1 == 'dong' && dong.isNotEmpty ? '$dong동 게시판' : b.$3, style: TextStyle(fontSize: 15, fontWeight: cat == b.$1 ? FontWeight.w800 : FontWeight.w500)),
                trailing: cat == b.$1 ? const Icon(Icons.check_rounded, color: kBlue) : null,
                onTap: () => Navigator.pop(ctx, b.$1),
              ),
          ]),
        ),
      ),
    );
    if (r == null || !mounted) return;
    if (r == 'dong' && dong.isEmpty) {
      final d = await _askDong(context, widget.c!);
      if (d == null) return;
      dong = d;
    }
    setState(() => cat = r);
  }
  final photos = <_PickedPhoto>[];
  bool busy = false;

  Future<void> _add() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (x == null) return;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final m = await _photoCh.invokeMapMethod<String, dynamic>('prep', {'path': x.path, 'full': 960, 'thumb': 320});
          if (m != null && m['full'] is Uint8List) {
            if (m['faceBig'] == true) {
              if (mounted) toast(context, '사람 얼굴이 크게 나온 사진은 올릴 수 없어요');
              return;
            }
            setState(() => photos.add(_PickedPhoto(m['full'] as Uint8List, m['thumb'] as Uint8List)));
            return;
          }
        } catch (_) {}
      }
      final b = await x.readAsBytes();
      if (b.length > 160 * 1024) {
        if (mounted) toast(context, '사진이 너무 커요. 다른 사진을 골라 주세요');
        return;
      }
      setState(() => photos.add(_PickedPhoto(b, b)));
    } catch (_) {}
  }

  Future<void> _send() async {
    if (title.text.trim().length < 2) return toast(context, '제목을 적어 주세요');
    setState(() => busy = true);
    final ed = widget.edit;
    if (ed != null) {
      final (np, err) = await updatePost(ed, title: title.text.trim(), body: body.text.trim(), photos: [for (final p in photos) p.full], thumbs: [for (final p in photos) p.thumb]);
      if (!mounted) return;
      setState(() => busy = false);
      if (err != null) return toast(context, err);
      Navigator.pop(context, np);
      return;
    }
    final e = await writePost(c: widget.c!, town: widget.town, nation: widget.nation, dong: cat == 'dong' ? dong : '', cat: cat, title: title.text.trim(), body: body.text.trim(), photos: [for (final p in photos) p.full], thumbs: [for (final p in photos) p.thumb]);
    if (!mounted) return;
    setState(() => busy = false);
    if (e != null) return toast(context, e);
    Navigator.pop(context);
    toast(context, '올렸어요');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          
          automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead(widget.edit != null ? '글 수정' : kOneBoard ? '글쓰기 · 자유게시판' : widget.nation ? '글쓰기 · 전국톡' : widget.town ? '글쓰기 · 우리 동네' : '글쓰기 · 우리 단지'),
          actions: [
            // 12-05 대표님: 글자만 있으니 안 보임 → 녹색 바탕 알약 단추
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: busy ? null : _send,
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: kBlue.withValues(alpha: 0.5),
                  disabledForegroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  minimumSize: const Size(0, 40),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                icon: busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded, size: 17),
                label: Text(busy ? (widget.edit != null ? '고치는 중' : '올리는 중') : (widget.edit != null ? '고치기' : '올리기'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 40), children: [
          // 글쓴이(프로필 그림 바꾸기) + 게시판 — 수정할 때는 빼고 바로 제목부터
          if (widget.edit == null) Row(children: [
            InkWell(onTap: () => pickAvatar(context), customBorder: const CircleBorder(), child: const _MyAvatar(size: 40)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(myName.isEmpty ? (isGuest ? guestName : '이웃') : myName, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                InkWell(onTap: () => pickAvatar(context), child: const Text('프로필 그림 바꾸기', style: TextStyle(fontSize: 12, color: kBlue))),
              ]),
            ),
          ]),
          if (widget.edit == null) ...[
          const SizedBox(height: 16),
          Text('게시판', style: T.title),
          const SizedBox(height: 6),
          InkWell(
            onTap: _pickCat,
            borderRadius: BorderRadius.circular(5),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDDE1E8))),
              child: Row(children: [
                Expanded(child: Text(cat == 'dong' && dong.isNotEmpty ? '$dong동 게시판' : boardName(cat), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
                const Icon(Icons.keyboard_arrow_down_rounded, color: kSub),
              ]),
            ),
          ),
          ],
          const SizedBox(height: 14),
          Field('제목', title, hint: cat == 'share' ? '예) 아기 의자 나눔해요' : (cat == 'rec' ? '예) 꼼꼼한 에어컨 청소 업체 추천해요' : '제목'), need: true, max: 60),
          Field('내용', body, hint: cat == 'share' ? '물건 상태, 받는 방법(문 앞·직접) 등을 적어 주세요' : '내용을 적어 주세요', lines: 7, max: 1000),
          const SizedBox(height: 4),
          Text('사진 (3장까지)', style: T.title),
          const SizedBox(height: 8),
          SizedBox(
            height: 84,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = 0; i < photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(photos[i].thumb, width: 84, height: 84, fit: BoxFit.cover)),
                    Positioned(
                      right: 3,
                      top: 3,
                      child: InkWell(
                        onTap: () => setState(() => photos.removeAt(i)),
                        child: Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(color: Color(0xAA000000), shape: BoxShape.circle), child: const Icon(Icons.close_rounded, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
              if (photos.length < 3)
                InkWell(
                  onTap: _add,
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDDE1E8))),
                    child: const Icon(Icons.add_photo_alternate_outlined, color: kSub),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 14),
          // 쓰기 전 확인 (아파트톡처럼)
          if (widget.edit == null) Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: const Color(0xFFF6F7F9), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Icon(Icons.info_rounded, size: 16, color: kSub),
                SizedBox(width: 5),
                Text('글 쓰기 전 꼭 확인해 주세요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 6),
              Text(
                  '· ${widget.nation ? '전국 니즈콕 이웃 모두' : widget.town ? '우리 동네 이웃' : '${widget.c!.name} 주민'}에게 보여요.\n'
                  '· 전화번호·주소 같은 개인정보는 적지 않는 게 좋아요.\n'
                  '· 광고·비방·다툼을 부르는 글은 신고되면 가려지고, 반복되면 글쓰기가 막혀요.\n'
                  '· 동네 가게 홍보는 「동네 홍보」 게시판에만 올려 주세요.',
                  style: const TextStyle(fontSize: 12, color: kSub, height: 1.55)),
            ]),
          ),
        ]),
      );
}


// 홈 맨 위와 같은 입체 종 — 5초마다 한 번 「따르릉」 좌우로 떨림 (12-05 대표님: 홈과 다르다고)
class _RingBell extends StatefulWidget {
  final double size;
  const _RingBell({required this.size});
  @override
  State<_RingBell> createState() => _RingBellState();
}

class _RingBellState extends State<_RingBell> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5000))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (_, child) {
          final t = a.value * 5000;
          var ang = 0.0;
          if (t < 900) {
            final k = t / 900;
            ang = math.sin(k * math.pi * 9) * 0.38 * (1 - k);
          }
          return Transform.rotate(angle: ang, alignment: const Alignment(0, -0.85), child: child);
        },
        child: Image.asset('assets/art/tip_bell.png', width: widget.size, height: widget.size, filterQuality: FilterQuality.medium),
      );
}

// 재미코너 (12-11 대표님: 탭 자리를 니즈콕 소식에 내주고 위 오른쪽 단추로)
// ignore: unused_element
class _FunPage extends StatelessWidget {
  final Complex c;
  const _FunPage({required this.c});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          
          automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('재미코너'),
        ),
        body: FunCorner(c: c),
      );
}
