// 의료·안전 화면 (12-10) — 위 상자 탭 넷: 응급실 · 아이 진료 · 병·의원 · 약국
// 급할 때 기준: 응급실이 맨 앞, 열자마자 가까운 순 + 실시간 빈 병상. 전화·길찾기는 이름 줄 오른쪽에 작게 (따로 한 줄 차지하지 않게)
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/feature.dart';
import '../../core/icons.dart';
import '../../core/nav.dart';
import '../../core/places.dart' as cp;
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../baby/places.dart' show pedsNear;
import '../pharmacy/data.dart' as ph;
import '../registry.dart' show featureById;
import 'data.dart';

const _tabs = ['응급실', '아이 진료', '병·의원', '약국'];
const _red = Color(0xFFC62828);
const _orange = Color(0xFFB45309);

class MedicalPage extends StatefulWidget {
  final Complex complex;
  const MedicalPage({super.key, required this.complex});
  @override
  State<MedicalPage> createState() => _MedicalPageState();
}

class _MedicalPageState extends State<MedicalPage> {
  int tab = 0;
  bool kidsNight = false;
  late Future<List<ErRoom>> er;
  Future<List<(cp.Place, double)>>? kids, hosp;
  Future<List<(ph.Place, double, ph.OpenState)>>? pharm;

  LatLng get at => widget.complex.pos;

  @override
  void initState() {
    super.initState();
    // 밤·휴일이면 아이 진료는 「밤·휴일 진료」부터
    final n = DateTime.now();
    kidsNight = n.hour >= 18 || n.hour < 9 || n.weekday >= 6;
    er = ersLive(at);
  }

  void _go(int i) {
    setState(() {
      tab = i;
      if (i == 1) kids ??= pedsNear(at);
      if (i == 2) hosp ??= hospsNear(at);
      if (i == 3) pharm ??= pharmsOpen(at);
    });
  }

  Future<void> _reload() async {
    setState(() {
      switch (tab) {
        case 0:
          er = ersLive(at);
        case 1:
          kids = pedsNear(at);
        case 2:
          hosp = hospsNear(at);
        default:
          pharm = pharmsOpen(at);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.complex;
    return DetailPage(
      title: '의료·안전',
      icon: 'hosp',
      white: false,
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 30), children: [
          BoxTabs(labels: _tabs, on: tab, onTap: _go, height: 40, fontSize: 13.5),
          const SizedBox(height: 16),
          switch (tab) {
            0 => _erList(),
            1 => _kidsList(),
            2 => _hospList(),
            _ => _pharmList(),
          },
          const SizedBox(height: 14),
          Text('${c.name} 기준 · 공공 자료는 늦을 수 있어요. 출발하기 전에 전화로 확인해 주세요.', style: T.tiny),
        ]),
      ),
    );
  }

  // ---------------- 응급실 ----------------
  Widget _erList() => FutureBuilder<List<ErRoom>>(
        future: er,
        builder: (context, s) {
          final l = s.data ?? const <ErRoom>[];
          return _Box(
            kicker: '갑자기 아플 때',
            bold: '가까운',
            thin: '응급실',
            right: const _Call119(),
            loading: s.connectionState != ConnectionState.done,
            empty: l.isEmpty ? '정부(국립중앙의료원) 응급실 서버가 지금 응답하지 않아요. 니즈콕 오류가 아니에요. 급하면 119에 전화해 주세요.' : null,
            rows: [
              for (final r in l)
                _Row(
                  icon: 'hosp',
                  name: r.p.name,
                  sub: '${distText(r.m)}${r.p.div.isNotEmpty ? ' · ${r.p.div}' : ''}',
                  badge: _bedPill(r.beds),
                  note: r.beds == null ? '' : r.ago,
                  tel: r.tel,
                  name4nav: r.p.name,
                  pos: r.p.pos,
                ),
            ],
            foot: '빈 병상은 국립중앙의료원 실시간 정보예요. 병상 수는 계속 바뀌어요.',
          );
        },
      );

  Widget _bedPill(int? n) {
    if (n == null) return const Pill('전화로 병상 확인');
    if (n <= 0) return const Pill('지금 꽉 참', color: _red, bg: Color(0xFFFDECEE));
    if (n < 4) return Pill('빈 병상 $n개', color: _orange, bg: const Color(0xFFFFF1E0));
    return Pill('빈 병상 $n개', color: kBlue, bg: kSoft);
  }

