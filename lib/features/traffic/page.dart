// 실시간 교통 화면 (이 폴더는 실시간 교통 방만 고침)
// 12-09 대표님: 「니즈콕 실시간 교통」 — 연결은 나중, 화면 틀 먼저.
// 지도 하나에 색 도로(원활·서행·정체) + 교통 CCTV + 이웃 제보. 위 탭 「전체·CCTV·제보」.
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/dnmap.dart';
import '../../core/icons.dart';
import '../../core/nmap.dart' show naverMapOn;
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';

const _go = Color(0xFF1FA45A); // 원활
const _slow = Color(0xFFF08A1C); // 서행
const _jam = Color(0xFFE5383B); // 정체

enum _Tab { all, cctv, report }

String _icon(RType t) => t == RType.jam ? 'traffic' : (t == RType.work ? 'repair' : 'report');

class TrafficPage extends StatefulWidget {
  final Complex complex;
  const TrafficPage({super.key, required this.complex});
  @override
  State<TrafficPage> createState() => _TrafficPageState();
}

class _TrafficPageState extends State<TrafficPage> {
  final ctl = DnMapCtl();
  _Tab tab = _Tab.all;
  bool listOpen = true;
  late LatLng center = widget.complex.pos;
  late final List<Cctv> cams = sampleCctv(widget.complex.pos);

  Complex get c => widget.complex;

  @override
  void initState() {
    super.initState();
    loadSampleReports(c.pos);
    reports.addListener(_re);
  }

  @override
  void dispose() {
    reports.removeListener(_re);
    super.dispose();
  }

  void _re() {
    if (mounted) setState(() {});
  }

  List<DnMark> get _marks => [
        if (tab != _Tab.report)
          for (final k in cams)
            DnMark(id: 'cam_${k.id}', pos: k.pos, key: 'cam', size: const Size(34, 38), z: 5, child: const _CamMark(), onTap: () => showCctv(context, k, c)),
        if (tab != _Tab.cctv)
          for (final r in reports.value)
            DnMark(
              id: 'rep_${r.id}',
              pos: r.pos,
              key: 'rep|${r.type.index}',
              size: const Size(66, 36),
              z: 10,
              child: _RepMark(r.type),
              onTap: () => showReport(context, r, c),
            ),
      ];

  @override
  Widget build(BuildContext context) {
    final list = reports.value;
    return DetailPage(
      title: '실시간 교통',
      icon: 'traffic',
      body: Stack(children: [
        Positioned.fill(
          child: DnMap(
            center: c.pos,
            zoom: 14,
            traffic: true,
            ctl: ctl,
            marks: _marks,
            onIdle: (p, z, b, g) => center = p,
          ),
        ),
        // 위: 탭 + 최근 제보
        Positioned(
          left: 14,
          right: 14,
          top: 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Tabs(tab: tab, onTap: (t) => setState(() => tab = t), counts: (cams.length, list.length)),
            if (tab != _Tab.cctv && listOpen && list.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: _RecentBox(
                    items: list,
                    onClose: () => setState(() => listOpen = false),
                    onItem: (r) {
                      ctl.move(r.pos, 15.5);
                      showReport(context, r, c);
                    },
                    onAll: () => showAllReports(context, c, (r) {
                      ctl.move(r.pos, 15.5);
                      showReport(context, r, c);
                    }),
                  ),
                ),
              ),
            ],
          ]),
        ),
        // 아래 왼쪽: 색 도로 안내 (+ 예시 자료 표시)
        Positioned(
          left: 14,
          bottom: 16 + MediaQuery.of(context).padding.bottom,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (kTrafficSample) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: kInk.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(5)),
                child: const Text('예시 자료 · 연결 준비 중', style: TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.w600, height: 1.2)),
              ),
              const SizedBox(height: 6),
            ],
            const _Legend(),
          ]),
        ),
        // 아래 오른쪽: 우리 단지로 · 제보하기
        Positioned(
          right: 14,
          bottom: 16 + MediaQuery.of(context).padding.bottom,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            _SquareBtn(icon: 'loc', onTap: () => ctl.move(c.pos, 14)),
            const SizedBox(height: 8),
            _ReportBtn(onTap: () => writeReport(context, center)),
          ]),
        ),
      ]),
    );
  }
}

