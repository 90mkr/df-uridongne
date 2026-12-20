// 지금 문 연 약국 (이 폴더는 지금 문 연 약국 담당 방만 고침)
// 단지 홈 반쪽 카드: 가장 가까운 지금 연 약국 · 몇 시까지 · 외 ○곳 · 전화 버튼 (연휴 3일 전부터 「연휴에 문 여는 약국」)
// 상세 화면: 전체 / 지금 영업 중 / 밤 10시 이후, 시각 골라 미리 보기, 영업시간 막대, 지도(상태 색 핀), 연휴 약국, 상비약 편의점·소아과·응급실
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'page.dart';

class PharmacyFeature extends Feature {
  @override
  String get id => 'pharmacy';
  @override
  String get name => '지금 문 연 약국';
  @override
  String get icon => 'pharm';
  @override
  Slot get slot => Slot.tool; // 대표님 11-24: 낮엔 덜 중요 — 홈은 한 줄 카드(아래쪽)로, 밤엔 「지금 우리 단지」에 뜸
  @override
  int get order => 20;
  @override
  String get version => '0.3.4';
  @override
  bool get ready => true;
  @override
  Color get tint => kSoftGreen;

  @override
  Widget? mainCard(BuildContext context, Complex c) => _RowCard(f: this, c: c);
  @override
  int get mainOrder => 4;

  // 12-15 대표님: 낮엔 약국이 다 열려 있어 홈 카드가 자리만 차지 → 저녁 6시~아침 9시, 토·일·공휴일에만 홈에 나옴 (생활 도구에는 늘 있음)
  @override
  bool showOnHome(DateTime now) => now.hour >= 18 || now.hour < 9 || isOff(now);

  // 밤(9시~아침 9시)·주말엔 「지금 우리 단지」 맨 위 카드에 지금 연 약국을 띄운다
  @override
  Future<Brief?> brief(Complex c, DateTime now) async {
    final night = now.hour >= 21 || now.hour < 9;
    final weekend = now.weekday >= DateTime.saturday;
    if (!night && !weekend) return null;
    // 12-20: 5km 안에 문 연 곳이 없으면 10·20km 까지 넓혀 가장 가까운 곳 (사천시 주말)
    final (list, r) = await openPharmNear(c.pos, now);
    if (list.isEmpty) return null;
    final p = list.first;
    return Brief(
      icon: 'pharm',
      kicker: night ? '밤에도 · 지금 문 연 약국' : '주말 · 지금 문 연 약국',
      bold: p.name,
      rest: ' ${distText(meters(c.pos, p.pos))}',
      // 12-19 수정 지시서 1-6: 30분 안에 닫으면 「곧 마감」 (상세 화면·약국 카드와 같은 말)
      sub: '${closingBeforeArrive(p.stateAt(now)) ? '곧 마감 (${p.stateAt(now).minsLeft}분) · 도착 전 마감 주의' : p.stateAt(now).closingSoon ? '곧 마감 (${p.stateAt(now).minsLeft}분)' : p.stateAt(now).untilText}${list.length > 1 ? ' · ${r ~/ 1000}km 안 ${list.length}곳 영업 중' : r > 5000 ? ' · 가장 가까운 곳' : ''}',
      score: night ? 75 : 45,
    );
  }

  @override
  Widget page(BuildContext context, Complex c) => PharmacyPage(complex: c);

  @override
  Future<List<MapPoint>> mapPoints(Complex c) async {
    final now = DateTime.now();
    var list = await placesNear(c.pos, r: 3000);
    // 12-15 전국 점검 사천시: 시내에서 떨어진 곳은 3km 안에 문 연 약국이 없어 지도가 텅 빔 —
    //   홈 카드·약국 화면처럼 5km 까지 넓혀 찾음 (도시는 3km 안에 이미 있어 지도 점이 넘치지 않음)
    if (!list.any((p) => p.isPharm && p.stateAt(now).open)) list = await placesNear(c.pos, r: 5000);
    // 12-20 전국 점검 「지속」 사천시 주말: 5km 안도 다 닫으면 10·20km 까지 넓혀 가장 가까운 문 연 곳을 찍음
    if (!list.any((p) => p.isPharm && p.stateAt(now).open)) list = (await openPharmNear(c.pos, now)).$1;
    return [
      for (final p in list.where((p) => p.isPharm))
        if (p.stateAt(now) case final s when s.open)
          MapPoint(
            id: 'pharmacy.${p.id}',
            name: p.name,
            sub: '${distText(meters(c.pos, p.pos))} · ${s.untilText}',
            pos: p.pos,
            onTap: (ctx) => showPlace(ctx, p, c),
          ),
    ];
  }
}