  // ---------------- 아이 진료 ----------------
  Widget _kidsList() => FutureBuilder<List<(cp.Place, double)>>(
        future: kids ??= pedsNear(at),
        builder: (context, s) {
          final now = DateTime.now();
          final all = s.data ?? const <(cp.Place, double)>[];
          final l = kidsNight ? all.where((x) => x.$1.tags.isNotEmpty).toList() : all;
          return _Box(
            kicker: kidsNight ? '밤·휴일에 아이가 아프면' : '우리 아이 진료',
            bold: '가까운',
            thin: '소아청소년과',
            right: _Toggle(on: kidsNight, text: '밤·휴일만', onTap: () => setState(() => kidsNight = !kidsNight)),
            loading: s.connectionState != ConnectionState.done,
            empty: l.isEmpty ? (kidsNight ? '정부 자료에 오늘 밤·휴일에 진료하는 소아과가 없어요.\n아이가 많이 아프면 응급실 탭을 봐 주세요.' : '정부 공공데이터에 5km 안 소아청소년과가 아직 없어요. 자료가 들어오면 바로 보여 드려요.') : null,
            rows: [
              for (final (p, m) in l.take(12))
                _Row(
                  icon: 'kids',
                  name: p.name,
                  sub: '${distText(m)}${p.hoursOn(now).isNotEmpty ? ' · 오늘 ${p.hoursOn(now)}' : ''}',
                  badge: _openPill(p.openAt(now), p.tags.contains('야간 진료'), left: p.minsLeftAt(now)),
                  tel: p.tel,
                  name4nav: p.name,
                  pos: p.pos,
                  onTap: () => cp.showPlace(context, p, m, icon: 'kids'),
                ),
            ],
            foot: '숨쉬기 힘들어하거나, 축 처지거나, 경련이 있으면 바로 119에 전화하세요.',
          );
        },
      );

  // ---------------- 병·의원 ----------------
  Widget _hospList() => FutureBuilder<List<(cp.Place, double)>>(
        future: hosp ??= hospsNear(at),
        builder: (context, s) {
          final now = DateTime.now();
          final l = s.data ?? const <(cp.Place, double)>[];
          return _Box(
            kicker: '지금 진료 중인 곳부터',
            bold: '가까운',
            thin: '병·의원',
            loading: s.connectionState != ConnectionState.done,
            empty: l.isEmpty ? '3km 안에서 병·의원을 찾지 못했어요. 정부 자료 서버가 늦을 수 있으니 잠시 뒤 다시 열어 주세요.' : null,
            rows: [
              for (final (p, m) in l.take(20))
                _Row(
                  icon: 'hosp',
                  name: p.name,
                  sub: '${distText(m)}${p.sub.isNotEmpty ? ' · ${p.sub}' : ''}${p.hoursOn(now).isNotEmpty ? ' · 오늘 ${p.hoursOn(now)}' : ''}',
                  badge: _openPill(p.openAt(now), p.tags.contains('야간 진료'), left: p.minsLeftAt(now)),
                  tel: p.tel,
                  name4nav: p.name,
                  pos: p.pos,
                  onTap: () => cp.showPlace(context, p, m, icon: 'hosp'),
                ),
            ],
            foot: '진료시간은 국립중앙의료원에 올라온 오늘 기준이에요. 점심시간·접수 마감은 병원마다 달라요.',
          );
        },
      );

  Widget _openPill(bool? open, bool late, {int? left}) {
    // 12-20 대표님: 20분 안에 진료가 끝나면 가는 길에 닫힐 수 있음
    if (open == true && left != null && left < ph.kArriveWarnMin) return Pill('$left분 뒤 끝 · 도착 전 마감 주의', color: _orange, bg: const Color(0xFFFFF1E0));
    if (open == true) return Pill(late ? '지금 진료 · 야간' : '지금 진료 중', color: kBlue, bg: kSoft);
    if (open == false) return const Pill('진료 끝');
    return const Pill('진료시간 확인');
  }

