// 학교 생활 (학교 담당: 본부, 대표님 요청 11-24 · 12-09 「학교 급식」→「학교 생활」 묶음)
// 「우리 아이 학교」를 등록한 집만 홈에 한 줄 카드 (처음엔 꺼져 있음, 등록하면 저절로 켜짐)
// 「지금 우리 단지」 맨 위 카드: 오늘·내일 쉬는 날(재량휴업일 등), 오전엔 오늘 급식
// 상세: 우리 아이 학교마다 탭 넷 — 급식 · 시간표(학년·반 고르기) · 학사일정(달력) · 학교 정보 / 주변 초·중·고 고르기
import 'package:flutter/material.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/home_layout.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'academy.dart';
import 'tabs.dart';
import '../../core/remote.dart';
import '../../core/back_nav.dart';

const _wd = ['월', '화', '수', '목', '금', '토', '일'];
String _dayLabel(DateTime d, DateTime now) {
  final n = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (n == 0) return '오늘';
  if (n == 1) return '내일';
  return '${d.month}/${d.day}(${_wd[d.weekday - 1]})';
}

class SchoolFeature extends Feature {
  @override
  String get id => 'school';
  @override
  String get name => '학교 생활';
  @override
  String get icon => 'school';
  @override
  Slot get slot => Slot.tool;
  @override
  int get order => 62;
  @override
  String get version => '0.4.2';
  @override
  bool get ready => true;
  @override
  int get mainOrder => 3;

  @override
  Widget? mainCard(BuildContext context, Complex c) => _Card(f: this, c: c);

  @override
  Widget page(BuildContext context, Complex c) => _Page(c: c);

  @override
  Future<Brief?> brief(Complex c, DateTime now) async {
    final mine = await mySchoolList(c);
    if (mine.isEmpty) return null;
    for (final s in mine) {
      for (final (d, ev) in s.eventsWithin(now, 1)) {
        if (!isOff(ev)) continue;
        final when = _dayLabel(d, now);
        return Brief(icon: 'school', kicker: '우리 아이 학교 · ${s.name}', bold: '$when ', hot: ev, sub: when == '내일' ? '아이 맡길 곳·도시락 미리 챙기세요' : '오늘은 학교에 안 가요', score: when == '내일' ? 80 : 70);
      }
    }
    if (now.weekday <= 5 && now.hour < 13) {
      final s = mine.first;
      final m = s.meals[ymd(now)];
      if (m != null && m.dishes.isNotEmpty) {
        // 12-09: 「급식 알림」 단추를 없앰 — 우리 아이 학교를 등록한 집은 평일 오전 알림판에 오늘 급식을 늘 먼저
        return Brief(icon: 'school', kicker: '오늘 급식 · ${s.name}', bold: m.dishes.first, rest: m.dishes.length > 1 ? ' · ${m.dishes.skip(1).take(2).join(' · ')}' : '', sub: m.cal, score: 85);
      }
    }
    return null;
  }
}

class _Card extends StatefulWidget {
  final Feature f;
  final Complex c;
  const _Card({required this.f, required this.c});
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  @override
  void initState() {
    super.initState();
    loadMySchools().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<String>>(
        valueListenable: mySchools,
        builder: (_, ids, __) {
          if (ids.isEmpty) {
            return MainRowCard(
              icon: 'school',
              bold: '우리 아이',
              thin: '학교 생활',
              sub: '학교를 등록하면 급식·시간표·쉬는 날을 알려 드려요',
              subLines: 1,
              trailing: SizedBox(width: 72, child: Btn('등록', primary: true, h: 38, onTap: () => openFeature(context, widget.f))),
              onTap: () => openFeature(context, widget.f),
            );
          }
          return FutureBuilder<List<School>>(
            future: mySchoolList(widget.c),
            builder: (_, snap) {
              final now = DateTime.now();
              final l = snap.data ?? const <School>[];
              final s = l.isEmpty ? null : l.first;
              final m = s?.mealOn(now);
              final off = s == null ? null : s.eventsWithin(now, 3).where((e) => isOff(e.$2)).firstOrNull;
              return MainRowCard(
                icon: 'school',
                bold: s?.name ?? '우리 아이 학교',
                thin: m == null ? '' : '${_dayLabel(m.$1, now)} 급식',
                sub: m == null ? '학교가 나이스에 급식을 아직 안 올렸어요' : m.$2.dishes.take(4).join(' · '),
                trailing: off != null ? MainValue(_dayLabel(off.$1, now), off.$2.length > 6 ? '${off.$2.substring(0, 6)}…' : off.$2) : const Icon(Icons.chevron_right_rounded, color: kSub),
                onTap: () => openFeature(context, widget.f),
              );
            },
          );
        },
      );
}

class _Page extends StatefulWidget {
  final Complex c;
  const _Page({required this.c});
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  var pick = 0; // 학교가 둘 이상일 때 보고 있는 학교 (12-09)
  Map<String, School> far = const {}; // 12-15: 전국 검색으로 고른 다른 지역 학교
  Future<List<School>>? farQ; // 3km 밖 이름 검색 결과
  late final Future<List<School>> near = nearSchools(widget.c).then((v) async {
    await loadMySchools();
    far = await farSchools();
    await Future.wait([for (final id in mySchools.value) if (!v.any((s) => s.id == id) && far[id] != null) loadLive(far[id]!)]);
    await Future.wait([for (final s in v) if (mySchools.value.contains(s.id)) loadLive(s)]);
    return v;
  });

