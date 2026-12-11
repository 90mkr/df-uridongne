// 니즈콕 소식 (12-10 대표님): 업데이트·새 기능 공지를 게시판과 섞지 않고 따로 모아 둔다.
// 관리자만 쓰고, 이용자는 홈 아래 한 줄 · 동네 이야기 위 한 줄 · 내 정보에서 본다.
// 저장은 dn_posts 의 별도 칸(cid 「nk_news」, 분류 news) — 규칙을 새로 게시하지 않아도 바로 쓸 수 있게.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/theme.dart';
import 'data.dart';
import 'page.dart' show PostReadPage;
import '../../core/back_nav.dart';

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

// 소식 글 꾸미기 (12-11 대표님 「글 두께 가능?」):
//  · 「[새 기능]」처럼 대괄호로 시작하는 줄 → 굵고 조금 크게, 녹색 소제목
//  · **글자** → 굵게 (쓰기 화면 「굵게」 단추가 붙여 줌)
String newsPlain(String b) => b.replaceAll('**', '');

Widget newsRich(String body, {double size = 14, double height = 1.65}) {
  final spans = <InlineSpan>[];
  final lines = body.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final ln = lines[i];
    final nl = i < lines.length - 1 ? '\n' : '';
    final t = ln.trimLeft();
    if (t.startsWith('[') && t.contains(']')) {
      spans.add(TextSpan(text: '${newsPlain(ln)}$nl', style: TextStyle(fontSize: size + 1.5, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.3)));
      continue;
    }
    final parts = ln.split('**');
    for (var j = 0; j < parts.length; j++) {
      if (parts[j].isEmpty) continue;
      spans.add(TextSpan(text: parts[j], style: j.isOdd ? const TextStyle(fontWeight: FontWeight.w800) : null));
    }
    if (nl.isNotEmpty) spans.add(const TextSpan(text: '\n'));
  }
  return Text.rich(TextSpan(children: spans), style: TextStyle(fontSize: size, height: height, color: kInk));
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
        if (p.body.isNotEmpty) newsRich(p.body, size: 13.5, height: 1.55),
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
        
        automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('니즈콕 소식'),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () async {
                final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const NewsWritePage()));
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
class NewsWritePage extends StatefulWidget {
  final Post? edit; // 12-11 대표님: 올린 소식 고치기
  const NewsWritePage({this.edit});
  @override
  State<NewsWritePage> createState() => NewsWritePageState();
}

