// 편의 도구 2번 — 체크리스트 (12-13 대표님)
// 목록 여러 개 → 목록 안에 할 일. 휴대폰에 저장(prefSet 'handy.check' — 로그인하면 설정 백업에 같이 실림).
// 참고 앱보다 낫게: 진행 막대, 자주 쓰는 목록 견본(장보기·여행 짐·이사·캠핑), 끝낸 항목은 아래로,
// 밀어서 지우기 + 되돌리기, 길게 눌러 고치기, 「모두 해제」(여행 짐처럼 다시 쓰는 목록), 「끝낸 항목 지우기」.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

const _key = 'handy.check';

class CItem {
  String t;
  bool done;
  CItem(this.t, [this.done = false]);
  Map<String, dynamic> toJson() => {'t': t, 'd': done};
}

class CList {
  String name;
  final List<CItem> items;
  CList(this.name, [List<CItem>? items]) : items = items ?? [];
  int get done => items.where((e) => e.done).length;
  Map<String, dynamic> toJson() => {'n': name, 'i': [for (final e in items) e.toJson()]};
  static CList from(Map m) => CList('${m['n'] ?? ''}', [for (final e in (m['i'] as List? ?? [])) CItem('${e['t'] ?? ''}', e['d'] == true)]);
}

// 견본 (12-13) — 누르면 항목이 채워진 새 목록
const _samples = <(String, List<String>)>[
  ('장보기', ['우유', '계란', '두부', '대파', '양파', '휴지']),
  ('여행 짐', ['신분증·여권', '충전기·보조배터리', '세면도구', '갈아입을 옷', '상비약', '우산']),
  ('이사 준비', ['이사업체 예약', '전입신고', '인터넷·TV 이전', '도시가스 정산', '관리비 정산', '우편물 주소 변경']),
  ('캠핑', ['텐트', '침낭', '랜턴', '버너·가스', '아이스박스', '쓰레기봉투']),
];

// 저장소 — 목록 화면과 목록 안 화면이 같이 씀
class _Store extends ChangeNotifier {
  final lists = <CList>[];
  bool loaded = false;
  Future<void> load() async {
    final s = await prefGet(_key);
    if (s != null) {
      try {
        lists..clear()..addAll([for (final m in jsonDecode(s) as List) CList.from(m as Map)]);
      } catch (_) {}
    }
    loaded = true;
    notifyListeners();
  }

  void save() {
    prefSet(_key, jsonEncode([for (final l in lists) l.toJson()]));
    notifyListeners();
  }
}

final _store = _Store();

class ChecklistPage extends StatefulWidget {
  const ChecklistPage({super.key});
  @override
  State<ChecklistPage> createState() => _ChecklistPageState();
}

class _ChecklistPageState extends State<ChecklistPage> {
  @override
  void initState() {
    super.initState();
    _store.load();
  }

  Future<void> _new([(String, List<String>)? sample]) async {
    final name = sample?.$1 ?? await _ask(context, '새 목록', '목록 이름 (예: 주말 할 일)', '', '만들기');
    if (name == null || name.trim().isEmpty) return;
    final l = CList(name.trim(), [for (final t in sample?.$2 ?? const <String>[]) CItem(t)]);
    _store.lists.add(l);
    _store.save();
    if (mounted) _open(l);
  }