  @override
  void initState() {
    super.initState();
    loadMySchools().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _toggle(School s) async {
    final ids = [...mySchools.value];
    if (ids.contains(s.id)) {
      ids.remove(s.id);
    } else {
      ids.add(s.id);
      if (s.area.isNotEmpty) {
        await rememberFar(s); // 다른 지역 학교 — 이 휴대폰에 적어 둠
        far = await farSchools();
      }
      await loadLive(s); // 고르자마자 급식·학사일정을 나이스에서 바로
      await setHomeCardOn('m:school'); // 등록하면 홈에 학교 카드가 보이게
    }
    await setMySchools(ids);
    if (mounted) setState(() {});
  }

  var q = '';
  var searching = false;
  var kindTab = '초'; // 12-12 대표님: 학교가 너무 길어 초·중·고 탭으로 나눔

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: kBg,
      // 12-11 화면 규칙: 흰 머리 줄 고정 + 그림은 목록과 같이 올라감
      body: FloatHeadPage(title: '학교 생활',
 child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: ScrollArtStack(
              height: 320 + floatHeadH(context),
              art: Stack(children: [
        // 대표님 사진(11-25): 위쪽 학교 사진, 아래로 갈수록 바탕색에 녹아듦
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 320 + floatHeadH(context), // 12-10 대표님: 상자를 30% 내려 학교 그림이 더 보이게
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              Positioned(left: 0, right: 0, top: 0, bottom: 2, child: artImage('assets/art/school_head.jpg', fit: BoxFit.cover, alignment: Alignment.centerRight, filterQuality: FilterQuality.high) /* 12-02 대표님: 실사 사진 → 입체 애니메이션풍 학교 */),
              // 아래 끝을 바탕색으로 덮어 녹임 (사진 끝 줄이 남지 않게 — 페이드 효과 대신 덮개)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [kBg.withValues(alpha: 0), kBg.withValues(alpha: 0), kBg, kBg], stops: const [0, 0.8, 1, 1]), // 12-10: 뿌옇게 번지는 구간은 아래 끝 20%만
                ),
              ),
            ]),
            ),
        ),
        // 글자 쪽(왼쪽)만 옅게 밝혀 읽기 쉽게
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 120, // 12-10 대표님 「필터 핀트가 안 맞음」: 글자 뒤만 옅게, 그림(나무·학교)엔 덮지 않음
          child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xCCFFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)], stops: [0, 0.35, 0.6]))),
        ),
              ]),
              child: FutureBuilder<List<School>>(
          future: near,
          builder: (context, snap) {
            final all = snap.data ?? const <School>[];
            final mine = [
              for (final id in mySchools.value)
                if (all.any((s) => s.id == id)) all.firstWhere((s) => s.id == id) else if (far[id] != null) far[id]!,
            ];
            final others = all.where((s) => !mine.contains(s) && (q.isEmpty || s.name.contains(q))).toList();
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(padding: EdgeInsets.fromLTRB(kPad, floatHeadH(context) + 6, kPad, 32), children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 2, 0, 0),
                    child: Text('급식·시간표·학사일정을 한곳에서.\n학교가 나이스에 올린 자료라 바뀔 수 있어요.', style: TextStyle(fontSize: 12.5, color: Color(0xFF3F4756), height: 1.4)),
                  ),
                  const SizedBox(height: 145),
                  if (snap.connectionState != ConnectionState.done)
                    const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: kBlue, strokeWidth: 2)))
                  else ...[
                    if (mine.isNotEmpty) ...[
                      Builder(builder: (_) {
                        final i = pick.clamp(0, mine.length - 1).toInt();
                        final sc = mine[i];
                        return _Mine(
                          key: ValueKey('mine${sc.id}'),
                          s: sc,
                          c: widget.c,
                          now: now,
                          onRemove: () => _toggle(sc),
                          switcher: mine.length < 2 ? null : _SchoolSwitch(names: [for (final m in mine) shortSchool(m.name)], on: i, onTap: (k) => setState(() => pick = k)),
                        );
                      }),
                      const SizedBox(height: 14),
                    ],
                    const SizedBox(height: 10),
                    Row(children: [
                      Container(width: 3, height: 18, decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 9),
                      Expanded(child: MixTitle(mine.isEmpty ? '우리 아이 학교를' : '다른 학교', mine.isEmpty ? '골라 주세요' : '더 고르기', size: 16)),
                      OutlinedButton.icon(
                        onPressed: () => setState(() {
                          searching = !searching;
                          if (!searching) {
                            q = '';
                            farQ = null;
                          }
                        }),
                        icon: Icon(searching ? Icons.close_rounded : Icons.search_rounded, size: 17),
                        label: Text(searching ? '닫기' : '학교 검색'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kBlue,
                          side: const BorderSide(color: Color(0xFFC8F2DA)),
                          shape: const StadiumBorder(),
                          backgroundColor: Colors.white,
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.fromLTRB(12, 0, 14, 0),
                          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ]),
                    if (searching) ...[
                      const SizedBox(height: 10),
                      TextField(
                        autofocus: true,
                        onChanged: (v) => setState(() {
                          q = v.trim();
                          farQ = q.replaceAll(' ', '').length >= 2 ? searchSchools(q) : null; // 12-15: 3km 밖은 전국에서
                        }),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: '학교 이름 (전국 어디든 · 예: 대명여고)',
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: kSub),
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: kLine)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: kLine)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: kBlue)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (all.isEmpty)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('단지 3km 안 학교 자료를 모으고 있어요', style: T.small, textAlign: TextAlign.center)),
                    if (all.isNotEmpty && others.isEmpty && farQ == null)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('찾는 학교가 없어요', style: T.small, textAlign: TextAlign.center)),
                    // 12-15 대표님: 단지 3km 밖 학교(다른 지역 자녀·손주 학교)도 이름으로 — 전국 검색 결과
                    if (searching && farQ != null)
                      FutureBuilder<List<School>>(
                        future: farQ,
                        builder: (context, fs) {
                          final ids = {for (final s in all) s.id, for (final s in mine) s.id};
                          final list = (fs.data ?? const <School>[]).where((s) => !ids.contains(s.id)).toList();
                          if (fs.connectionState != ConnectionState.done) {
                            return const Padding(padding: EdgeInsets.all(18), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: kBlue, strokeWidth: 2))));
                          }
                          if (list.isEmpty) {
                            return others.isNotEmpty ? const SizedBox.shrink() : const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('찾는 학교가 없어요', style: T.small, textAlign: TextAlign.center));
                          }
                          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(4, 14, 0, 6),
                              child: Text('다른 지역 학교', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kSub)),
                            ),
                            const Divider(height: 1, color: kLine),
                            for (final (i, s) in list.indexed) ...[
                              if (i > 0) const Divider(height: 1, color: kLine),
                              InkWell(
                                onTap: () => _toggle(s),
                                child: SizedBox(
                                  height: 54,
                                  child: Row(children: [
                                    const SizedBox(width: 4),
                                    const LineIcon('school', size: 26),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
                                    Text(s.area, style: const TextStyle(fontSize: 12, color: kSub)),
                                    const SizedBox(width: 12),
                                    const Icon(Icons.add_circle_outline_rounded, color: kBlue, size: 24),
                                    const SizedBox(width: 4),
                                  ]),
                                ),
                              ),
                            ],
                            const Divider(height: 1, color: kLine),
                          ]);
                        },
                      ),
                    // 12-12 대표님: 초·중·고를 한 줄로 길게 늘어놓지 말고 탭으로 나눔 (동네이야기 상자 탭)
                    if (others.isNotEmpty)
                      Builder(builder: (_) {
                        final kinds = [for (final k in ['초', '중', '고']) if (others.any((s) => s.kind == k)) k];
                        final cur = kinds.contains(kindTab) ? kindTab : kinds.first;
                        const names = {'초': '초등학교', '중': '중학교', '고': '고등학교'};
                        final list = others.where((s) => s.kind == cur).toList();
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          BoxTabs(
                            labels: [for (final k in kinds) '${names[k]} ${others.where((s) => s.kind == k).length}'],
                            on: kinds.indexOf(cur),
                            height: 40,
                            fontSize: 13.5,
                            onTap: (i) => setState(() => kindTab = kinds[i]),
                          ),
                          for (final (i, s) in list.indexed) ...[
                            if (i > 0) const Divider(height: 1, color: kLine),
                            InkWell(
                              onTap: () => _toggle(s),
                              child: SizedBox(
                                height: 54,
                                child: Row(children: [
                                  const SizedBox(width: 4),
                                  const LineIcon('school', size: 26),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
                                  Text(distText(meters(widget.c.pos, s.pos)), style: const TextStyle(fontSize: 12, color: kSub)),
                                  const SizedBox(width: 12),
                                  const Icon(Icons.add_circle_outline_rounded, color: kBlue, size: 24),
                                  const SizedBox(width: 4),
                                ]),
                              ),
                            ),
                          ],
                          const Divider(height: 1, color: kLine),
                        ]);
                      }),
                  ],
                ]),
              ),
            );
          },
        ),
            ),
          )),
    );
  }
}

