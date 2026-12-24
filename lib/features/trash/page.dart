// 쓰레기·분리수거 상세 화면

import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/here.dart';
import '../../core/fb.dart';
import '../../core/me.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'art.dart';
import 'guide.dart';
import 'trash_icons.dart';
import '../../core/remote.dart';
import '../../core/back_nav.dart';

const _week = '월화수목금토일';

class TrashPage extends StatefulWidget {
  final Complex complex;
  const TrashPage({super.key, required this.complex});
  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  TrashInfo? info;
  bool loading = true;

  Complex get c => widget.complex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fresh = false}) async {
    if (fresh) forgetTrash(c);
    final i = await trashOf(c);
    if (!mounted) return;
    setState(() {
      info = i;
      loading = false;
    });
  }

  Future<void> _pickZone() async {
    final g = info?.gov;
    if (g == null) return;
    final z = await showSheet<Zone>(context, (ctx) => _ZoneList(gov: g, now: info?.zone, picks: info?.picks ?? const [], here: c.isHere));
    if (z == null) return;
    await pickZone(c, z);
    await _load(fresh: true);
  }

  Future<void> _edit() async {
    if (me == null) {
      toast(context, '로그인하면 우리 단지 요일을 알려 주실 수 있어요');
      await openLogin(context);
      if (me == null) return;
    }
    if (!mounted) return;
    final ok = await showSheet<bool>(context, (ctx) => _EditDays(complex: c, info: info));
    if (ok == true) await _load(fresh: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        // 12-11 화면 규칙: 흰 머리 줄 고정 + 그림은 아래 첫 칸 (내용과 같이 올라감)
        body: FloatHeadPage(title: '쓰레기·분리수거',
 child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: loading
                      ? Column(children: [_header(null), const Expanded(child: Center(child: CircularProgressIndicator(strokeWidth: 2)))])
                      : RefreshIndicator(
                          onRefresh: () => _load(fresh: true),
                          child: ListView(padding: const EdgeInsets.only(bottom: 34), children: _body(info!)),
                        ),
                ),
              )),
      );

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: kPad), child: w);

  List<Widget> _body(TrashInfo i) {
    final z = i.zone;
    return [
      _header(i),
      // 두 칸: 수거하지 않는 날 | 대형 폐기물 (머리 그림 아래에 살짝 겹침)
      Transform.translate(offset: const Offset(0, -16), child: _pad(_offBulk(z))),
      if (z == null && i.needPick)
        _pad(_notice(c.isHere ? '이 지역은 구역마다 배출 요일이 달라요. 지금 계신 곳의 구역을 골라 주세요.' : '이 지역은 구역마다 배출 요일이 달라요. ${c.isHome ? '집이' : '단지가'} 속한 구역을 골라 주세요.', '구역 고르기', _pickZone))
      else if (i.gov == null && (c.isHere || c.isHome))
        _pad(_notice('이 지역의 지자체 배출 정보를 찾지 못했어요. 자료가 아직 없거나 늦어지고 있어요.', '다시 찾기', () => _load(fresh: true)))
      else if (i.gov == null && !i.fromApt)
        _pad(_notice('이 지역 지자체 배출 정보가 아직 없어요. 관리사무소가 정한 요일을 알려 주시면 이웃 모두가 함께 봐요.', '요일 알려 주기', _edit)),
      if (!i.empty) ...[
        const SizedBox(height: 14),
        _pad(_todayBox(i)),
        const SizedBox(height: 12),
        _pad(_table(i)),
      ],
      if (i.fromApt) ...[
        const SizedBox(height: 8),
        _pad(_aptNote(i.apt!)),
      ],
      if (!c.isHere && !c.isHome) ...[ // 관리사무소가 정하는 요일은 아파트 단지만 (12-24)
        const SizedBox(height: 14),
        _pad(_aptBar(i)),
      ],
      if (z != null) ...[
        _pad(_head('배출 방법')),
        _pad(_methods(z)),
      ],
      _pad(const SectionBand(gap: 18)),
      _pad(_head('이건 어떻게 버려요?', big: true)),
      _pad(const GuideBox()),
      const SizedBox(height: 22),
      _pad(Text(
        [
          if (z != null) '자료: 행정안전부 생활쓰레기배출정보 (${i.gov?.gu ?? ''} 기준일 ${z.date})',
          c.isHome ? '지자체 사정에 따라 실제와 다를 수 있어요.' : '지자체 사정에 따라 실제와 다를 수 있어요. 아파트는 관리사무소 안내를 먼저 따라 주세요.',
        ].join('\n'),
        style: T.tiny,
      )),
    ];
  }

  // ── 맨 위 (대표님 시안 11-25): ← 재활용 아이콘 「쓰레기·분리수거」 + 오른쪽 그림(쓰레기통·상자·병)
  // 그림 왼쪽·아래는 바탕으로 서서히 녹여 경계선이 안 생기게
  Widget _header(TrashInfo? i) {
    final top = floatHeadH(context);
    final w = MediaQuery.of(context).size.width.clamp(0, 720).toDouble();
    // 12-01 대표님: 입체 애니메이션풍 분리배출 그림 (단지 앞 수거함), 띠 조금 높게
    final artW = (w * 0.56).clamp(190.0, 380.0);
    final artH = artW * 630 / 834;
    final h = top + (artH * 0.92).clamp(i != null && (i.zone != null || (i.gov?.zones.length ?? 0) > 1) ? 150.0 : 110.0, 260.0);
    return SizedBox(
      height: h,
      child: Stack(children: [
        // 바탕: 왼쪽 위 옅은 하늘 → 아래 화면 바탕색
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.white),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: artW + 30,
          height: artH + 10,
          child: ClipRect(child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(colors: [Color(0x00FFFFFF), Colors.white, Colors.white], stops: [0, 0.3, 1]).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, 0.85, 1]).createShader(r),
              blendMode: BlendMode.dstIn,
              child: artImage('assets/art/trash_head.jpg', fit: BoxFit.cover, alignment: Alignment.centerRight, filterQuality: FilterQuality.medium),
            ),
          )),
        ),
        // 12-12 대표님 「위쪽 디자인 보완」: 그림 왼쪽 빈자리에 우리 동네 · 제목 (아래 따로 있던 위치 줄을 올림)
        if (i != null)
          Positioned(
            left: kPad,
            right: artW * 0.55,
            top: top + 14,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                const TrashIcon('pin', size: 14, line: kBlue, fill: Color(0xFFDCF9E8)),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(i.gov == null ? c.name : c.isHere ? '현위치 · ${i.where}' : '${i.gov!.sido} ${i.gov!.gu}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kSub, letterSpacing: -0.2)),
                ),
              ]),
              const SizedBox(height: 6),
              const Text.rich(
                TextSpan(children: [
                  TextSpan(text: '언제 뭘 버리는지\n', style: TextStyle(fontWeight: FontWeight.w300)),
                  TextSpan(text: '배출 요일', style: TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: ' 한눈에', style: TextStyle(fontWeight: FontWeight.w800, color: kBlue)),
                ]),
                style: TextStyle(fontSize: 19, color: kInk, letterSpacing: -0.7, height: 1.3),
              ),
              if (i.zone != null || (i.gov?.zones.length ?? 0) > 1) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: _pickZone,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      // 12-24: 긴 구역 이름이 그림 위로 겹쳐 안 읽히던 것 — 그림 앞에서 끊음 (전체 이름은 누르면 보임)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: (w - kPad - artW * 0.86).clamp(90.0, 400.0)),
                        child: Text(i.zone?.label ?? '구역을 골라 주세요',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue)),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 17, color: kBlue),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
      ]),
    );
  }

  // 12-12: 흩어진 글+글자 단추 → 위아래 선 안에 안내 + 초록 단추 하나
  Widget _notice(String text, String btn, VoidCallback onTap) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine), bottom: BorderSide(color: kLine))),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.45, letterSpacing: -0.3))),
          const SizedBox(width: 12),
          Material(
            color: kBlue,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Text(btn, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ),
        ]),
      );

  Widget _aptNote(AptDays a) {
    final at = a.at;
    final who = [if (a.by.isNotEmpty) a.by, if (at != null) '${at.month}월 ${at.day}일'].join(' · ');
    return Text(
      '우리 단지 주민이 알려 준 요일이에요${who.isEmpty ? '' : ' ($who)'}${a.note.isNotEmpty ? '\n${a.note}' : ''}',
      style: const TextStyle(fontSize: 12, color: kSub, height: 1.4),
    );
  }

  // ── 오늘의 배출 (대표님 12-06): 요일표 위에 「오늘은 ○○ 배출일이에요」 + 내일 한 줄
  Widget _todayBox(TrashInfo i) {
    final now = DateTime.now();
    final kinds = i.kindsOn(now);
    final tmr = now.add(const Duration(days: 1));
    final tk = i.kindsOn(tmr);
    final h = kinds.isEmpty ? '' : rangeText(i.hoursOf(kinds.first));
    final hot = kinds.map((k) => kKindShort[k]).join('·');
    String nextLine() {
      if (tk.isNotEmpty) return '내일(${dayChar(tmr)}) ${tk.map((k) => kKindShort[k]).join('·')} 배출';
      final n = i.nextDay(tmr);
      if (n == null) return '';
      return '다음 배출 ${n.month}월 ${n.day}일(${dayChar(n)}) ${i.kindsOn(n).map((k) => kKindShort[k]).join('·')}';
    }

    final nl = nextLine();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),  // 12-11 대표님: 상세 화면 박스 없앰
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${now.month}월 ${now.day}일 ${dayChar(now)}요일 · 오늘',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kBlue, letterSpacing: -0.2)),
              const SizedBox(height: 5),
              Text.rich(
                kinds.isEmpty
                    ? const TextSpan(children: [
                        TextSpan(text: '오늘은 ', style: TextStyle(fontWeight: FontWeight.w400)),
                        TextSpan(text: '배출하지 않는 날', style: TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: '이에요', style: TextStyle(fontWeight: FontWeight.w400)),
                      ])
                    : TextSpan(children: [
                        const TextSpan(text: '오늘은 ', style: TextStyle(fontWeight: FontWeight.w400)),
                        TextSpan(text: hot, style: const TextStyle(fontWeight: FontWeight.w800, color: kBlue)),
                        TextSpan(text: kinds.length > 2 ? '\n배출일' : ' 배출일', style: TextStyle(fontWeight: FontWeight.w800)),
                        const TextSpan(text: '이에요', style: TextStyle(fontWeight: FontWeight.w400)),
                      ]),
                style: const TextStyle(fontSize: 17.5, color: kInk, letterSpacing: -0.6, height: 1.3),
              ),
              const SizedBox(height: 3),
              Text(kinds.isEmpty ? '오늘은 내놓지 말고 다음 배출일에 내 주세요' : (h.isEmpty ? '정해진 장소에 내 주세요' : '$h 사이에 내 주세요'),
                  style: const TextStyle(fontSize: 12.5, color: kSub, letterSpacing: -0.3)),
            ]),
          ),
          if (kinds.isNotEmpty) ...[
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final k in kinds) kindArt(k, kinds.length > 2 ? 34 : 42),
              ]),
            ),
          ] else ...[
            const SizedBox(width: 8),
            const Padding(padding: EdgeInsets.only(top: 4), child: TrashIcon('calx', size: 32, line: kSub, fill: Color(0xFFF1F3F6))),
          ],
        ]),
        if (nl.isNotEmpty) ...[
          const SizedBox(height: 11),
          Container(height: 1, color: kLine),
          const SizedBox(height: 9),
          Row(children: [
            const TrashIcon('time', size: 15, line: kSub, fill: Colors.white),
            const SizedBox(width: 5),
            Expanded(child: Text(nl, style: const TextStyle(fontSize: 12, color: kInk, fontWeight: FontWeight.w600, letterSpacing: -0.3))),
          ]),
        ],
      ]),
    );
  }

  // ── 배출 요일표 (대표님 12-06): 요일은 세로(위→아래), 품목은 가로 3칸
  // 가로 7칸은 좁은 폰에서 찌부러지고 시간 글이 잘려 보여서 뒤집음.
  // 시간 글은 「~」에서 두 줄로 나눠 잘림 없이 다 보이게 — 320px 폰까지 맞춤 (기준 360px)
  static const _green = Color(0xFF1FA463);

  Widget _table(TrashInfo i) {
    final today = dayChar(DateTime.now());
    // 12-07 대표님: 위로 떨렁 붙은 꼬리표·품목마다 적은 시간 줄이 자리만 차지 → 머리 한 줄로 정리
    // 시간이 모두 같으면 머리 오른쪽에 한 번만, 다르면 품목 이름 밑에 짧게
    final times = {for (final k in kKinds) k: rangeText(i.hoursOf(k))};
    final same = times.values.toSet().length == 1;
    const dayW = 40.0, rowH = 32.0, side = 10.0;

    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),  // 12-11 대표님: 상세 화면 박스 없앰
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 머리: 제목 + (같으면) 시간
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('배출 요일표', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5)),
            const Spacer(),
            if (same && times.values.first.isNotEmpty) ...[
              const TrashIcon('time', size: 14, line: kSub, fill: Colors.white),
              const SizedBox(width: 4),
              Text(times.values.first, style: const TextStyle(fontSize: 12, color: kSub, letterSpacing: -0.3)),
            ],
          ]),
        ),
        // 품목 머리: 그림 + 이름 (한 덩어리로 낮게)
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 12, side, 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const SizedBox(width: dayW),
            for (final k in kKinds)
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  kindArt(k, 36),
                  const SizedBox(height: 3),
                  Text(kKindShort[k]!, maxLines: 1, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.4)),
                  if (!same && times[k]!.isNotEmpty)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(times[k]!, maxLines: 1, style: const TextStyle(fontSize: 10, color: kMute, letterSpacing: -0.3)),
                    ),
                ]),
              ),
          ]),
        ),
        // 요일 줄 — 12-08 대표님: 「오늘」 글자 빼고 줄 색으로만, 체크는 동그라미 없이 작게, 줄 높이 줄이고 칸마다 세로선
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 0, side, 12),
          child: Container(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _rule))),
            child: Column(children: [
              for (final d in _week.split(''))
                Container(
                  height: rowH,
                  decoration: BoxDecoration(
                    color: d == today ? const Color(0xFFEFF9F3) : null,
                    border: const Border(top: BorderSide(color: _rule)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: dayW,
                      child: Center(
                        child: Text(d, style: TextStyle(fontSize: 13.5, fontWeight: d == today ? FontWeight.w800 : FontWeight.w600, color: d == today ? kBlue : (d == '일' ? const Color(0xFFE5484D) : kInk))),
                      ),
                    ),
                    for (final k in kKinds)
                      Expanded(
                        child: Container(
                          decoration: const BoxDecoration(border: Border(left: BorderSide(color: _rule))),
                          alignment: Alignment.center,
                          child: i.daysOf(k).contains(d)
                              ? Icon(Icons.check_rounded, size: 16, color: d == today ? kBlue : const Color(0xFF3DB678))
                              : Container(width: 4, height: 4, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFDDE1E6))),
                        ),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  static const _rule = Color(0xFFE9ECEF);

  // 입체 그림 (assets/icons/<name>.png), 없으면 선 아이콘
  Widget _art(String name, double size, Widget fallback) => Image.asset('assets/icons/$name.png', width: size, height: size, errorBuilder: (_, __, ___) => fallback);

  // 품목 입체 그림 (assets/icons/trash_g·f·r.png). 그림이 아직 없으면 선 아이콘으로
  Widget kindArt(String k, double size) {
    const line = {'g': 'bin', 'f': 'f', 'r': 'r'};
    return Image.asset(
      'assets/icons/trash_$k.png',
      width: size,
      height: size,
      errorBuilder: (_, __, ___) => TrashIcon(line[k] ?? 'bin', size: size * 0.75, line: kBlue, fill: const Color(0xFFDCF9E8)),
    );
  }

  // ── 관리사무소 요일 알려 주기 띠
  Widget _aptBar(TrashInfo i) => InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: _edit,
        child: Container(
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 10), // 12-12: 연두 바탕 뺌
          child: Row(children: [
            const TrashIcon('mega', size: 24, line: kBlue, fill: Color(0xFFDCF9E8)),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                i.fromApt ? '우리 단지 요일이 바뀌었나요? 고쳐 주세요' : '관리사무소가 정한 요일이 다른가요? 우리 단지 요일 알려 주기',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: -0.3),
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: kSub),
          ]),
        ),
      );

  Widget _head(String t, {bool big = false}) => Padding(
        padding: EdgeInsets.fromLTRB(0, big ? 2 : 28, 0, 12),
        child: Row(children: [
          Container(width: 3, height: big ? 20 : 17, decoration: BoxDecoration(color: big ? _green : kBlue, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(t, style: TextStyle(fontSize: big ? 19 : 16.5, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        ]),
      );

  // ── 배출 방법 카드 3장 (일반·음식물·재활용)
  static const _cardStyle = {
    'g': ('bag', [Color(0xFFEBFCF2), Color(0xFFF7FEF9)], Color(0xFF35AF67)),
    'f': ('food', [Color(0xFFFFF0E0), Color(0xFFFFF9F2)], Color(0xFFF08A1C)),
    'r': ('recy', [Color(0xFFE3F5EB), Color(0xFFF3FBF6)], _green),
  };

  Widget _methods(Zone z) {
    final ks = [for (final k in kKinds) if ((z.method[k] ?? '').isNotEmpty) k];
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var n = 0; n < ks.length; n++) ...[
          if (n > 0) const SizedBox(width: 8),
          Expanded(child: _methodCard(z, ks[n])),
        ],
      ]),
    );
  }

  Widget _methodCard(Zone z, String k) {
    final st = _cardStyle[k]!;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _methodSheet(z, k),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: st.$2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: SizedBox(height: 62, child: Image.memory(trashArt[st.$1]!, fit: BoxFit.contain, gaplessPlayback: true))),
          const SizedBox(height: 8),
          Text(kKindName[k]!, maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          const SizedBox(height: 4),
          Text(keepWords(z.method[k]!), maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Color(0xFF454A55), height: 1.4, letterSpacing: -0.3)),
          const Spacer(),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.bottomRight,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: st.$3, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const TrashIcon('arrow', size: 16, line: Colors.white, weight: 4),
            ),
          ),
        ]),
      ),
    );
  }

  void _methodSheet(Zone z, String k) {
    final h = rangeText(z.hours[k] ?? const []);
    showSheet<void>(
      context,
      (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            SizedBox(height: 48, child: Image.memory(trashArt[_cardStyle[k]!.$1]!)),
            const SizedBox(width: 10),
            Text(kKindName[k]!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          ]),
          const SizedBox(height: 12),
          _line('cal', '배출 요일', daysText(z.days[k] ?? '')),
          if (h.isNotEmpty) _line('time', '배출 시간', h),
          _line(k == 'g' ? 'bin' : k, '배출 방법', z.method[k]!),
          if (z.placeType.isNotEmpty || z.place.isNotEmpty) _line('pin', '배출 장소', [z.placeType, z.place].where((s) => s.isNotEmpty).join(' · ')),
        ]),
      ),
    );
  }

  // ── 수거하지 않는 날 | 대형 폐기물: 따로 떨어진 두 칸 (왼쪽 옅은 파랑 · 오른쪽 옅은 초록), 큰 아이콘 + 제목 + 설명 + 화살표
  Widget _offBulk(Zone? z) {
    final narrow = MediaQuery.of(context).size.width < 380;
    Widget card(String title, String sub, Widget icon, Color ink, List<Color> tint, Color disk, VoidCallback? onTap) => Expanded(
          child: Container(
            // 12-07 대표님: 연한 초록 바탕이 화면 바탕과 비슷해 묻힘 → 흰 카드 + 1px 선 + 옅은 그림자 (아래 요일표와 같게)
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: kShadow),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Ink(
                  height: narrow ? 92 : 100,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    // border: Border.all(color: kCardLine), (12-11 박스 없앰)
                  ),
                  padding: EdgeInsets.fromLTRB(narrow ? 10 : 12, 10, 6, 10),
                  child: Row(children: [
                    // 12-06: 동그라미 안 아이콘 대신 가는 선 아이콘만
                    icon,
                    SizedBox(width: narrow ? 8 : 10),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(title, maxLines: 1, style: TextStyle(fontSize: narrow ? 13.5 : 15, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: kInk)),
                        ),
                        const SizedBox(height: 4),
                        Text(keepWords(sub), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: narrow ? 11 : 12, color: const Color(0xFF5A6475), height: 1.35)),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 20, color: onTap == null ? Colors.transparent : kInk),
                  ]),
                ),
              ),
            ),
          ),
        );
    // 12-06 대표님: 「수거하지 않는 날 · 일」은 일요일에도 내놓는 요일표와 헷갈림
    // (일요일 밤에 내놓으면 월요일 새벽에 걷어 감) → 요일표에서 아무것도 안 내는 요일을 보여 줌
    final noDays = [for (final d in '월화수목금토일'.split('')) if (info != null && !info!.empty && info!.kindsOn(_dateOf(d)).isEmpty) d];
    final off = info == null || info!.empty ? '구역을 고르면 보여요' : (noDays.isEmpty ? '매일 내놓을 수 있어요' : '매주 ${noDays.map((d) => '$d요일').join(', ')}');
    final bulk = z == null ? '신고하고 내요' : '신고하고 내요 · 방법 보기';
    return Row(children: [
      card('배출 안 하는 날', off, _art('trash_off', narrow ? 40 : 46, TrashIcon('calx', size: narrow ? 30 : 34, line: kBlue, fill: const Color(0xFFDEF8E9))), kBlue, const [Color(0xFFF6FDF9), Color(0xFFE7F9EE)], const Color(0xFFDEF8E9), null),
      const SizedBox(width: 10),
      card('대형 폐기물', bulk, _art('trash_b', narrow ? 40 : 46, TrashIcon('b', size: narrow ? 30 : 34, line: const Color(0xFF1F9D57), fill: const Color(0xFFCDEEDA))), const Color(0xFF1F9D57), const [Color(0xFFF2FBF5), Color(0xFFDDF3E4)], const Color(0xFFCDEEDA), z == null ? null : () => _bulkSheet(z)),
    ]);
  }

  // 이번 주에서 그 요일 날짜 (요일 확인용)
  DateTime _dateOf(String d) {
    final now = DateTime.now();
    for (var i = 0; i < 7; i++) {
      final x = now.add(Duration(days: i));
      if (dayChar(x) == d) return x;
    }
    return now;
  }

  void _bulkSheet(Zone z) => showSheet<void>(
        context,
        (ctx) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('대형 폐기물', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            const SizedBox(height: 10),
            _line('b', '내는 방법', (z.method['b'] ?? '').isNotEmpty ? z.method['b']! : '구청·주민센터나 지자체 신청 사이트에 신고하고 수수료를 낸 뒤 내요.'),
            if (z.bulkPlace.isNotEmpty) _line('pin', '내는 곳', z.bulkPlace),
            if (rangeText(z.hours['b'] ?? const []).isNotEmpty) _line('time', '내는 시간', rangeText(z.hours['b']!)),
            _line('s', '수수료', '품목과 크기마다 달라요. 신고할 때 안내받거나 담당 부서에 물어보세요. 냉장고·세탁기 같은 가전은 폐가전 무상 방문수거(1599-0903)로 무료예요.'),
            if (z.tel.isNotEmpty) ...[
              const SizedBox(height: 12),
              Btn('${z.dept.isNotEmpty ? z.dept : '담당 부서'} ${z.tel}', icon: 'phone', onTap: () => callTel(z.tel)),
            ],
          ]),
        ),
      );

  Widget _line(String icon, String title, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TrashIcon(icon, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(keepWords(text), style: const TextStyle(fontSize: 12.5, color: kSub, height: 1.4)),
            ]),
          ),
        ]),
      );
}