class NewsWritePageState extends State<NewsWritePage> {
  final t = TextEditingController();
  final b = TextEditingController();
  bool busy = false;
  Uint8List? photo; // 소식 웹진 목록 왼쪽 사진 (12-11 대표님)

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      t.text = e.title;
      b.text = e.body;
      if (e.photos.isNotEmpty || e.thumbs.isNotEmpty) photo = e.photo(0);
    }
  }

  // 고른 글자를 **…** 로 감싸기 (이미 감싸져 있으면 풀기)
  void _bold() {
    final v = b.value;
    final sel = v.selection;
    if (!sel.isValid || sel.isCollapsed) {
      _say('굵게 할 글자를 먼저 골라 주세요');
      return;
    }
    final txt = v.text, s0 = sel.start, e0 = sel.end;
    final mid = txt.substring(s0, e0);
    String out;
    int ns, ne;
    if (mid.startsWith('**') && mid.endsWith('**') && mid.length >= 4) {
      final inner = mid.substring(2, mid.length - 2);
      out = txt.replaceRange(s0, e0, inner);
      ns = s0;
      ne = s0 + inner.length;
    } else {
      out = txt.replaceRange(s0, e0, '**$mid**');
      ns = s0;
      ne = e0 + 4;
    }
    b.value = TextEditingValue(text: out, selection: TextSelection(baseOffset: ns, extentOffset: ne));
  }

  Future<void> _pick() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > 300 * 1024) {
        _say('사진이 너무 커요. 조금 작은 사진을 골라 주세요');
        return;
      }
      setState(() => photo = bytes);
    } catch (_) {}
  }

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
    final ed = widget.edit;
    if (ed != null) {
      final (np, err) = await updatePost(ed, title: title, body: body, photos: [if (photo != null) photo!], thumbs: const []);
      if (!mounted) return;
      if (err != null) {
        setState(() => busy = false);
        _say(err);
        return;
      }
      _cache = null;
      newsTick.value++;
      Navigator.pop(context, np);
      return;
    }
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
        'ph': [if (photo != null) base64Encode(photo!)],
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
          
          automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead(widget.edit != null ? '니즈콕 소식 고치기' : '니즈콕 소식 쓰기'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: busy ? null : _send,
                style: FilledButton.styleFrom(backgroundColor: kBlue, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18)),
                child: Text(widget.edit != null ? '고치기' : '올리기', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 8, kPad, 30), children: [
          TextField(controller: t, maxLength: 60, decoration: _deco('제목 (예: 학교 생활 · 육아 정보가 새로 생겼어요)')),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kCardLine),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 34),
              ),
              onPressed: _bold,
              child: const Text('굵게', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('글자를 골라 누르세요 · 「[새 기능]」처럼 대괄호로 시작한 줄은 저절로 소제목', style: TextStyle(fontSize: 11.5, color: kSub))),
          ]),
          const SizedBox(height: 8),
          TextField(controller: b, maxLength: 1000, minLines: 10, maxLines: 20, decoration: _deco('무엇이 새로 생기고, 무엇을 고쳤는지 적어 주세요')),
          const SizedBox(height: 6),
          Row(children: [
            InkWell(
              onTap: _pick,
              borderRadius: BorderRadius.circular(4),
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: kCardLine)),
                clipBehavior: Clip.antiAlias,
                child: photo != null
                    ? Image.memory(photo!, fit: BoxFit.cover)
                    : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 26, color: kMute),
                        SizedBox(height: 4),
                        Text('사진 넣기', style: TextStyle(fontSize: 11.5, color: kSub)),
                      ]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('목록 왼쪽에 보일 사진 (한 장)', style: TextStyle(fontSize: 12.5, color: kInk, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                const Text('없으면 니즈콕 그림이 들어가요.', style: TextStyle(fontSize: 12, color: kSub)),
                if (photo != null)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 30), foregroundColor: kSub),
                    onPressed: () => setState(() => photo = null),
                    child: const Text('사진 빼기', style: TextStyle(fontSize: 12)),
                  ),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          const Text('「니즈콕」 이름으로 올라가요. 모든 이용자가 홈·동네 이야기 「니즈콕 소식」 탭·내 정보에서 봐요.', style: TextStyle(fontSize: 12, color: kSub)),
        ]),
      );
}

// ---------------- 동네 이야기 「니즈콕 소식」 탭 (12-11 대표님) ----------------
// 웹진처럼 왼쪽 사진 + 제목·내용 네 줄 → 「더보기」 누르면 같은 탭 안에서 자세히 (위 탭은 그대로 남음)
class NewsWriteFab extends StatelessWidget {
  const NewsWriteFab({super.key});
  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
        onPressed: () async {
          final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const NewsWritePage()));
          if (ok == true) newsTick.value++;
        },
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        icon: const Icon(Icons.edit_rounded, size: 20),
        label: const Text('소식 쓰기', style: TextStyle(fontWeight: FontWeight.w700)),
      );
}

class NewsTab extends StatefulWidget {
  const NewsTab({super.key});
  @override
  State<NewsTab> createState() => _NewsTabState();
}

class _NewsTabState extends State<NewsTab> {
  List<Post>? l;
  int seen = 0;
  Post? open; // 자세히 보는 글
  final counted = <String>{};
  final sc = ScrollController();

  @override
  void initState() {
    super.initState();
    newsTick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    newsTick.removeListener(_load);
    sc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = int.tryParse(await prefGet('news.seen') ?? '') ?? 0;
    final v = await newsList(fresh: true);
    if (!mounted) return;
    setState(() {
      l = v;
      if (seen == 0) seen = s; // 처음 들어올 때 기준으로 새 글 표시 유지
      if (open != null) open = v.where((p) => p.id == open!.id).firstOrNull;
    });
    if (v.isNotEmpty && (int.tryParse(await prefGet('news.seen') ?? '') ?? 0) < v.first.at.millisecondsSinceEpoch) {
      await prefSet('news.seen', '${v.first.at.millisecondsSinceEpoch}');
      newsTick.value++;
    }
  }