// 초·중·고 묶음: 옅은 파랑 머리 띠 + 흰 목록
// 우리 아이 학교: 이름 · 급식 알림 · 별(빼기) / 다가오는 쉬는 날·행사 알약 / 날짜별 급식 줄 (대표님 시안 11-25)
class _Mine extends StatefulWidget {
  final School s;
  final Complex c;
  final DateTime now;
  final VoidCallback onRemove;
  final Widget? switcher; // 학교가 둘 이상일 때 바꿔 보기 스위치 (12-09)
  const _Mine({super.key, required this.s, required this.c, required this.now, required this.onRemove, this.switcher});
  @override
  State<_Mine> createState() => _MineState();
}

class _MineState extends State<_Mine> {
  var tab = 0; // 0 급식 · 1 시간표 · 2 학사일정 · 3 학교 정보

  @override
  Widget build(BuildContext context) {
    final s = widget.s, now = widget.now;
    final ev = s.eventsWithin(now, 30);
    final days = <(DateTime, Meal)>[];
    for (var i = 0; i < 10 && days.length < 5; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      final m = s.meals[ymd(d)];
      if (m != null) days.add((d, m));
    }
    return Container(
      decoration: cardBox(), // 12-10 대표님: 바깥 상자는 다른 화면과 같은 둥글기·그림자
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const SizedBox(width: 4),
          const LineIcon('school', size: 32),
          const SizedBox(width: 10),
          Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, letterSpacing: -0.6))),
          // 12-09 대표님: 급식 알림·별 단추 빼고 — 학교가 둘 이상이면 집/현위치처럼 바꿔 보는 스위치, 빼기는 「⋯」 안에
          if (widget.switcher != null) ...[const SizedBox(width: 6), widget.switcher!],
          PopupMenuButton<String>(
            tooltip: '더 보기',
            icon: const Icon(Icons.more_vert_rounded, size: 22, color: kSub),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
            onSelected: (v) async {
              if (v != 'del') return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  content: Text('${s.name}을(를) 우리 아이 학교에서 뺄까요?', style: const TextStyle(fontSize: 14.5, height: 1.5)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소', style: TextStyle(color: kSub))),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('빼기', style: TextStyle(color: Color(0xFFD13B40), fontWeight: FontWeight.w800))),
                  ],
                ),
              );
              if (ok == true) widget.onRemove();
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'del', child: Text('우리 아이 학교에서 빼기', style: TextStyle(fontSize: 14)))],
          ),
        ]),
        // 다가오는 쉬는 날 하나만 (나머지 일정은 「학사일정」 탭)
        if (ev.any((e) => isOff(e.$2))) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Builder(builder: (_) {
              final (d, n) = ev.firstWhere((e) => isOff(e.$2));
              return Container(
                padding: const EdgeInsets.fromLTRB(10, 5, 13, 5),
                decoration: BoxDecoration(color: const Color(0x14E5484D), borderRadius: BorderRadius.circular(2)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.calendar_month_rounded, size: 14, color: Color(0xFFD13B40)),
                  const SizedBox(width: 5),
                  Text('${_dayLabel(d, now)} $n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD13B40))),
                ]),
              );
            }),
          ),
        ],
        const SizedBox(height: 10),
        SchoolTabs(on: tab, onTap: (i) => setState(() => tab = i)),
        const SizedBox(height: 6),
        if (tab == 0) ...[
          if (days.isEmpty) const Padding(padding: EdgeInsets.fromLTRB(4, 12, 4, 12), child: Text('학교가 나이스에 앞으로 열흘 급식을 아직 안 올렸어요', style: T.tiny)),
          for (final (i, (d, m)) in days.indexed) ...[
            if (i > 0 && ymd(days[i - 1].$1) != ymd(now)) const Divider(height: 1, color: kLine, indent: 6, endIndent: 6),
            _MealRow(label: _dayLabel(d, now), today: ymd(d) == ymd(now), m: m),
          ],
        ],
        if (tab == 1) SchoolTimeTab(key: ValueKey('t${s.id}'), s: s, now: now),
        if (tab == 2) SchoolSchedTab(s: s, now: now),
        if (tab == 3) SchoolInfoTab(s: s, c: widget.c),
        if (tab == 4) SchoolAcademyTab(key: ValueKey('a${s.id}'), s: s, c: widget.c),
      ]),
    );
  }
}