// ---------- 위 탭: 전체 · CCTV · 제보 ----------
class _Tabs extends StatelessWidget {
  final _Tab tab;
  final void Function(_Tab) onTap;
  final (int, int) counts;
  const _Tabs({required this.tab, required this.onTap, required this.counts});

  @override
  Widget build(BuildContext context) {
    Widget one(_Tab t, String word, int? n) {
      final on = t == tab;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(t),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? kInk : Colors.transparent, borderRadius: BorderRadius.circular(5)),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: word),
                if (n != null) TextSpan(text: ' $n', style: TextStyle(fontWeight: FontWeight.w400, color: on ? Colors.white70 : kMute)),
              ]),
              style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? Colors.white : kSub, height: 1.2),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: cardBox(),
      child: Row(children: [
        one(_Tab.all, '전체', null),
        one(_Tab.cctv, 'CCTV', counts.$1),
        one(_Tab.report, '이웃 제보', counts.$2),
      ]),
    );
  }
}

// ---------- 최근 제보 상자 (지도 위) ----------
class _RecentBox extends StatelessWidget {
  final List<Report> items;
  final VoidCallback onClose, onAll;
  final void Function(Report) onItem;
  const _RecentBox({required this.items, required this.onClose, required this.onAll, required this.onItem});

  @override
  Widget build(BuildContext context) => Container(
        decoration: cardBox(),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Expanded(child: MixTitle('이웃', '제보', size: 13)),
            InkWell(onTap: onClose, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close, size: 16, color: kMute))),
          ]),
          const SizedBox(height: 2),
          for (final r in items.take(3))
            InkWell(
              onTap: () => onItem(r),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  LineIcon(_icon(r.type), size: 18),
                  const SizedBox(width: 7),
                  Text(r.type.word, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2)),
                  const Text(' · ', style: TextStyle(fontSize: 12.5, color: kMute, height: 1.2)),
                  Flexible(child: Text(r.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.2))),
                  const SizedBox(width: 6),
                  Text(agoText(r.at), style: T.tiny),
                  const SizedBox(width: 8),
                ]),
              ),
            ),
          if (items.length > 3)
            InkWell(
              onTap: onAll,
              child: Padding(
                padding: const EdgeInsets.only(top: 3, bottom: 3),
                child: Text('전체 ${items.length}건 보기 ›', style: const TextStyle(fontSize: 11.5, color: kSub, fontWeight: FontWeight.w600)),
              ),
            ),
        ]),
      );
}

// ---------- 색 도로 안내 ----------
class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) {
    Widget dot(Color col, String w) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(w, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2)),
        ]);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: cardBox(),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        dot(_go, '원활'),
        const SizedBox(width: 10),
        dot(_slow, '서행'),
        const SizedBox(width: 10),
        dot(_jam, '정체'),
        if (!naverMapOn) ...[
          Container(width: 1, height: 11, margin: const EdgeInsets.symmetric(horizontal: 9), color: kLine),
          const Text('색 도로는 휴대폰 앱에서', style: TextStyle(fontSize: 10.5, color: kSub, height: 1.2)),
        ],
      ]),
    );
  }
}

class _SquareBtn extends StatelessWidget {
  final String icon;
  final VoidCallback onTap;
  const _SquareBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Ink(width: 42, height: 42, decoration: cardBox(), child: Center(child: LineIcon(icon, size: 22, line: kInk, fill: kSoftGreen))),
        ),
      );
}

class _ReportBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _ReportBtn({required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: kBlue,
        borderRadius: BorderRadius.circular(kRadius),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), boxShadow: kShadow),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add, size: 17, color: Colors.white),
              SizedBox(width: 4),
              Text('제보하기', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white, height: 1.2)),
            ]),
          ),
        ),
      );
}

// ---------- 지도 점 ----------
class _CamMark extends StatelessWidget {
  const _CamMark();
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
            child: const Center(child: LineIcon('cctv', size: 20, line: kInk, fill: kSoftGreen)),
          ),
          Container(width: 1, height: 6, color: kInk.withValues(alpha: 0.5)),
        ]),
      );
}

