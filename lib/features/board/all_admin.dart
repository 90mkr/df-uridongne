// 12-10 대표님: 관리자 「전체 글 보기」 — 다른 지역·단지에서 쓴 글까지 전국 모든 글을 최신순으로.
// 누르면 글 보기(관리자는 지우기 가능). 관리자 계정에서만 내 정보에 줄이 보인다.
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import 'data.dart';
import 'page.dart' show PostReadPage;
import '../../core/back_nav.dart';

void openAllPostsAdmin(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const AllPostsAdminPage()));

class AllPostsAdminPage extends StatefulWidget {
  const AllPostsAdminPage({super.key});
  @override
  State<AllPostsAdminPage> createState() => _AllPostsAdminPageState();
}

class _AllPostsAdminPageState extends State<AllPostsAdminPage> {
  List<Post>? l;
  String scope = ''; // '' 전체 · c 단지 · a 동네 · n 전국톡

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await loadAreas();
    final v = await allPostsForAdmin();
    if (mounted) setState(() => l = v);
  }

  String _scopeOf(Post p) => p.cid == 'all' ? 'n' : p.cid.startsWith('a_') ? 'a' : 'c';

  String _where(Post p) {
    final aid = p.cid.startsWith('a_') ? p.cid.substring(2) : p.area;
    final a = areaById(aid);
    final region = a == null ? '' : '${a.sido} ${a.name}';
    return switch (_scopeOf(p)) {
      'n' => '전국톡',
      'a' => region.isEmpty ? '우리 동네' : '$region · 동네',
      _ => [if (region.isNotEmpty) region, if (p.cn.isNotEmpty) p.cn else '단지'].join(' · '),
    };
  }

  @override
  Widget build(BuildContext context) {
    final rows = (l ?? const <Post>[]).where((p) => scope.isEmpty || _scopeOf(p) == scope).toList();
    const tabs = [('', '전체'), ('c', '단지'), ('a', '동네'), ('n', '전국톡')];
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        
        automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('전체 글 보기 (관리자)'),
      ),
      body: l == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 40), children: [
                Row(children: [
                  for (final t in tabs) ...[
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(5),
                        onTap: () => setState(() => scope = t.$1),
                        child: Container(
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scope == t.$1 ? kInk : Colors.white,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: scope == t.$1 ? kInk : const Color(0xFFD7DCE3)),
                          ),
                          child: Text(t.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: scope == t.$1 ? Colors.white : kSub)),
                        ),
                      ),
                    ),
                    if (t != tabs.last) const SizedBox(width: 6),
                  ],
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 10, 0, 8),
                  child: Text('최근 글 ${rows.length}개 · 전국 모든 단지·동네 (니즈콕 소식 제외)', style: const TextStyle(fontSize: 12, color: kSub)),
                ),
                if (rows.isEmpty) const Padding(padding: EdgeInsets.only(top: 50), child: Center(child: Text('글이 없어요', style: TextStyle(color: kMute)))),
                if (rows.isNotEmpty)
                  Container(
                    decoration: cardBox(),
                    child: Column(children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0xFFEFF1F4)),
                        _row(rows[i]),
                      ],
                    ]),
                  ),
              ]),
            ),
    );
  }

  Widget _row(Post p) => InkWell(
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => PostReadPage(p: p)));
          _load(); // 지웠을 수도 있어서
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${catName(p.cat)}  ', style: const TextStyle(fontSize: 12, color: kSub, fontWeight: FontWeight.w700)),
                TextSpan(text: p.title),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: kInk),
            ),
            const SizedBox(height: 3),
            Row(children: [
              Expanded(
                child: Text('${_where(p)} · ${p.name.isEmpty ? '이웃' : p.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kSub)),
              ),
              const SizedBox(width: 8),
              if (p.comments > 0) Text('댓글 ${p.comments} · ', style: const TextStyle(fontSize: 11.5, color: kMute)),
              Text(agoText(p.at), style: const TextStyle(fontSize: 11.5, color: kMute)),
            ]),
          ]),
        ),
      );
}