class _MealRow extends StatelessWidget {
  final String label;
  final bool today;
  final Meal m;
  const _MealRow({required this.label, required this.today, required this.m});
  @override
  Widget build(BuildContext context) {
    final near = label == '오늘' || label == '내일';
    return Container(
      margin: EdgeInsets.symmetric(vertical: today ? 4 : 0),
      padding: const EdgeInsets.fromLTRB(8, 11, 8, 11),
      decoration: today ? BoxDecoration(color: const Color(0xFFF1FCF6), borderRadius: BorderRadius.circular(2)) : null,
      child: Row(children: [
        Container(
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: today ? kBlue : const Color(0xFFE9F8EF), borderRadius: BorderRadius.circular(2)),
          child: Text(label, style: TextStyle(fontSize: near ? 13 : 12, fontWeight: FontWeight.w800, color: today ? Colors.white : const Color(0xFF18452B), letterSpacing: -0.3)),
        ),
        // 12-09 대표님: 숟가락 아이콘은 빼고 반찬 칸을 넓게
        const SizedBox(width: 12),
        // 반찬 이름 가운데서 줄이 갈리지 않게 (대표님 규칙) — 글자 사이를 붙이고 「 · 」에서만 줄바꿈
        Expanded(child: Text(m.dishes.map((d) => d.split('').join('\u2060')).join('\u00A0· '), style: const TextStyle(fontSize: 13, height: 1.4, color: kInk, letterSpacing: -0.2))),
      ]),
    );
  }
}