class _RepMark extends StatelessWidget {
  final RType type;
  const _RepMark(this.type);
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              LineIcon(_icon(type), size: 16, line: kInk, fill: kSoftYellow),
              const SizedBox(width: 3),
              Text(type.word, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kInk, height: 1.1)),
            ]),
          ),
          Container(width: 1, height: 6, color: kInk.withValues(alpha: 0.5)),
        ]),
      );
}

// ---------- CCTV 창 ----------
void showCctv(BuildContext context, Cctv k, Complex c) => showSheet(
      context,
      (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text(k.name, style: T.h1)),
            Text(distText(meters(c.pos, k.pos)), style: T.small),
          ]),
          const SizedBox(height: 3),
          Text('${k.road} · ${k.source}', style: T.small),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(kRadius),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: const Color(0xFF15171B),
                child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  LineIcon('cctv', size: 34, line: Colors.white70, fill: Color(0x22FFFFFF)),
                  SizedBox(height: 8),
                  Text('영상 연결을 준비하고 있어요', style: TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.2)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('영상은 실제와 1~2분 차이가 날 수 있어요. 눈·비 오는 길 상태도 이 영상으로 확인하세요.', style: T.tiny),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Btn('즐겨찾기', icon: 'pin', onTap: () => toast(ctx, '즐겨찾기는 연결 뒤에 열려요'))),
            const SizedBox(width: 10),
            Expanded(child: Btn('닫기', primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        ]),
      ),
    );

// ---------- 제보 하나 ----------
void showReport(BuildContext context, Report r, Complex c) => showSheet(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              LineIcon(_icon(r.type), size: 26),
              const SizedBox(width: 8),
              Expanded(child: MixTitle(r.type.word, r.type.long, size: 17)),
            ]),
            const SizedBox(height: 10),
            Text(r.text, style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${agoText(r.at)} · 우리 단지에서 ${distText(meters(c.pos, r.pos))} · 이웃 제보', style: T.small),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Btn('아직 그래요 ${r.still}', onTap: () => set(() => r.still++))),
              const SizedBox(width: 10),
              Expanded(child: Btn('풀렸어요 ${r.cleared}', onTap: () => set(() => r.cleared++))),
            ]),
            const SizedBox(height: 8),
            const Text('제보는 2시간이 지나거나 「풀렸어요」가 많아지면 저절로 사라져요.', style: T.tiny),
          ]),
        ),
      ),
    );

// ---------- 제보 전체 목록 ----------
void showAllReports(BuildContext context, Complex c, void Function(Report) open) => showSheet(
      context,
      (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(kPad, 12, kPad, 16),
        children: [
          Text('이웃 제보 ${reports.value.length}건', style: T.h2),
          const SizedBox(height: 6),
          for (final r in reports.value)
            InkWell(
              onTap: () {
                Navigator.pop(ctx);
                open(r);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
                child: Row(children: [
                  LineIcon(_icon(r.type), size: 20),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: r.type.word, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(text: ' · ', style: TextStyle(color: kMute)),
                        TextSpan(text: r.text),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${distText(meters(c.pos, r.pos))} · ${agoText(r.at)}', style: T.tiny),
                ]),
              ),
            ),
        ],
      ),
    );

// ---------- 제보하기 ----------
void writeReport(BuildContext context, LatLng at) {
  var type = RType.jam;
  final text = TextEditingController();
  showSheet(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(kPad, 14, kPad, 18 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const MixTitle('지금 길', '제보하기', size: 17),
          const SizedBox(height: 4),
          const Text('지금 보고 있는 지도 가운데에 올라가요.', style: T.small),
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in RType.values) ChoiceChipBox(t.long, on: t == type, onTap: () => set(() => type = t)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: text,
            maxLength: 30,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: '예) 터미널 앞 2차로 꽉 막혀요',
              hintStyle: const TextStyle(color: kMute, fontSize: 13.5),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kLine)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: kBlue)),
            ),
          ),
          const SizedBox(height: 4),
          Btn('올리기', primary: true, onTap: () {
            final t = text.text.trim();
            addReport(type, t.isEmpty ? type.long : t, at);
            Navigator.pop(ctx);
            toast(context, '제보가 올라갔어요. 2시간 뒤 저절로 사라져요');
          }),
          const SizedBox(height: 8),
          const Text('운전 중에는 제보하지 마세요. 동승자나 멈춘 뒤에 올려 주세요.', style: T.tiny),
        ]),
      ),
    ),
  );
}