  void _open(CList l) => Navigator.push(context, MaterialPageRoute(builder: (_) => _ListPage(l: l)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          if (!_store.loaded) return const SizedBox();
          final ls = _store.lists;
          return ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 30), children: [
            if (ls.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                  Text('할 일·살 것·챙길 것을\n목록으로 만들어 하나씩 지워 보세요', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.3, letterSpacing: -0.5)),
                  SizedBox(height: 6),
                  Text('목록은 이 휴대폰에 저장돼요.', style: TextStyle(fontSize: 12, color: kSub)),
                ]),
              ),
            for (final l in ls) ...[_card(l), const SizedBox(height: 10)],
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(kRadius),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRadius),
                onTap: _new,
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_rounded, size: 19, color: kBlue),
                    SizedBox(width: 4),
                    Text('새 목록 만들기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kBlue)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 26),
            const Text('견본으로 바로 시작', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('항목이 미리 채워진 목록이 생겨요. 고쳐 쓰시면 돼요.', style: TextStyle(fontSize: 11.5, color: kMute)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in _samples)
                Material(
                  color: const Color(0xFFF3F5F4),
                  borderRadius: BorderRadius.circular(99),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => _new(s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      child: Text('+ ${s.$1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
            ]),
          ]);
        },
      );

  Widget _card(CList l) {
    final n = l.items.length, d = l.done, all = n > 0 && d == n;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => _open(l),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          // 12-20 대표님: 바탕색 없이 그림자만 있어 그림자가 안으로 비쳐 「때 탄 듯」 → 흰 바탕
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: all ? kMute : kInk))),
                  const SizedBox(width: 8),
                  Text(n == 0 ? '항목 없음' : all ? '다 했어요' : '$d / $n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: all ? kBlue : kSub)),
                ]),
                if (n > 0) ...[
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(value: d / n, minHeight: 5, backgroundColor: const Color(0xFFEDF0EE), color: kBlue),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    [for (final e in l.items) if (!e.done) e.t].take(4).join(' · ').ifEmpty('모두 끝냈어요'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kMute),
                  ),
                ],
              ]),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 20, color: kMute),
          ]),
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String s) => isEmpty ? s : this;
}

// 이름 묻기 창
Future<String?> _ask(BuildContext context, String title, String hint, String init, String ok) {
  final ctl = TextEditingController(text: init);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        maxLength: 40,
        textInputAction: TextInputAction.done,
        onSubmitted: (v) => Navigator.pop(ctx, v),
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF5F7F6),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide.none),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: kSub))),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(ok, style: const TextStyle(color: kBlue, fontWeight: FontWeight.w800))),
      ],
    ),
  );
}

// ---------------- 목록 안 ----------------
class _ListPage extends StatefulWidget {
  final CList l;
  const _ListPage({required this.l});
  @override
  State<_ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<_ListPage> {
  int tab = 0; // 전체 · 남은 것 · 끝낸 것
  final ctl = TextEditingController();
  final focus = FocusNode();
  ScaffoldMessengerState? _msg;
  Timer? _undoT;
  CList get l => widget.l;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _msg = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // 12-13 대표님: 「되돌리기」 알림이 화면을 나가도 안 사라짐 — 되돌리기 단추가 있는 알림은 저절로 안 닫히는 경우가 있어 직접 닫는다
    _undoT?.cancel();
    _msg?.hideCurrentSnackBar();
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  void _save() {
    _store.save();
    setState(() {});
  }

  void _add() {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    // 끝낸 항목 위(남은 것의 맨 끝)에 넣음
    final at = l.items.indexWhere((e) => e.done);
    l.items.insert(at < 0 ? l.items.length : at, CItem(t));
    ctl.clear();
    focus.requestFocus(); // 장보기처럼 연달아 넣기
    _save();
  }

  void _toggle(CItem e) {
    HapticFeedback.selectionClick();
    e.done = !e.done;
    // 끝낸 것은 아래로, 다시 살린 것은 남은 것 끝으로
    l.items.remove(e);
    final at = l.items.indexWhere((x) => x.done);
    l.items.insert(e.done ? l.items.length : (at < 0 ? l.items.length : at), e);
    _save();
  }

  void _remove(CItem e) {
    final i = l.items.indexOf(e);
    l.items.removeAt(i);
    _save();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('「${e.t}」 지웠어요'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(label: '되돌리기', onPressed: () {
          l.items.insert(i.clamp(0, l.items.length), e);
          _save();
        }),
      ));
    _undoT?.cancel();
    _undoT = Timer(const Duration(seconds: 4), () => _msg?.hideCurrentSnackBar());
  }