class _CallMini extends StatelessWidget {
  final String tel, label;
  final bool big;
  const _CallMini({required this.tel, required this.label, this.big = false});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => callTel(tel),
          child: Container(
            width: big ? 46 : 34,
            height: big ? 46 : 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(big ? 12 : 9), border: Border.all(color: kLine)),
            child: LineIcon('phone', size: big ? 24 : 20, fill: kSoft),
          ),
        ),
      );
}

// 단지 홈 한 줄 카드: 가장 가까운 지금 연 약국 · 몇 시까지 · 전화
class _RowCard extends StatefulWidget {
  final PharmacyFeature f;
  final Complex c;
  const _RowCard({required this.f, required this.c});
  @override
  State<_RowCard> createState() => _RowCardState();
}

class _RowCardState extends State<_RowCard> {
  late Future<List<Place>> _f = placesNear(widget.c.pos, r: 5000);
  // 12-20: 5km 안에 문 연 곳이 없을 때 10·20km 까지 넓혀 찾은 가장 가까운 문 연 약국 (사천시 주말)
  late Future<(List<Place>, double)> _wide = openPharmNear(widget.c.pos, DateTime.now());
  late Future<List<Object>> _all = Future.wait<Object>([_f, _wide]);

  @override
  void didUpdateWidget(covariant _RowCard old) {
    super.didUpdateWidget(old);
    if (old.c.id != widget.c.id) {
      _f = placesNear(widget.c.pos, r: 5000);
      _wide = openPharmNear(widget.c.pos, DateTime.now());
      _all = Future.wait<Object>([_f, _wide]);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Object>>(
        future: _all,
        builder: (context, snap) {
          final now = DateTime.now();
          final pharm = (snap.data == null ? const <Place>[] : snap.data![0] as List<Place>).where((p) => p.isPharm).toList();
          var open = byEnoughTime([for (final p in pharm) if (p.stateAt(now).open) p], widget.c.pos, now);
          // 12-20 대표님: 5km 안이 비었거나 곧 마감인 곳뿐이면 넓혀 찾은 넉넉한 곳 (그것도 없으면 곧 마감 그대로)
          if (snap.data != null && (open.isEmpty || !enoughTime(open.first, widget.c.pos, now))) {
            final wide = [for (final p in (snap.data![1] as (List<Place>, double)).$1) if (p.stateAt(now).open) p];
            if (wide.isNotEmpty && (open.isEmpty || enoughTime(wide.first, widget.c.pos, now))) open = wide;
          }
          String sub;
          Widget? trailing;
          if (snap.connectionState != ConnectionState.done) {
            sub = '찾고 있어요…';
          } else if (pharm.isEmpty && open.isEmpty) {
            sub = '정부 약국 자료가 지금 안 들어와요 · 잠시 뒤 다시 받아요';
          } else if (open.isEmpty) {
            final s = pharm.first.stateAt(now);
            sub = '지금 연 곳이 없어요${s.next.isEmpty ? '' : ' · ${s.next} 열어요'}';
          } else {
            final p = open.first, s = p.stateAt(now);
            sub = '${p.name} · ${distText(meters(widget.c.pos, p.pos))} · ${closingBeforeArrive(s) ? '도착 전 마감 주의' : s.closingSoon ? '곧 마감' : s.untilText}';
            if (p.tel.isNotEmpty) trailing = _CallMini(tel: p.tel, label: '${p.name} 전화', big: true);
          }
          return MainRowCard(
            icon: 'pharm',
            bold: '문 연',
            thin: '약국',
            sub: sub,
            subLines: 1,
            trailing: trailing ?? const Icon(Icons.chevron_right_rounded, color: kSub),
            onTap: () => openFeature(context, widget.f),
          );
        },
      );
}
