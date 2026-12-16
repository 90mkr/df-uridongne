// 동네 전화번호부 — 업종 화면 (대표님 11-24: 목록 먼저, 지도는 하단 지도 탭 하나로)
// 명함 카드 목록 + 정렬·필터. 「지도로 보기」는 하단 지도 탭으로 넘어가며 이 업종이 골라진 채로 열린다.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/box_tabs.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../registry.dart';
import 'card.dart';
import 'data.dart';
import 'missing_page.dart';
import 'shop3d.dart';
import '../../core/back_nav.dart';

enum Sort { rec, near, name } // 12-15 대표님: 이름 순 추가

const _gap = 10.0;

// 기준(집·현위치)이 바뀌면 그 동네 가게로 다시 불러 보여 줌
class ShopListFor extends StatelessWidget {
  final Complex complex;
  final Cat? cat;
  final List<Shop>? preload;
  const ShopListFor({super.key, required this.complex, this.cat, this.preload});
  @override
  Widget build(BuildContext context) {
    final p = preload;
    if (p != null) return ShopListPage(complex: complex, all: p, cat: cat);
    return FutureBuilder<List<Shop>>(
      future: shopsOf(complex.areaId, at: complex),
      builder: (context, s) => s.hasData
          ? ShopListPage(complex: complex, all: s.data!, cat: cat)
          : const Scaffold(backgroundColor: kBg, body: Center(child: CircularProgressIndicator(color: kBlue))),
    );
  }
}

class ShopListPage extends StatefulWidget {
  final Complex complex;
  final List<Shop> all;
  final Cat? cat;
  const ShopListPage({super.key, required this.complex, required this.all, this.cat});
  @override
  State<ShopListPage> createState() => _ShopListPageState();
}

class _ShopListPageState extends State<ShopListPage> {
  final q = TextEditingController();
  final listCtl = ScrollController();
  Sort sort = Sort.near;
  bool openOnly = false;
  String sub = '';
  bool finding = false; // 업종 안에서 이름 찾기 (대표님 11-28: 병원 → 피부과만)

  Complex get c => widget.complex;
  LatLng get from => c.pos;

  @override
  void initState() {
    super.initState();
    recTick.addListener(_re);
    loadRecs(c.areaId);
    loadLotsAround(from).then((_) => _re());
  }

  @override
  void dispose() {
    recTick.removeListener(_re);
    listCtl.dispose();
    super.dispose();
  }

  void _re() {
    if (mounted) setState(() {});
  }

  // ---------- 고르기·정렬 ----------
  List<Shop> get base => widget.cat == null ? widget.all : shopsInCat(widget.all, widget.cat!.id);

  List<Shop> get items {
    var list = base;
    final t = q.text.trim().replaceAll(' ', '');
    if (t.isNotEmpty) {
      list = list.where((s) => '${s.name}${s.sub}${s.cats.map((c) => catOf(c).name).join()}${s.addr}'.replaceAll(' ', '').contains(t)).toList();
    }
    if (sub.isNotEmpty) list = list.where((s) => s.sub == sub).toList();
    final now = DateTime.now();
    if (openOnly) {
      list = list.where((s) {
        final o = s.openAt(now);
        return o == Open.open || o == Open.closing;
      }).toList();
    }
    final d = {for (final s in list) s.id: meters(from, s.pos)};
    final r = recsOf(c.areaId);
    int n(Shop s) => r[s.id]?.n ?? 0;
    return [...list]
      ..sort((a, b) {
        if (sort == Sort.name) {
          final k = a.name.trim().compareTo(b.name.trim()); // 가나다 순 (같은 이름은 가까운 순)
          if (k != 0) return k;
        }
        if (sort == Sort.rec) {
          final k = n(b).compareTo(n(a));
          if (k != 0) return k;
        }
        return d[a.id]!.compareTo(d[b.id]!);
      });
  }

  List<MapEntry<String, int>> get subs {
    if (widget.cat == null) return const [];
    final m = <String, int>{};
    for (final s in base) {
      if (s.sub.isNotEmpty) m[s.sub] = (m[s.sub] ?? 0) + 1;
    }
    final e = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return e.length < 2 ? const [] : e.take(20).toList(); // 아랫줄 한 줄을 다 쓰니 20개까지
  }

  // 언제나 지도로 먼저 열고, 목록은 원할 때만 (대표님 11-23)
  void _changed() {
    if (listCtl.hasClients) listCtl.jumpTo(0);
  }