/// 학교 이름 줄이기: 인천은송초등학교 → 은송초
String shortSchool(String n) {
  var t = n.trim();
  for (final p in const ['서울', '부산', '대구', '인천', '광주', '대전', '울산', '세종', '경기', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주']) {
    if (t.startsWith(p) && t.length > p.length + 4) {
      t = t.substring(p.length);
      break;
    }
  }
  return t.replaceAll('초등학교', '초').replaceAll('중학교', '중').replaceAll('고등학교', '고');
}

/// 우리 아이 학교 바꿔 보기 — 홈 「집 | 현위치」처럼 옅은 회색 바탕 + 고른 쪽만 녹색 (12-09)
class _SchoolSwitch extends StatelessWidget {
  final List<String> names;
  final int on;
  final ValueChanged<int> onTap;
  const _SchoolSwitch({required this.names, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(2), border: Border.all(color: const Color(0xFFE3E6EA))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, n) in names.indexed)
            InkWell(
              borderRadius: BorderRadius.circular(2),
              onTap: i == on ? null : () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 28,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(color: i == on ? kBlue : Colors.transparent, borderRadius: BorderRadius.circular(2)),
                child: Text(n, maxLines: 1, style: TextStyle(fontSize: 12.5, letterSpacing: -0.3, fontWeight: i == on ? FontWeight.w800 : FontWeight.w600, color: i == on ? Colors.white : kSub)),
              ),
            ),
        ]),
      );
}