  Future<void> _edit(CItem e) async {
    final t = await _ask(context, '항목 고치기', '내용', e.t, '저장');
    if (t == null || t.trim().isEmpty) return;
    e.t = t.trim();
    _save();
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'name':
        final t = await _ask(context, '목록 이름 바꾸기', '목록 이름', l.name, '저장');
        if (t != null && t.trim().isNotEmpty) {
          l.name = t.trim();
          _save();
        }
      case 'reset':
        for (final e in l.items) {
          e.done = false;
        }
        _save();
      case 'clear':
        l.items.removeWhere((e) => e.done);
        _save();
      case 'del':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
            content: Text('「${l.name}」 목록을 지울까요?\n항목 ${l.items.length}개도 함께 지워져요.', style: const TextStyle(fontSize: 14, height: 1.45)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소', style: TextStyle(color: kSub))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('지우기', style: TextStyle(color: Color(0xFFE5483D), fontWeight: FontWeight.w800))),
            ],
          ),
        );
        if (ok == true) {
          _store.lists.remove(l);
          _store.save();
          if (mounted) Navigator.pop(context);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = l.items.length, d = l.done;
    final shown = [for (final e in l.items) if (tab == 0 || (tab == 1 && !e.done) || (tab == 2 && e.done)) e];
    return DetailPage(
      title: l.name,
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_horiz_rounded, color: kInk),
          color: Colors.white,
          surfaceTintColor: Colors.white,
          onSelected: _menu,
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'name', child: Text('이름 바꾸기', style: TextStyle(fontSize: 14))),
            if (d > 0) const PopupMenuItem(value: 'reset', child: Text('모두 체크 해제 (다시 쓰기)', style: TextStyle(fontSize: 14))),
            if (d > 0) const PopupMenuItem(value: 'clear', child: Text('끝낸 항목 지우기', style: TextStyle(fontSize: 14))),
            const PopupMenuItem(value: 'del', child: Text('목록 지우기', style: TextStyle(fontSize: 14, color: Color(0xFFE5483D)))),
          ],
        ),
      ],
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 0),
          child: Row(children: [
            Expanded(
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), color: Colors.white),
                alignment: Alignment.center,
                child: TextField(
                  controller: ctl,
                  focusNode: focus,
                  maxLength: 60,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14.5),
                  decoration: const InputDecoration(isDense: true, border: InputBorder.none, counterText: '', hintText: '새 항목 넣기', hintStyle: TextStyle(color: kMute)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: ctl.text.trim().isEmpty ? null : _add,
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  disabledBackgroundColor: const Color(0xFFDCE7E1),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
                ),
                child: const Text('추가', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ),
          ]),
        ),
        if (n > 0) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 0),
            child: Row(children: [
              Text(d == n ? '모두 끝냈어요' : '$n개 중 $d개 끝냄', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: d == n ? kBlue : kSub)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: LinearProgressIndicator(value: d / n, minHeight: 5, backgroundColor: const Color(0xFFEDF0EE), color: kBlue),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 0),
            child: BoxTabs(labels: ['전체 $n', '남은 것 ${n - d}', '끝낸 것 $d'], on: tab, fontSize: 13, height: 38, onTap: (i) => setState(() => tab = i)),
          ),
        ],
        Expanded(
          child: n == 0
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 60),
                    child: Text('위 칸에 항목을 넣어 보세요', style: TextStyle(fontSize: 13, color: kMute)),
                  ),
                )
              : shown.isEmpty
                  ? Center(child: Text(tab == 1 ? '남은 항목이 없어요' : '아직 끝낸 항목이 없어요', style: const TextStyle(fontSize: 13, color: kMute)))
                  : ListView(padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 40), children: [
                      for (final e in shown)
                        Dismissible(
                          key: ObjectKey(e),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => _remove(e),
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 16),
                            color: const Color(0xFFFFECEA),
                            child: const Text('지우기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFE5483D))),
                          ),
                          child: _row(e),
                        ),
                      const SizedBox(height: 10),
                      const Text('누르면 체크 · 길게 누르면 고치기 · 왼쪽으로 밀면 지우기', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: kMute)),
                    ]),
        ),
      ]),
    );
  }

  Widget _row(CItem e) => InkWell(
        onTap: () => _toggle(e),
        onLongPress: () => _edit(e),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: e.done ? kBlue : Colors.white,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: e.done ? kBlue : const Color(0xFFB9C4BE)),
              ),
              child: e.done ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                e.t,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.3,
                  color: e.done ? kMute : kInk,
                  decoration: e.done ? TextDecoration.lineThrough : null,
                  decorationColor: kMute,
                ),
              ),
            ),
          ]),
        ),
      );
}
