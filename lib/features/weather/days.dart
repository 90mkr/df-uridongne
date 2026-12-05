// 10일 예보 — 오전·오후 하늘, 비 확률(오전/오후), 기온 범위 띠(추우면 파랑 · 따뜻하면 주황)
//  (12-05 대표님: 그냥 뿌려 놓은 것 같다 → 머리 줄·주말 색·오늘 강조·기온 색 띠로 다시 짬)
part of 'feature.dart';

Color _tempColor(double t) {
  // -10° 진한 파랑 → 5° 하늘 → 15° 연두 → 25° 주황 → 33° 빨강
  const stops = [(-10.0, Color(0xFF3B6FD8)), (3.0, Color(0xFF5DB4F0)), (13.0, Color(0xFF7CCB8A)), (22.0, Color(0xFFF2B33D)), (32.0, Color(0xFFE5533B))];
  if (t <= stops.first.$1) return stops.first.$2;
  for (var i = 1; i < stops.length; i++) {
    if (t <= stops[i].$1) {
      final a = stops[i - 1], b = stops[i];
      return Color.lerp(a.$2, b.$2, (t - a.$1) / (b.$1 - a.$1))!;
    }
  }
  return stops.last.$2;
}

class _DaysCard extends StatelessWidget {
  final List<Day> days;
  final double? nowTemp;
  const _DaysCard({required this.days, this.nowTemp});

  static const _wd = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final all = [for (final d in days) ...[d.min, d.max]].whereType<double>().toList();
    final lo = all.isEmpty ? 0.0 : all.reduce(math.min), hi = all.isEmpty ? 1.0 : all.reduce(math.max);
    final rainy = days.where((d) => d.pop >= 60).length;
    return Container(
      decoration: cardBox(),
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          MixTitle('${days.length}일', '예보', size: 14),
          const SizedBox(width: 8),
          Text(rainy == 0 ? '비 소식 없는 한 주' : '비 소식 $rainy일', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: rainy == 0 ? kBlue : const Color(0xFF2F7DD1))),
          const Spacer(),
          Text('${lo.round()}° ~ ${hi.round()}°', style: T.tiny),
        ]),
        const SizedBox(height: 10),
        // 머리 줄
        const Row(children: [
          SizedBox(width: 62),
          SizedBox(width: 72, child: Text('오전  오후', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: kMute))),
          SizedBox(width: 46, child: Text('비', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: kMute))),
          Spacer(),
          Text('최저 · 최고', style: TextStyle(fontSize: 10, color: kMute)),
        ]),
        const SizedBox(height: 2),
        for (var i = 0; i < days.length; i++) _row(days[i], i, lo, hi),
      ]),
    );
  }

  Widget _row(Day d, int i, double lo, double hi) {
    final wd = d.date.weekday;
    final dayCol = i == 0 ? kInk : wd == 7 ? const Color(0xFFD94B4B) : wd == 6 ? const Color(0xFF3A74D0) : kInk;
    final name = i == 0 ? '오늘' : i == 1 ? '내일' : _wd[wd - 1];
    final today = i == 0;
    return Container(
      decoration: BoxDecoration(
        color: today ? const Color(0xFFF5FAF7) : null,
        borderRadius: BorderRadius.circular(5),
        border: today ? null : const Border(top: BorderSide(color: Color(0xFFF0F1F4))),
      ),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        SizedBox(
          width: 62,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(name, style: TextStyle(fontSize: 13.5, fontWeight: today ? FontWeight.w800 : FontWeight.w700, color: dayCol)),
              const SizedBox(width: 4),
              Text('${d.date.day}', style: const TextStyle(fontSize: 10.5, color: kMute)),
            ]),
          ),
        ),
        SizedBox(
          width: 72,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SkyIcon(d.am, size: 30),
            const SizedBox(width: 4),
            SkyIcon(d.pm, size: 30),
          ]),
        ),
        SizedBox(
          width: 46,
          child: Text(
            d.pop >= 20 ? '${d.pop}%' : '',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: d.pop >= 60 ? const Color(0xFF2F7DD1) : const Color(0xFF8DB4E2)),
          ),
        ),
        SizedBox(width: 30, child: Text(_deg(d.min), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, color: kSub))),
        const SizedBox(width: 8),
        Expanded(child: _band(d, lo, hi, today ? nowTemp : null)),
        const SizedBox(width: 8),
        SizedBox(width: 30, child: Text(_deg(d.max), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
      ]),
    );
  }

  // 기온 범위 띠 — 그 날 최저~최고를 이 주 전체 범위 안에, 색은 기온 따라
  Widget _band(Day d, double lo, double hi, double? now) {
    if (d.min == null || d.max == null || hi <= lo) return const SizedBox(height: 5);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      double x(double t) => ((t - lo) / (hi - lo)).clamp(0.0, 1.0) * w;
      final a = x(d.min!), b = math.max(x(d.max!), a + 6);
      return SizedBox(
        height: 10,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: 0, right: 0, top: 2.5, height: 5, child: Container(decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(3)))),
          Positioned(
            left: a,
            width: b - a,
            top: 2.5,
            height: 5,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(colors: [_tempColor(d.min!), _tempColor(d.max!)]),
              ),
            ),
          ),
          if (now != null)
            Positioned(
              left: x(now) - 5,
              top: 0,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: kInk, width: 1)),
              ),
            ),
        ]),
      );
    });
  }
}