// ---------------- 구역 고르기 ----------------
class _ZoneList extends StatelessWidget {
  final Gov gov;
  final Zone? now;
  final List<String> picks;
  final bool here;
  const _ZoneList({required this.gov, this.now, this.picks = const [], this.here = false});

  @override
  Widget build(BuildContext context) {
    final zs = [...gov.zones]..sort((a, b) => (picks.contains(b.id) ? 1 : 0).compareTo(picks.contains(a.id) ? 1 : 0));
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 4),
        child: MixTitle(gov.gu, '배출 구역 고르기', size: 16),
      ),
      const Padding(padding: EdgeInsets.fromLTRB(kPad, 0, kPad, 8), child: Text('해당하는 동이 적힌 구역을 골라 주세요.', style: T.small)),
      Flexible(
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(kPad, 0, kPad, 16),
          itemCount: zs.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: kLine),
          itemBuilder: (ctx, i) {
            final z = zs[i];
            final on = z.id == now?.id;
            return InkWell(
              onTap: () => Navigator.pop(ctx, z),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(z.label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: on ? kBlue : kInk))),
                        if (picks.contains(z.id)) ...[const SizedBox(width: 6), Pill(here ? '지금 있는 동네' : '우리 동네')],
                      ]),
                      if (z.name.isNotEmpty && z.name != z.label && z.name != gov.gu) Text(z.name, style: T.small),
                      const SizedBox(height: 2),
                      Text('일반 ${daysText(z.days['g'] ?? '')} · 음식물 ${daysText(z.days['f'] ?? '')} · 재활용 ${daysText(z.days['r'] ?? '')}', style: T.tiny),
                    ]),
                  ),
                  if (on) const Icon(Icons.check, size: 18, color: kBlue),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

