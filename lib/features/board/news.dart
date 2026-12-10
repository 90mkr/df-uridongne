// 니즈콕 소식 (12-10 대표님): 업데이트·새 기능 공지를 게시판과 섞지 않고 따로 모아 둔다.
// 관리자만 쓰고, 이용자는 홈 아래 한 줄 · 동네 이야기 위 한 줄 · 내 정보에서 본다.
// 저장은 dn_posts 의 별도 칸(cid 「nk_news」, 분류 news) — 규칙을 새로 게시하지 않아도 바로 쓸 수 있게.
import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/theme.dart';
import 'data.dart';
import 'page.dart' show PostReadPage;

const kNewsCid = 'nk_news';
final newsTick = ValueNotifier<int>(0);

List<Post>? _cache;

Future<List<Post>> newsList({bool fresh = false}) async {
  if (_cache != null && !fresh) return _cache!;
  if (!await fbReady()) return const [];
  try {
    final q = await db.collection('dn_posts').where('cid', isEqualTo: kNewsCid).limit(100).get();
    // 관리자(니즈콕) 이름으로 쓴 글만
    final l = [for (final d in q.docs) Post.of(d.id, d.data())].where((p) => p.name == kOfficialName).toList()..sort((a, b) => b.at.compareTo(a.at));
    _cache = l;
    return l;
  } catch (_) {
    return const [];
  }
}

// 안 읽은 소식이 있는지 (마지막으로 본 글 시각 기준)
Future<bool> newsUnseen(List<Post> l) async {
  if (l.isEmpty) return false;
  final seen = int.tryParse(await prefGet('news.seen') ?? '') ?? 0;
  return l.first.at.millisecondsSinceEpoch > seen;
}

Future<void> _markSeen(List<Post> l) async {
  if (l.isEmpty) return;
  await prefSet('news.seen', '${l.first.at.millisecondsSinceEpoch}');
  newsTick.value++;
}

void openNews(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewsPage()));

// ---------------- 한 줄 (홈 아래 · 동네 이야기 위) ----------------
// 12-10 대표님: 한 줄을 누르면 목록으로 넘어가지 말고 그 자리에서 펼쳐 최근 소식 본문을 바로 보여 줌
class NewsLine extends StatefulWidget {
  final bool slim; // 동네 이야기 위: 얇게
  const NewsLine({super.key, this.slim = false});
  @override
  State<NewsLine> createState() => _NewsLineState();
}

class _NewsLineState extends State<NewsLine> {
  bool open = false;
  bool counted = false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: newsTick,
        builder: (_, __, ___) => FutureBuilder<List<Post>>(
          future: newsList(),
          builder: (_, snap) {
            final l = snap.data ?? const <Post>[];
            if (l.isEmpty) return const SizedBox.shrink(); // 소식이 하나도 없으면 안 보임
            return FutureBuilder<bool>(
              future: newsUnseen(l),
              builder: (_, u) => _line(context, l, u.data == true),
            );
          },
        ),
      );

  String _date(DateTime t) => '${t.year}.${t.month.toString().padLeft(2, '0')}.${t.day.toString().padLeft(2, '0')}';

  void _toggle(List<Post> l) {
    setState(() => open = !open);
    if (open) {
      _markSeen(l);
      if (!counted) {
        counted = true;
        countView(l.first); // 펼쳐 본 것도 읽은 것으로 조회수 +1
      }
    }
  }

  Widget _line(BuildContext context, List<Post> l, bool fresh) {
    final p = l.first;
    final slim = widget.slim;
    final head = Row(children: [
      ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.asset('assets/art/av_needzkok.png', width: slim ? 20 : 24, height: slim ? 20 : 24)),
      const SizedBox(width: 9),
      Text('니즈콕 소식', style: TextStyle(fontSize: slim ? 12.5 : 13, fontWeight: FontWeight.w800, color: kBlue)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(p.title,
            maxLines: open ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: slim ? 12.5 : 13, color: kInk, fontWeight: open ? FontWeight.w700 : FontWeight.w400)),
      ),
      if (fresh && !open) const _NewDot(),
      const SizedBox(width: 2),
      AnimatedRotation(
        turns: open ? 0.5 : 0,
        duration: const Duration(milliseconds: 200),
        child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: kMute),
      ),
    ]);
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_date(p.at), style: const TextStyle(fontSize: 11.5, color: kMute)),
        const SizedBox(height: 6),
        if (p.body.isNotEmpty) Text(p.body, style: const TextStyle(fontSize: 13.5, color: kInk, height: 1.55)),
        const SizedBox(height: 10),
        const Divider(height: 1, color: Color(0xFFEFF1F4)),
        Row(children: [
          TextButton(
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 36), foregroundColor: kSub),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PostReadPage(p: p))),
            child: Text(p.comments > 0 ? '공감·댓글 ${p.comments}' : '공감·댓글 남기기', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          const Spacer(),
          if (l.length > 1)
            TextButton(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 36), foregroundColor: kSub),
              onPressed: () => openNews(context),
              child: Text('지난 소식 ${l.length - 1}개 ›', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
        ]),
      ]),
    );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(kRadius),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: slim ? const Color(0xFFE2E6EA) : kCardLine),
          boxShadow: slim ? null : const [BoxShadow(color: Color(0x0D000000), blurRadius: 12)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(kRadius),
            onTap: () => _toggle(l),
            child: Padding(padding: EdgeInsets.fromLTRB(12, slim ? 8 : 11, 8, slim ? 8 : 11), child: head),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open ? Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: body) : const SizedBox(width: double.infinity),
          ),
        ]),
      ),
    );
  }
}

