// 학교 생활 「학원」 탭 (12-09) — 나이스 학원·교습소 정보 (acaInsTiInfo, 같은 나이스 열쇠)
// 우리 단지가 있는 구(군·시)의 학원을 분야별로 · 이름 찾기 · 수강료 · 전화
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';

/// 단지 주소에서 나이스 「행정구역명」 (예: 「인천 연수구 송도동」 → 연수구, 「경기 수원시 영통구」 → 영통구)
String zoneOf(String addr) {
  final w = addr.split(' ');
  if (w.length >= 3 && w[2].endsWith('구')) return w[2];
  return w.length >= 2 ? w[1] : '';
}

class Academy {
  final String name, kind, realm, course, addr, tel, fee, state;
  const Academy(this.name, this.kind, this.realm, this.course, this.addr, this.tel, this.fee, this.state);
}

final Map<String, Future<List<Academy>>> _ac = {};

Future<List<Academy>> academies(String atpt, String zone) => _ac.putIfAbsent('$atpt|$zone', () async {
      final out = <Academy>[];
      for (var page = 1; page <= 4; page++) {
        final rows = await neisRows('acaInsTiInfo', {'ATPT_OFCDC_SC_CODE': atpt, 'ADMST_ZONE_NM': zone, 'pIndex': '$page'});
        for (final r in rows) {
          String v(String k) => '${r[k] ?? ''}'.trim();
          if (v('REG_STTUS_NM').contains('폐원') || v('REG_STTUS_NM').contains('휴원')) continue;
          out.add(Academy(v('ACA_NM'), v('ACA_INSTI_SC_NM'), v('REALM_SC_NM'), v('LE_CRSE_NM'), [v('FA_RDNMA'), v('FA_RDNDA')].where((x) => x.isNotEmpty).join(' '),
              v('FA_TELNO'), v('PSNBY_THCC_CNTNT'), v('REG_STTUS_NM')));
        }
        if (rows.length < 1000) break;
      }
      return out;
    });

class SchoolAcademyTab extends StatefulWidget {
  final School s;
  final Complex c;
  const SchoolAcademyTab({super.key, required this.s, required this.c});
  @override
  State<SchoolAcademyTab> createState() => _AcState();
}

class _AcState extends State<SchoolAcademyTab> {
  late final String zone = zoneOf(widget.c.addr);
  late final Future<List<Academy>> all = widget.s.atpt.isEmpty || zone.isEmpty ? Future.value(const <Academy>[]) : academies(widget.s.atpt, zone);
  String realm = '';
  String q = '';

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Academy>>(
        future: all,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)));
          }
          final v = snap.data ?? const <Academy>[];
          if (v.isEmpty) {
            return const Padding(padding: EdgeInsets.fromLTRB(4, 18, 4, 14), child: Text('교육부 나이스 서버가 지금 응답하지 않아요. 잠시 뒤 다시 열어 주세요.', style: T.small, textAlign: TextAlign.center));
          }
          final cnt = <String, int>{};
          for (final a in v) {
            if (a.realm.isNotEmpty) cnt[a.realm] = (cnt[a.realm] ?? 0) + 1;
          }
          final realms = cnt.keys.toList()..sort((a, b) => cnt[b]!.compareTo(cnt[a]!));
          final list = v.where((a) => (realm.isEmpty || a.realm == realm) && (q.isEmpty || a.name.contains(q) || a.course.contains(q))).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 10),
            TextField(
              decoration: inputDeco('학원 이름·과목으로 찾기 (예: 수학, 피아노)'),
              style: const TextStyle(fontSize: 13.5),
              onChanged: (s) => setState(() => q = s.trim()),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final r in ['', ...realms.take(10)])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(r.isEmpty ? '전체' : r),
                      selected: realm == r,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: realm == r ? Colors.white : kInk),
                      selectedColor: kBlue,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: realm == r ? kBlue : kLine),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
                      onSelected: (_) => setState(() => realm = r),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Text('$zone 학원·교습소 ${list.length}곳', style: T.small),
            for (final a in list.take(150))
              InkWell(
                onTap: () => _show(context, a),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                        const SizedBox(height: 2),
                        Text([a.realm, a.course, a.addr].where((x) => x.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
                      ]),
                    ),
                    if (a.kind.isNotEmpty) Pill(a.kind),
                  ]),
                ),
              ),
            const Padding(padding: EdgeInsets.fromLTRB(2, 10, 2, 4), child: Text('교육청에 등록된 학원·교습소예요 (나이스). 수강료는 교육청 신고 기준이에요.', style: T.tiny)),
          ]);
        },
      );

  void _show(BuildContext context, Academy a) => showSheet(
        context,
        (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 20), children: [
          Text(a.name, style: T.h1),
          const SizedBox(height: 8),
          for (final (k, v) in [('구분', a.kind), ('분야', a.realm), ('과정', a.course), ('수강료', a.fee), ('주소', a.addr), ('전화', a.tel)])
            if (v.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 60, child: Text(k, style: T.small)),
                  Expanded(child: Text(v, style: T.body)),
                ]),
              ),
          if (a.tel.isNotEmpty) ...[const SizedBox(height: 12), Btn('전화하기', icon: 'phone', primary: true, h: 44, onTap: () => callTel(a.tel))],
        ]),
      );
}