// ---------------- 우리 단지 요일 알려 주기 ----------------
class _EditDays extends StatefulWidget {
  final Complex complex;
  final TrashInfo? info;
  const _EditDays({required this.complex, this.info});
  @override
  State<_EditDays> createState() => _EditDaysState();
}

class _EditDaysState extends State<_EditDays> {
  late final Map<String, Set<String>> on;
  String s = '', e = '';
  final note = TextEditingController();
  bool sending = false;

  @override
  void initState() {
    super.initState();
    final i = widget.info;
    on = {for (final k in kKinds) k: (i?.daysOf(k) ?? '').split('').where((x) => x.isNotEmpty).toSet()};
    final a = i?.apt;
    s = a?.start ?? '';
    e = a?.end ?? '';
    note.text = a?.note ?? '';
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (on.values.every((v) => v.isEmpty)) {
      toast(context, '배출 요일을 하나 넘게 골라 주세요');
      return;
    }
    setState(() => sending = true);
    String ds(Set<String> v) => kDays.split('').where(v.contains).join();
    final ok = await saveAptDays(
      widget.complex,
      AptDays(days: {for (final k in kKinds) k: ds(on[k]!)}, start: s, end: e, note: note.text.trim()),
    );
    if (!mounted) return;
    setState(() => sending = false);
    if (ok) {
      toast(context, '고마워요. 이웃 모두에게 보여요');
      Navigator.pop(context, true);
    } else {
      toast(context, '지금은 저장하지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = [for (var h = 0; h < 24; h++) '${h.toString().padLeft(2, '0')}:00'];
    Widget pick(String v, String hint, ValueChanged<String> f) => Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: v.isEmpty ? null : v,
            isDense: true,
            decoration: inputDeco(hint),
            style: const TextStyle(fontSize: 13.5, color: kInk, fontFamily: 'Pretendard'),
            items: [for (final h in hours) DropdownMenuItem(value: h, child: Text(timeWord(h)))],
            onChanged: (x) => setState(() => f(x ?? '')),
          ),
        );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(kPad, 14, kPad, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MixTitle(widget.complex.name, '배출 요일', size: 16),
        const SizedBox(height: 4),
        const Text('관리사무소가 정한 요일을 넣어 주세요. 같은 단지 이웃 모두에게 보여요.', style: T.small),
        const SizedBox(height: 14),
        for (final k in kKinds) ...[
          Row(children: [
            TrashIcon(k, size: 18),
            const SizedBox(width: 6),
            Text(kKindName[k]!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final d in _week.split('')) ...[
                ChoiceChipBox(d, on: on[k]!.contains(d), onTap: () => setState(() => on[k]!.contains(d) ? on[k]!.remove(d) : on[k]!.add(d))),
                const SizedBox(width: 5),
              ],
            ]),
          ),
          const SizedBox(height: 12),
        ],
        const Text('내는 시간 (모르면 비워 두세요)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Row(children: [
          pick(s, '부터', (x) => s = x),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('~')),
          pick(e, '까지', (x) => e = x),
        ]),
        const SizedBox(height: 14),
        Field('알려 줄 말', note, hint: '예: 재활용은 지하 1층 분리수거장', max: 80),
        Btn(sending ? '저장하는 중…' : '저장하기', primary: true, onTap: sending ? null : _save),
        const SizedBox(height: 8),
        Text('${myName.isEmpty ? '' : '$myName 님 이름으로 '}저장돼요. 틀린 요일은 다른 이웃이 고칠 수 있어요.', style: T.tiny),
      ]),
    );
  }
}
