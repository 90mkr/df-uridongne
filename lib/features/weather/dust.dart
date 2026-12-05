// 미세먼지 — 에너지 등급표처럼 반원 눈금 두 개 (12-05 대표님: 가로 막대보다 반원이 눈에 확 들어옴)
part of 'feature.dart';

class _DustCard extends StatelessWidget {
  final Dust? d;
  final List<DustDay> days;
  const _DustCard({required this.d, required this.days});

  static const _wd = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final where = d == null
        ? ''
        : [
            if (d.approx) '모델 추정값' else if (d.station.isNotEmpty) '${d.station} 측정소',
            if (d.time.length >= 13) '${d.time.substring(11)} 기준',
          ].join(' · ');
    final now = DateTime.now().toUtc().add(const Duration(hours: 9));
    String label(DateTime t) {
      final diff = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
      return diff == 0 ? '오늘' : diff == 1 ? '내일' : diff == 2 ? '모레' : _wd[t.weekday - 1];
    }

    final worst = d?.worst ?? 0;
    final say = switch (worst) {
      1 => '공기가 깨끗해요',
      2 => '무난한 공기예요',
      3 => '마스크를 챙기세요',
      4 => '바깥 활동을 줄이세요',
      _ => '',
    };

    return Container(
      decoration: cardBox(),
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const MixTitle('미세먼지', '지금', size: 14),
          if (say.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(say, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: gradeColor(worst))),
          ],
          const Spacer(),
          if (where.isNotEmpty) Text(where, style: T.tiny),
        ]),
        if (d != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _Semi(name: '미세먼지', unit: 'PM10', value: d.pm10, grade: d.g10, cuts: const [0, 30, 80, 150, 250])),
            const SizedBox(width: 12),
            Expanded(child: _Semi(name: '초미세먼지', unit: 'PM2.5', value: d.pm25, grade: d.g25, cuts: const [0, 15, 35, 75, 125])),
          ]),
          if (d.gO3 >= 3) ...[
            const SizedBox(height: 10),
            Text('오존 ${gradeText[d.gO3]} · 한낮 바깥 활동 줄이기', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: gradeColor(d.gO3))),
          ],
        ],
        if (days.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(height: 1, color: kLine),
          const SizedBox(height: 12),
          const Text('요일별 예보', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // 줄 이름
              const Padding(
                padding: EdgeInsets.only(top: 22, right: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: 26, child: Align(alignment: Alignment.centerLeft, child: Text('미세', style: TextStyle(fontSize: 11, color: kSub)))),
                  SizedBox(height: 4),
                  SizedBox(height: 26, child: Align(alignment: Alignment.centerLeft, child: Text('초미세', style: TextStyle(fontSize: 11, color: kSub)))),
                ]),
              ),
              for (final x in days)
                Container(
                  width: 54,
                  margin: const EdgeInsets.only(right: 4),
                  child: Column(children: [
                    SizedBox(
                      height: 22,
                      child: Text(label(x.date),
                          style: TextStyle(fontSize: 11.5, fontWeight: label(x.date) == '오늘' ? FontWeight.w800 : FontWeight.w600, color: label(x.date) == '오늘' ? kInk : kSub)),
                    ),
                    _pill(x.g10, ''),
                    const SizedBox(height: 4),
                    _pill(x.g25, x.week25),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          const Text('사흘 뒤부터는 초미세먼지만 「낮음·높음」으로 예보돼요.', style: T.tiny),
        ],
      ]),
    );
  }

  Widget _pill(int g, String week) {
    final txt = g > 0 ? gradeText[g] : week.isNotEmpty ? week : '-';
    final col = g > 0 ? gradeColor(g) : week == '높음' ? gradeColor(3) : week.isNotEmpty ? gradeColor(1) : kMute;
    return Container(
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: txt == '-' ? const Color(0xFFF4F5F7) : col.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(5)),
      child: Text(txt == '매우나쁨' ? '매우​나쁨' : txt, maxLines: 1, style: TextStyle(fontSize: txt.length > 3 ? 10.5 : 11.5, fontWeight: FontWeight.w700, color: col)),
    );
  }
}

/// 반원 눈금 — 네 등급 색 띠 + 바늘 + 가운데 등급
class _Semi extends StatelessWidget {
  final String name, unit;
  final int? value;
  final int grade;
  final List<int> cuts; // 등급 경계 (5개)
  const _Semi({required this.name, required this.unit, required this.value, required this.grade, required this.cuts});

  double? get _pos {
    final v = value;
    if (v == null) return null;
    final gi = grade.clamp(1, 4);
    final lo = cuts[gi - 1], hi = cuts[gi];
    return (((gi - 1) + ((v - lo) / (hi - lo)).clamp(0.0, 1.0)) / 4).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final col = gradeColor(grade);
    return Column(children: [
      AspectRatio(
        aspectRatio: 1.75,
        child: LayoutBuilder(builder: (context, box) {
          return Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _SemiPainter(_pos, grade))),
            // 가운데 등급·수치
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(children: [
                Text(grade > 0 ? gradeText[grade] : '-',
                    style: TextStyle(fontSize: grade == 4 ? 17 : 21, fontWeight: FontWeight.w800, color: col, letterSpacing: -0.6, height: 1.1)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: value == null ? '-' : '$value', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
                  const TextSpan(text: ' ㎍/㎥', style: TextStyle(fontSize: 10, color: kMute)),
                ])),
              ]),
            ),
          ]);
        }),
      ),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        TextSpan(text: name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
        TextSpan(text: '  $unit', style: const TextStyle(fontSize: 10, color: kMute)),
      ])),
    ]);
  }
}

class _SemiPainter extends CustomPainter {
  final double? pos;
  final int grade;
  _SemiPainter(this.pos, this.grade);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 11.0;
    final r = math.min(size.width / 2, size.height) - stroke / 2 - 2;
    final center = Offset(size.width / 2, r + stroke / 2 + 2);
    final rect = Rect.fromCircle(center: center, radius: r);
    const gap = 0.035;
    for (var g = 1; g <= 4; g++) {
      final start = math.pi + (g - 1) * math.pi / 4 + (g == 1 ? 0 : gap / 2);
      final sweep = math.pi / 4 - (g == 1 || g == 4 ? gap / 2 : gap);
      final p = Paint()
        ..color = gradeColor(g).withValues(alpha: g == grade ? 1 : 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = g == 1 || g == 4 ? StrokeCap.round : StrokeCap.butt;
      canvas.drawArc(rect, start, sweep, false, p);
    }
    // 바늘 (가운데 글자를 가리지 않게 바깥쪽 짧게)
    final ps = pos;
    if (ps != null) {
      final a = math.pi + math.pi * ps;
      final dir = Offset(math.cos(a), math.sin(a));
      final tip = center + dir * (r + stroke / 2 + 1);
      final base = center + dir * (r - stroke / 2 - 9);
      canvas.drawLine(base, tip, Paint()
        ..color = kInk
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round);
      canvas.drawCircle(center + dir * r, 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(center + dir * r, 5.5, Paint()
        ..color = kInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(covariant _SemiPainter old) => old.pos != pos || old.grade != grade;
}