  void _show(Post? p) {
    setState(() => open = p);
    if (sc.hasClients) sc.jumpTo(0);
    if (p != null && counted.add(p.id)) countView(p);
  }

  String _date(DateTime t) => '${t.year}.${t.month.toString().padLeft(2, '0')}.${t.day.toString().padLeft(2, '0')}';

  Widget _thumb(Post p, double w, double h) {
    final has = p.photos.isNotEmpty || p.thumbs.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: w,
        height: h,
        child: has
            ? Image.memory(p.thumbs.isNotEmpty ? base64Decode(p.thumbs.first) : p.photo(0), fit: BoxFit.cover, gaplessPlayback: true)
            : Container(
                color: const Color(0xFFEAF4EE),
                alignment: Alignment.center,
                child: Image.asset('assets/art/av_needzkok.png', width: w * 0.42, height: w * 0.42),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (l == null) return Container(color: Colors.white, alignment: Alignment.center, child: const CircularProgressIndicator(color: kBlue, strokeWidth: 2));
    return Container(
      color: Colors.white, // 고른 탭(흰 바탕)과 이어지게
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 96),
          children: open != null ? _detail(open!) : _list(),
        ),
      ),
    );
  }

  List<Widget> _list() => [
        const Padding(
          padding: EdgeInsets.fromLTRB(kPad, 12, kPad, 6),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '니즈콕', style: TextStyle(color: kBlue, fontWeight: FontWeight.w700)),
            TextSpan(text: '의 새 기능과 고친 점을 알려 드려요'),
          ]), style: TextStyle(fontSize: 12.5, color: kSub)),
        ),
        if (l!.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: Text('아직 올라온 소식이 없어요.', style: TextStyle(fontSize: 13.5, color: kMute)))),
        for (var i = 0; i < l!.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: kPad, endIndent: kPad, color: Color(0xFFEFF1F4)),
          _row(l![i]),
        ],
      ];

  // 웹진 한 줄: 왼쪽 사진 · 오른쪽 제목 + 내용 네 줄 + 날짜·조회 · 더보기
  Widget _row(Post p) {
    final isNew = p.at.millisecondsSinceEpoch > seen;
    return InkWell(
      onTap: () => _show(p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 14),
        child: SizedBox(
          height: 120,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _thumb(p, 104, 120),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.3, color: kInk)),
                  ),
                  if (isNew) const _NewDot(),
                ]),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(newsPlain(p.body).replaceAll(RegExp(r'\n\s*\n+'), '\n'), maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.45, color: kSub)),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Text('${_date(p.at)} · 조회 ${p.views}', style: const TextStyle(fontSize: 11, color: kMute)),
                  const Spacer(),
                  const Text('더보기 ›', style: TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w700)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _detail(Post p) {
    final n = p.photos.isNotEmpty ? p.photos.length : p.thumbs.length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad - 8, 6, kPad, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: kSub, padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => _show(null),
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            label: const Text('소식 목록', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 2, kPad, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.35, color: kInk)),
          const SizedBox(height: 8),
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.asset('assets/art/av_needzkok.png', width: 20, height: 20)),
            const SizedBox(width: 6),
            const Text('니즈콕', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
            const SizedBox(width: 8),
            Text('${_date(p.at)} · 조회 ${p.views + 1}', style: const TextStyle(fontSize: 12, color: kMute)),
          ]),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFEFF1F4)),
          const SizedBox(height: 16),
          for (var i = 0; i < n; i++) ...[
            ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.memory(p.photo(i), width: double.infinity, fit: BoxFit.fitWidth, gaplessPlayback: true)),
            const SizedBox(height: 14),
          ],
          newsRich(p.body),
          const SizedBox(height: 22),
          Row(children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kCardLine),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PostReadPage(p: p)));
                _load();
              },
              child: Text(p.comments > 0 ? '공감·댓글 ${p.comments}' : '공감·댓글 남기기', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: kSub,
                side: const BorderSide(color: kCardLine),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => _show(null),
              child: const Text('목록', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ]),
        ]),
      ),
    ];
  }
}