  // ---------------- 약국 ----------------
  Widget _pharmList() => FutureBuilder<List<(ph.Place, double, ph.OpenState)>>(
        future: pharm ??= pharmsOpen(at),
        builder: (context, s) {
          final l = s.data ?? const <(ph.Place, double, ph.OpenState)>[];
          final f = featureById('pharmacy');
          return _Box(
            kicker: '지금 문 연',
            bold: '가까운',
            thin: '약국',
            right: f == null ? null : _Toggle(on: false, text: '자세히', onTap: () => openFeature(context, f)),
            loading: s.connectionState != ConnectionState.done,
            empty: l.isEmpty ? '정부(국립중앙의료원) 자료에 지금 5km 안 문 연 약국이 없어요. 「자세히」에서 상비약 편의점을 볼 수 있어요.' : null,
            rows: [
              for (final (p, m, st) in l)
                _Row(
                  icon: 'pharm',
                  name: p.name,
                  sub: '${distText(m)} · ${st.untilText}',
                  // 12-20 대표님: 20분 안에 닫으면 「도착 전 마감 주의」
                  badge: ph.closingBeforeArrive(st)
                      ? const Pill('곧 마감 · 도착 전 마감 주의', color: _orange, bg: Color(0xFFFFF1E0))
                      : st.closingSoon
                          ? const Pill('곧 마감', color: _orange, bg: Color(0xFFFFF1E0))
                          : const Pill('지금 영업 중', color: kBlue, bg: kSoft),
                  tel: p.tel,
                  name4nav: p.name,
                  pos: p.pos,
                ),
            ],
            foot: '연휴·밤 약국과 시간 골라 미리 보기는 「자세히」에서 볼 수 있어요.',
          );
        },
      );
}

// 탭 하나의 흰 상자: 작은 말머리 + 굵고 가는 제목 + 오른쪽 작은 단추 + 줄들
class _Box extends StatelessWidget {
  final String kicker, bold, thin;
  final Widget? right;
  final bool loading;
  final String? empty;
  final List<Widget> rows;
  final String foot;
  const _Box({required this.kicker, required this.bold, required this.thin, this.right, required this.loading, this.empty, required this.rows, required this.foot});

  @override
  Widget build(BuildContext context) => Container(
        decoration: cardBox(),
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(kicker, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kBlue, letterSpacing: -0.2)),
                const SizedBox(height: 1),
                MixTitle(bold, thin, size: 17),
              ]),
            ),
            if (right != null) right!,
          ]),
          const SizedBox(height: 6),
          if (loading && rows.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 26), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))))
          else if (empty != null)
            Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text(empty!, style: T.tiny))
          else
            ...rows,
          const SizedBox(height: 8),
          Text(foot, style: T.tiny),
        ]),
      );
}

// 한 곳: 아이콘 · 이름 / 거리·종류 / 알약 + 오른쪽에 전화·길찾기 작은 단추
class _Row extends StatelessWidget {
  final String icon, name, sub, note, tel, name4nav;
  final Widget badge;
  final LatLng pos;
  final VoidCallback? onTap;
  const _Row({required this.icon, required this.name, required this.sub, required this.badge, this.note = '', required this.tel, required this.name4nav, required this.pos, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
          child: Row(children: [
            LineIcon(icon, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.25)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.small),
                const SizedBox(height: 4),
                Row(children: [
                  badge,
                  if (note.isNotEmpty) ...[const SizedBox(width: 6), Text(note, style: T.tiny)],
                ]),
              ]),
            ),
            const SizedBox(width: 6),
            if (tel.isNotEmpty) _Mini(icon: Icons.call_rounded, text: '전화', onTap: () => callTel(tel)),
            const SizedBox(width: 6),
            _Mini(icon: Icons.directions_rounded, text: '길찾기', onTap: () => startNav(context, name: name4nav, lat: pos.latitude, lng: pos.longitude)),
          ]),
        ),
      );
}

class _Mini extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  const _Mini({required this.icon, required this.text, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          width: 46,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDCE6E0))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: kBlue),
            const SizedBox(height: 1),
            Text(text, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: kInk)),
          ]),
        ),
      );
}

class _Toggle extends StatelessWidget {
  final bool on;
  final String text;
  final VoidCallback onTap;
  const _Toggle({required this.on, required this.text, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? kSoft : Colors.white,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: on ? kBlue : const Color(0xFFDCE6E0)),
          ),
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? kBlue : kInk)),
        ),
      );
}

class _Call119 extends StatelessWidget {
  const _Call119();
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: () => callTel('119'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: const Color(0xFFFDECEE), borderRadius: BorderRadius.circular(5)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.call_rounded, size: 15, color: _red),
            SizedBox(width: 4),
            Text('119', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _red)),
          ]),
        ),
      );
}