  // 하단 지도 탭으로: 이 업종이 골라진 채로 (가게를 주면 그 가게까지 골라서)
  // 12-16 대표님: 「지도로 보기」는 새 입체 지도가 기본 (동네 자료가 없는 「지금 내 위치」만 예전 지도 탭)
  void _toMap([Shop? s]) => shop3dOn(c)
      ? openShop3d(c, cat: widget.cat?.id, focus: s?.id, at: s?.pos)
      : openMapTab(context, MapAsk('phonebook', filter: widget.cat?.id ?? '', focus: s?.id ?? ''));

  @override
  Widget build(BuildContext context) {
    final list = items;
    return ScrollConfiguration(
      behavior: const _Drag(),
      child: Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder: (ctx, box) {
            final wide = box.maxWidth >= 760;
            return Column(children: [
              Container(color: Colors.white, child: Column(children: [_head(wide), _bar(list.length, wide)])),
              const Divider(height: 1, color: kLine),
              Expanded(child: _list(list, box.maxWidth, wide)),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _head(bool wide) {
    final title = widget.cat?.name ?? '찾기';
    return Container(
      height: 56,
      padding: const EdgeInsets.only(left: 4, right: 14),
      child: Row(children: [
        PillHead(widget.cat == null || finding ? null : title, inset: 4, count: widget.cat == null || finding ? null : '${items.length}'),
        const SizedBox(width: 8),
        if (widget.cat == null || finding)
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(controller: q, autofocus: true, onChanged: (_) => setState(_changed), style: const TextStyle(fontSize: 14.5), decoration: inputDeco(widget.cat == null ? '세탁소, 떡집, 가게 이름' : '${widget.cat!.name} 안에서 찾기 (예: ${widget.cat!.id == 'hosp' ? '피부과' : '가게 이름'})')),
            ),
          )
        else ...[
          if (wide) ...[
            const SizedBox(width: 10),
            Flexible(child: Text('${c.name} 기준', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kMute))),
          ],
          const Spacer(),
        ],
        const SizedBox(width: 6),
        if (widget.cat != null)
          IconButton(
            tooltip: finding ? '찾기 닫기' : '이름으로 찾기',
            onPressed: () => setState(() {
              finding = !finding;
              if (!finding) q.clear();
              _changed();
            }),
            icon: Icon(finding ? Icons.close_rounded : Icons.search_rounded, size: 23, color: kInk),
          ),
        if (widget.cat != null && !finding) _mapBtn(),
      ]),
    );
  }

  // 「지도로 보기」 단추 → 하단 지도 탭
  Widget _mapBtn() => MapToggleBtn(onMap: false, onTap: () => _toMap()); // 12-11 대표님: 모든 화면 같은 단추

  // 두 줄 (대표님 11-28): 윗줄 정렬·영업 중, 아랫줄 과·종류 고르기 (옆으로 밀어서)
  Widget _bar(int n, bool wide) {
    final ss = subs;
    // 12-12 대표님: 정렬은 동네이야기처럼 상자 탭 — 아래 종류 칩과 모양이 달라 구분됨
    // 12-15 대표님: 「이름 순」 추가 — 탭이 셋이라 좁은 휴대폰(340)에서는 글자를 줄여 한 줄에 맞춤
    final sw = MediaQuery.sizeOf(context).width;
    final narrow = sw < 430, tiny = sw < 380; // 갤럭시(약 412)도 셋이 들어가게 짧은 글자
    final top = Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: BoxTabs(
        labels: narrow ? const ['추천 순', '가까운 순', '이름 순'] : const ['이웃 추천 순', '가까운 순', '이름 순'],
        on: sort == Sort.near ? 1 : (sort == Sort.name ? 2 : 0),
        height: 38,
        fontSize: narrow ? 13 : 13.5,
        tabWidth: narrow ? 70 : 96,
        onTap: (i) => setState(() {
          sort = i == 1 ? Sort.near : (i == 2 ? Sort.name : Sort.rec);
          _changed();
        }),
        trailing: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => setState(() {
            openOnly = !openOnly;
            _changed();
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 0, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(openOnly ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 19, color: openOnly ? kBlue : kMute),
              const SizedBox(width: 4),
              Text(tiny ? '영업 중' : '지금 영업 중', style: TextStyle(fontSize: 13, fontWeight: openOnly ? FontWeight.w700 : FontWeight.w500, color: openOnly ? kInk : kSub)),
            ]),
          ),
        ),
      ),
    );
    if (ss.isEmpty) return Padding(padding: const EdgeInsets.only(bottom: 4), child: top);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      top,
      SizedBox(
        height: 42,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), children: [
          _chip('전체', sub.isEmpty, () => setState(() {
                sub = '';
                _changed();
              }), light: true),
          for (final e in ss)
            _chip(e.key, sub == e.key, () => setState(() {
                  sub = sub == e.key ? '' : e.key;
                  _changed();
                }), light: true),
        ]),
      ),
    ]);
  }

  Widget _chip(String t, bool on, VoidCallback f, {bool dot = false, bool light = true}) {
    final bg = on ? (light ? const Color(0xFFF1FCF6) : kInk) : Colors.white;
    final fg = on ? (light ? kBlue : Colors.white) : kSub;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? (light ? const Color(0xFFD1F7E1) : kInk) : kLine)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (dot) ...[
              Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? const Color(0xFF70E7A2) : kBlue)),
              const SizedBox(width: 5),
            ],
            Text(t, style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: fg)),
          ]),
        ),
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                openOnly
                    ? '지금 영업 중인 곳을 찾지 못했어요'
                    : q.text.isEmpty
                        ? '아직 모은 곳이 없어요'
                        : '찾는 곳이 없어요',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            if (openOnly) ...[
              const SizedBox(height: 5),
              const Text('영업시간을 아는 가게만 골라 보여 드려요', style: TextStyle(fontSize: 12, color: kMute)),
            ],
            const SizedBox(height: 16),
            SizedBox(width: 210, child: Btn('없는 가게 알려 주기', icon: 'search', h: 42, onTap: () => openMissing(context, c, cat: widget.cat?.id))),
          ]),
        ),
      );

  // 명함 카드 목록 (넓은 화면은 두 줄)
  Widget _list(List<Shop> list, double w, bool wide) {
    final car = widget.cat?.id == 'car';
    if (list.isEmpty && !car) return _empty();
    final n = list.length > 300 ? 300 : list.length;
    // 휴대폰도 태블릿도 두 줄 (대표님 11-24) — 휴대폰은 작은 카드, 태블릿은 큰 카드
    final phone = w < 600;
    final pad = phone ? 14.0 : 16.0;
    final colW = ((w - pad * 2 - _gap) / 2).floorToDouble();
    Widget card(Shop s) => SizedBox(width: colW, child: ShopCard(key: ValueKey(s.id), shop: s, complex: c, tapHint: '지도', compact: phone, onTap: () => _toMap(s)));
    return ListView(
      controller: listCtl,
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 30 + MediaQuery.of(context).padding.bottom),
      children: [
        // 12-07 대표님: 안 나오는 가게는 맨 위 한 줄에서 이유 보기·알리기·사장님 등록
        MissingBar(complex: c, cat: widget.cat?.id),
        const SizedBox(height: _gap),
        if (car) ...[_gasLink(), const SizedBox(height: _gap)],
        if (list.isEmpty) _empty(),
        // 두 칸씩 같은 높이로 (들쭉날쭉하지 않게)
        for (var i = 0; i < n; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < n ? _gap : 0),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                card(list[i]),
                const SizedBox(width: _gap),
                if (i + 1 < n) card(list[i + 1]) else SizedBox(width: colW),
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(list.length > n ? '가까운 $n곳까지 보여 드려요' : '${list.length}곳 · ${c.name} 기준', textAlign: TextAlign.center, style: T.small),
        ),
      ],
    );
  }

  // 자동차: 주유소는 주유소 화면(가격과 함께)으로
  Widget _gasLink() {
    final gas = featureById('gas');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: gas == null ? null : () => openFeature(context, gas),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius)),  // 12-11 대표님: 상세 화면 박스 없앰
          child: const Row(children: [
            LineIcon('gas', size: 30),
            SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('주유소 가격 보기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                SizedBox(height: 1),
                Text('주유소·충전소는 가격과 함께 따로 모아 두었어요', style: TextStyle(fontSize: 11.5, color: kSub)),
              ]),
            ),
            Icon(Icons.arrow_forward_rounded, size: 19, color: kBlue),
          ]),
        ),
      ),
    );
  }
}

// 마우스로도 끌어 넘길 수 있게 (PC 화면에서 카드 넘기기)
class _Drag extends MaterialScrollBehavior {
  const _Drag();
  @override
  Set<PointerDeviceKind> get dragDevices => {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus};
}

