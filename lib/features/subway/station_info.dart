// 「역 정보」 창 (대표님 12-14 「지하철 자료가 어마어마한데 우리는 몇 줄뿐」 → 「전부 시작」)
// 가까운 역 지하철 화면에서 역 이름 줄을 누르면 아래에서 올라옴. 목록 화면은 지금처럼 짧게 두고, 자세한 건 여기로.
//  · 빠른 하차 — 방향별로 몇-몇 칸이 엘리베이터·에스컬레이터와 가까운지 (서울교통공사)
//  · 갈아타기 빠른 칸 — 철도산업정보센터 역사별 환승정보 (전국 환승역)
//  · 역 안 화장실(개찰구 안/밖) · 엘리베이터(고장 표시) · 수유실 · 물품보관함 · ATM (서울교통공사)
// 자료: web/data/subway/station_info.json (collector/features/subway_station.py, 주 1회) + xfer.json
// 다른 지역은 레일포털 편의시설 활용 신청이 승인되면 같은 파일로 채워짐 — 없는 칸은 아예 안 보임
import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'feature.dart' show lineColor;
import 'lines_page.dart' show xferRowsFor;

Map? _infoAll;

String _key(String s) {
  var n = s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(' ', '').trim();
  if (n.length > 2 && n.endsWith('역')) n = n.substring(0, n.length - 1);
  return n;
}

Future<(Map, List<Map>)> _load(String name) async {
  try {
    _infoAll ??= (await getJson('${dataBase}subway/station_info.json')) as Map? ?? const {};
  } catch (_) {
    _infoAll = const {};
  }
  final st = ((_infoAll?['st'] as Map?)?[_key(name)] as Map?) ?? const {};
  List<Map> x = const [];
  try {
    x = await xferRowsFor(name);
  } catch (_) {}
  return (st, x);
}

Future<void> openStationInfo(BuildContext context, Station s) => showSheet(context, (ctx) => _Sheet(s: s));