class _NewDot extends StatelessWidget {
  const _NewDot();
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        width: 15,
        height: 15,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Color(0xFFFF5A4E), shape: BoxShape.circle),
        child: const Text('N', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w900, height: 1)),
      );
}

// 내 정보 줄 오른쪽에 붙일 「N」 (안 읽은 소식이 있을 때만)
class NewsNewMark extends StatelessWidget {
  const NewsNewMark({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: newsTick,
        builder: (_, __, ___) => FutureBuilder<List<Post>>(
          future: newsList(),
          builder: (_, s) => FutureBuilder<bool>(
            future: newsUnseen(s.data ?? const []),
            builder: (_, u) => u.data == true ? const _NewDot() : const SizedBox.shrink(),
          ),
        ),
      );
}

// ---------------- 소식 목록 ----------------
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});
  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  List<Post>? l;
  int seen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = int.tryParse(await prefGet('news.seen') ?? '') ?? 0;
    final v = await newsList(fresh: true);
    if (!mounted) return;
    setState(() {
      l = v;
      seen = s;
    });
    await _markSeen(v);
  }

  String _date(DateTime t) => '${t.year}.${t.month.toString().padLeft(2, '0')}.${t.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        title: const Text.rich(TextSpan(children: [
          TextSpan(text: '니즈콕 ', style: TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: '소식', style: TextStyle(fontWeight: FontWeight.w300)),
        ]), style: TextStyle(fontSize: 17, letterSpacing: -0.4)),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () async {
                final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const _NewsWritePage()));
                if (ok == true) _load();
              },
              backgroundColor: kBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
              icon: const Icon(Icons.edit_rounded, size: 20),
              label: const Text('소식 쓰기', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      body: l == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 90),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(2, 0, 0, 12),
                    child: Text('새로 생긴 기능과 고친 점을 그때그때 알려 드려요.', style: TextStyle(fontSize: 12.5, color: kSub)),
                  ),
                  if (l!.isEmpty)
                    const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: Text('아직 올라온 소식이 없어요.', style: TextStyle(fontSize: 13.5, color: kMute)))),
                  if (l!.isNotEmpty)
                    Container(
                      decoration: cardBox(),
                      child: Column(children: [
                        for (var i = 0; i < l!.length; i++) ...[
                          if (i > 0) const Divider(height: 1, color: Color(0xFFEFF1F4)),
                          _row(l![i]),
                        ],
                      ]),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _row(Post p) {
    final isNew = p.at.millisecondsSinceEpoch > seen;
    return InkWell(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => PostReadPage(p: p)));
        _load(); // 지웠을 수도 있어서
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.35, color: kInk)),
              const SizedBox(height: 4),
              Text(_date(p.at), style: const TextStyle(fontSize: 11.5, color: kMute)),
            ]),
          ),
          if (isNew) const _NewDot(),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, size: 19, color: kMute),
        ]),
      ),
    );
  }
}

// ---------------- 소식 쓰기 (관리자만) ----------------
class _NewsWritePage extends StatefulWidget {
  const _NewsWritePage();
  @override
  State<_NewsWritePage> createState() => _NewsWritePageState();
}

class _NewsWritePageState extends State<_NewsWritePage> {
  final t = TextEditingController();
  final b = TextEditingController();
  bool busy = false;

  Future<void> _send() async {
    final title = t.text.trim(), body = b.text.trim();
    if (title.length < 2) {
      _say('제목을 두 글자 이상 적어 주세요');
      return;
    }
    if (body.length > 1000) {
      _say('내용은 1,000자까지예요');
      return;
    }
    if (!isAdmin) {
      _say('관리자만 쓸 수 있어요');
      return;
    }
    setState(() => busy = true);
    try {
      final doc = <String, dynamic>{
        'cid': kNewsCid,
        'area': '',
        'cat': 'news',
        't': title,
        'b': body,
        'uid': me!.uid,
        'name': kOfficialName,
        'at': fs.FieldValue.serverTimestamp(),
        'n': 0,
        'done': false,
        'ph': <String>[],
        'th': <String>[],
        'av': -1,
        'dong': '',
        'v': 0,
      };
      // 게시된 파이어베이스 규칙이 옛 모양(프로필 그림·동·조회수 칸 없음)이면 그 칸을 빼고 한 번 더 (게시판과 같은 방식, 12-10)
      try {
        await db.collection('dn_posts').add(doc);
      } catch (_) {
        await db.collection('dn_posts').add(doc..remove('av')..remove('dong')..remove('v'));
      }
      _cache = null;
      newsTick.value++;
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => busy = false);
      final code = e is fs.FirebaseException ? ' (${e.code})' : '';
      _say('올리지 못했어요$code');
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: kMute),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.all(14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kCardLine)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kBlue)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          titleSpacing: 0,
          title: const Text('니즈콕 소식 쓰기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: busy ? null : _send,
                style: FilledButton.styleFrom(backgroundColor: kBlue, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18)),
                child: const Text('올리기', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 8, kPad, 30), children: [
          TextField(controller: t, maxLength: 60, decoration: _deco('제목 (예: 학교 생활 · 육아 정보가 새로 생겼어요)')),
          const SizedBox(height: 6),
          TextField(controller: b, maxLength: 1000, minLines: 10, maxLines: 20, decoration: _deco('무엇이 새로 생기고, 무엇을 고쳤는지 적어 주세요')),
          const SizedBox(height: 6),
          const Text('「니즈콕」 이름으로 올라가요. 모든 이용자가 홈·동네 이야기·내 정보에서 봐요.', style: TextStyle(fontSize: 12, color: kSub)),
        ]),
      );
}