class _Sheet extends StatelessWidget {
  final Station s;
  const _Sheet({required this.s});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Map, List<Map>)>(
      future: _load(s.name),
      builder: (context, snap) {
        final head = Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 4, kPad, 10),
          child: Row(children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: lineColor(s.line), width: 1.4)),
              child: Text(RegExp(r'\d').firstMatch(s.line)?.group(0) ?? 'M', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: lineColor(s.line))),
            ),
            const SizedBox(width: 8),
            Text('${s.name}역 ', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.5)),
            const Text('역 정보', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w300, color: kInk, letterSpacing: -0.4)),
          ]),
        );
        if (snap.connectionState != ConnectionState.done) {
          return Column(mainAxisSize: MainAxisSize.min, children: [head, const Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator(color: kBlue))]);
        }
        final (m, xf) = snap.data ?? (const {}, const <Map>[]);
        List<Map> rows(String k) => [for (final r in (m[k] as List? ?? const [])) if (r is Map) r];
        final lines = <String>{for (final k in ['wc', 'ev', 'nr', 'lk', 'atm', 'fx']) for (final r in rows(k)) '${r['ln']}'}..remove('');
        String ln(Map r) => lines.length > 1 && '${r['ln']}'.isNotEmpty ? '${r['ln']} · ' : '';

        final secs = <Widget>[];
        void sec(String title, IconData icon, List<Widget> body) {
          if (body.isEmpty) return;
          secs.add(Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: Row(children: [
              Icon(icon, size: 17, color: kBlue, weight: 300),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
            ]),
          ));
          secs.addAll(body);
          secs.add(const Padding(padding: EdgeInsets.only(top: 12), child: Divider(height: 1, thickness: 1, color: Color(0xFFEEF1EF))));
        }

        Widget line(String main, [String sub = '', String? tag]) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: main, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
                      if (sub.isNotEmpty) TextSpan(text: '  $sub', style: const TextStyle(fontSize: 12, color: kSub)),
                    ]),
                    style: const TextStyle(height: 1.4, letterSpacing: -0.3),
                  ),
                ),
                if (tag != null)
                  Container(
                    margin: const EdgeInsets.only(left: 8, top: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(border: Border.all(color: const Color(0xFFD5DCD8)), borderRadius: BorderRadius.circular(10)),
                    child: Text(tag, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kSub)),
                  ),
              ]),
            );
        String exit(Map r) => '${r['ex'] ?? ''}'.isEmpty || '${r['ex']}' == '내부' ? '' : '${r['ex']}번 출구 쪽';

        // 1. 빠른 하차 — 방향별 한 줄 (칸 번호 · 무엇과 가까운지)
        final fx = <String, List<String>>{};
        for (final r in rows('fx')) {
          final k = '${ln(r)}${r['dir']} 방면';
          final t = '${r['door']} ${r['fac']}'.trim();
          if (!(fx[k] ??= []).contains(t)) fx[k]!.add(t);
        }
        sec('빠른 하차', Icons.door_sliding_outlined, [for (final e in fx.entries) line(e.key, e.value.take(4).join(' · '))]);

        // 2. 갈아타기 빠른 칸 — 갈아탈 노선(방면)별
        final xg = <String, List<String>>{};
        for (final r in xf) {
          final to = '${r['clsLocCont'] ?? ''}'.trim();
          final at = '${r['stLocCont'] ?? ''}'.trim();
          if (to.isEmpty || at.isEmpty) continue;
          final k = '$to 갈아탈 때';
          if (!(xg[k] ??= []).contains(at)) xg[k]!.add(at);
        }
        sec('갈아타기 빠른 칸', Icons.sync_alt_rounded, [for (final e in xg.entries) line(e.key, e.value.take(3).join(' · '))]);

        // 3. 화장실 — 개찰구 안/밖을 꼭 표시 (밖이면 표를 다시 찍어야 함)
        sec('화장실', Icons.wc_outlined, [
          for (final r in rows('wc'))
            line('${ln(r)}${r['fl']} ${r['at']}'.trim(), [exit(r), '${r['kind']}'].where((x) => x.isNotEmpty).join(' · '), r['in'] == true ? '개찰구 안' : '개찰구 밖'),
        ]);

        // 4. 엘리베이터 — 승강장용(안)과 출구용(밖), 고장이면 표시
        final ev = rows('ev')..sort((a, b) => (a['out'] == true ? 1 : 0) - (b['out'] == true ? 1 : 0));
        sec('엘리베이터', Icons.elevator_outlined, [
          for (final r in ev.take(12))
            line('${ln(r)}${r['at']}'.trim(), [if ('${r['fr']}'.isNotEmpty) '${r['fr']} ↔ ${r['to']}', exit(r)].where((x) => x.isNotEmpty).join(' · '),
                r['ok'] == false ? '점검 중' : (r['out'] == true ? '출구' : null)),
        ]);

        // 5. 수유실 · 물품보관함 · ATM
        sec('수유실', Icons.child_friendly_outlined, [
          for (final r in rows('nr')) line('${ln(r)}${r['fl']} ${exit(r)}'.trim(), '${r['hr']}'.trim(), r['in'] == true ? '개찰구 안' : '개찰구 밖'),
        ]);
        sec('물품보관함', Icons.lock_outline_rounded, [
          for (final r in rows('lk')) line('${ln(r)}${r['at']}'.trim(), (r['n'] ?? 0) is num && (r['n'] as num) > 0 ? '${r['n']}칸' : ''),
        ]);
        sec('ATM', Icons.atm_outlined, [
          for (final r in rows('atm')) line('${ln(r)}${r['fl']} ${r['at']}'.trim(), '${r['hr']}'.trim()),
        ]);

        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          head,
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(kPad, 0, kPad, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (secs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Text('이 역의 역 안 시설 정보는 준비하고 있어요.\n지금은 서울 지하철 1~8호선 역부터 보여 드려요.', textAlign: TextAlign.center, style: T.small),
                  )
                else ...[
                  ...secs,
                  const SizedBox(height: 10),
                  const Text('서울교통공사·철도산업정보센터 공공데이터 기준이에요. 현장과 다를 수 있어요.', style: T.tiny),
                ],
              ]),
            ),
          ),
        ]);
      },
    );
  }
}
