// 오늘 생활 지수 — 단지 홈 「알림판」처럼 맨 위에 오늘의 한마디, 아래에 지수 여섯 칸
//  (12-05 대표님: 박스를 몰아 놓은 것 같다 → 한마디 + 3칸 격자 + 주의 띠로 다시 짬)
part of 'feature.dart';

/// 지수 한 칸 — level 0 좋음(초록) · 1 보통(검정) · 2 주의(주황)
class LifeIdx {
  final String key, icon, name, status, detail;
  final int level;
  const LifeIdx(this.key, this.icon, this.name, this.status, this.detail, this.level);
}

/// 꼭 짚을 것 (마스크·동파·빙판·폭염) — 격자 위 주황 띠
class LifeWarn {
  final String icon, title, sub;
  const LifeWarn(this.icon, this.title, this.sub);
}

const _shortClothes = ['두꺼운 패딩', '패딩·코트', '코트·니트', '자켓·트렌치', '가벼운 자켓', '니트·맨투맨', '긴팔·겉옷', '반팔·셔츠', '반팔'];
int _clothesStep(double t) => t <= -5 ? 0 : t <= 4 ? 1 : t <= 8 ? 2 : t <= 11 ? 3 : t <= 16 ? 4 : t <= 19 ? 5 : t <= 22 ? 6 : t <= 27 ? 7 : 8;

(List<LifeIdx>, List<LifeWarn>) lifeIndex(Weather w) {
  final idx = <LifeIdx>[];
  final warn = <LifeWarn>[];
  final next12 = w.hours.take(12).toList();
  final next24 = w.hours.take(24).toList();
  final d = w.dust;
  final td = w.today;
  final t = w.feels ?? w.temp;
  final todayDust = w.dustDays.isEmpty ? null : w.dustDays.first;
  final dustNow = d?.worst ?? 0;
  final dustToday = math.max(todayDust?.g10 ?? 0, todayDust?.g25 ?? 0);
  final dustG = math.max(dustNow, dustToday);
  final dustBad = dustG >= 3;

  // 우산
  final wet = next12.where((h) => (h.pop ?? 0) >= 60 || isWet(h.sky)).toList();
  if (isWet(w.sky)) {
    final stop = rainStop(w);
    idx.add(LifeIdx('umbrella', 'umbrella', '우산', '꼭 챙기세요', stop ?? '지금 ${skyText(w.sky)} 오고 있어요', 2));
  } else if (wet.isNotEmpty) {
    final h = wet.first;
    final what = h.sky == Sky.snow || h.sky == Sky.sleet ? skyText(h.sky) : '비';
    idx.add(LifeIdx('umbrella', 'umbrella', '우산', '챙기세요', '${_when(h.t)} $what ${h.pop ?? 0}%', 2));
  } else if (next12.any((h) => (h.pop ?? 0) >= 30)) {
    idx.add(const LifeIdx('umbrella', 'umbrella', '우산', '작은 우산', '비 올 확률이 조금 있어요', 1));
  } else {
    idx.add(const LifeIdx('umbrella', 'umbrella', '우산', '필요 없어요', '12시간 비 소식 없음', 0));
  }

  // 옷차림
  if (t != null) {
    final c = _clothes(t);
    final gap = td?.min != null && td?.max != null && td!.max! - td.min! >= 10;
    idx.add(LifeIdx('clothes', 'shirt', '옷차림', _shortClothes[_clothesStep(t)], gap ? '일교차 커요 · 겉옷 하나 더' : c.$2, 1));
  }

  // 빨래
  final dry = next24.every((h) => (h.pop ?? 0) < 30 && !isWet(h.sky));
  final humid = next24.where((h) => h.t.hour >= 9 && h.t.hour <= 17 && h.hum != null).map((h) => h.hum!).toList();
  final avgHum = humid.isEmpty ? (w.hum ?? 60) : humid.reduce((a, b) => a + b) / humid.length;
  if (dry && avgHum < 65 && !dustBad) {
    idx.add(const LifeIdx('laundry', 'laundry', '빨래', '잘 말라요', '바깥에 널어도 좋아요', 0));
  } else {
    final why = next24.any((h) => (h.pop ?? 0) >= 60 || isWet(h.sky))
        ? '비 소식이 있어요'
        : !dry
            ? '비 올 확률이 조금 있어요'
            : dustBad
                ? '미세먼지가 나빠요'
                : '습도가 높아 더디 말라요';
    idx.add(LifeIdx('laundry', 'laundry', '빨래', '실내 건조', why, next24.any((h) => isWet(h.sky)) ? 2 : 1));
  }

  // 세차 (앞으로 2~3일)
  final rain3 = w.hours.any((h) => (h.pop ?? 0) >= 60) || w.days.skip(1).take(2).any((x) => x.pop >= 60);
  final rain3some = w.days.skip(1).take(2).any((x) => x.pop >= 40);
  idx.add(rain3
      ? const LifeIdx('carwash', 'car', '세차', '미루세요', '2~3일 안에 비 소식', 2)
      : rain3some
          ? const LifeIdx('carwash', 'car', '세차', '조금 기다려요', '비 올 확률이 조금 있어요', 1)
          : const LifeIdx('carwash', 'car', '세차', '하기 좋아요', '2~3일 비 소식 없음', 0));

  // 환기 (미세먼지 기준, 한낮이 공기가 잘 섞여 가장 좋음)
  if (dustBad) {
    idx.add(const LifeIdx('air', 'window', '환기', '닫아 두세요', '요리할 땐 3분만 짧게', 2));
  } else if (isWet(w.sky)) {
    idx.add(const LifeIdx('air', 'window', '환기', '비 그친 뒤', '하루 세 번, 10분씩', 1));
  } else {
    idx.add(LifeIdx('air', 'window', '환기', '오후 2~4시', dustG == 1 ? '공기 깨끗 · 10분씩' : '공기가 잘 섞이는 한낮', 0));
  }

  // 자외선
  final uv = w.uv;
  idx.add(uv == null
      ? const LifeIdx('uv', 'sun', '자외선', '낮음', '해가 약한 시간이에요', 0)
      : LifeIdx('uv', 'sun', '자외선', uvText(uv), uv >= 6 ? '한낮엔 모자·선크림' : uv >= 3 ? '오래 밖에 있으면 선크림' : '선크림 없어도 괜찮아요', uv >= 6 ? 2 : uv >= 3 ? 1 : 0));

  // 꼭 짚을 것
  if (dustBad) {
    warn.add(LifeWarn('mask', '마스크 챙기세요', dustG == 4 ? '바깥 운동은 오늘 쉬어 가세요' : 'KF80 이상이 좋아요'));
  }
  final fz = w.freeze;
  final low = td?.min;
  if ((fz != null && fz >= 50) || (low != null && low <= -5)) {
    warn.add(LifeWarn('thermo', '동파 조심하세요', (fz ?? 0) >= 75 || (low ?? 0) <= -10 ? '수도꼭지를 조금 틀어 두세요' : '수도·보일러 배관을 살펴 주세요'));
  } else if (t != null && t <= 1 && (isWet(w.sky) || next12.any((h) => isWet(h.sky)))) {
    warn.add(const LifeWarn('thermo', '길이 미끄러워요', '계단·단지 경사로 조심'));
  } else if ((td?.max ?? 0) >= 33) {
    warn.add(const LifeWarn('thermo', '무더위 조심하세요', '한낮 바깥 활동은 줄이세요'));
  }
  return (idx, warn);
}

const _lvColor = [kBlue, kInk, Color(0xFFE0700F)];

class _TipIcon extends StatelessWidget {
  final String name;
  final double size;
  const _TipIcon(this.name, {this.size = 28});
  @override
  Widget build(BuildContext context) => Image.asset('assets/art/tip_$name.png',
      width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => SizedBox(width: size, height: size));
}

/// 날씨 화면 맨 위 알림판: 오늘의 한마디 + 주의 띠 + 지수 6칸
class _LifeBoard extends StatelessWidget {
  final Weather w;
  const _LifeBoard({required this.w});

  @override
  Widget build(BuildContext context) {
    final b = weatherBrief(w, DateTime.now());
    final (idx, warn) = lifeIndex(w);
    return Container(
      decoration: cardBox(),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 한마디 (단지 홈 알림판과 같은 짜임)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('오늘의 날씨 한마디', style: TextStyle(fontSize: 11.5, color: kBlue, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: b.bold),
                if (b.hot.isNotEmpty) TextSpan(text: b.hot, style: const TextStyle(color: kBlue)),
                TextSpan(text: b.rest),
              ]),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.7, height: 1.25),
            ),
            if (b.sub.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(b.sub, style: const TextStyle(fontSize: 12.5, color: kSub, letterSpacing: -0.2, height: 1.35)),
            ],
          ]),
        ),
        // 주의 띠
        for (final x in warn)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            decoration: BoxDecoration(color: kSoftOrange, borderRadius: BorderRadius.circular(5)),
            child: Row(children: [
              _TipIcon(x.icon, size: 26),
              const SizedBox(width: 8),
              Text(x.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFC2560A), letterSpacing: -0.3)),
              const SizedBox(width: 8),
              Expanded(child: Text(x.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Color(0xFF9A5A2A)))),
            ]),
          ),
        Container(height: 1, color: kLine, margin: EdgeInsets.only(top: warn.isEmpty ? 0 : 6)),
        // 지수 격자 — 칸 사이 가는 선만 (상자 안 상자 없이)
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 560 ? 6 : 3;
          final rows = (idx.length / cols).ceil();
          return Column(children: [
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) Container(height: 1, color: kLine),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) Container(width: 1, color: kLine),
                    Expanded(child: r * cols + c < idx.length ? _IdxCell(idx[r * cols + c]) : const SizedBox()),
                  ],
                ]),
              ),
            ],
          ]);
        }),
      ]),
    );
  }
}

class _IdxCell extends StatelessWidget {
  final LifeIdx x;
  const _IdxCell(this.x);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 13),
      child: Column(children: [
        _TipIcon(x.icon, size: 40),
        const SizedBox(height: 6),
        Text(x.name, style: const TextStyle(fontSize: 11, color: kSub, height: 1.2)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(x.status, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: _lvColor[x.level], height: 1.25)),
        ),
        const SizedBox(height: 3),
        Text(x.detail,
            maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: kMute, height: 1.3, letterSpacing: -0.2)),
      ]),
    );
  }
}

/// 단지 홈 알림판에 고를 수 있게 날씨가 내놓는 줄들 (본부 요청 weather-1205-알림판-고르기)
///  key: 'weather'(오늘의 한마디) · 'umbrella' · 'clothes' · 'laundry' · 'carwash' · 'air' · 'uv' · 'dust'
List<(String, String, Brief)> weatherBriefs(Weather w, DateTime now) {
  final main = weatherBrief(w, now);
  final (idx, _) = lifeIndex(w);
  final out = <(String, String, Brief)>[('weather', '오늘의 날씨 한마디', main)];
  for (final x in idx) {
    out.add((
      x.key,
      '생활 지수 · ${x.name}',
      Brief(icon: 'weather', kicker: '오늘 생활 지수 · ${x.name}', bold: '${x.name} ', hot: x.status, sub: x.detail, score: x.level == 2 ? 70 : x.level == 0 ? 30 : 40),
    ));
  }
  final d = w.dust;
  if (d != null && d.worst > 0) {
    out.add((
      'dust',
      '미세먼지',
      Brief(icon: 'weather', kicker: '지금 미세먼지', bold: '미세먼지 ', hot: gradeText[d.worst], sub: '미세 ${d.pm10 ?? '-'} · 초미세 ${d.pm25 ?? '-'} ㎍/㎥', score: d.worst >= 3 ? 80 : 32),
    ));
  }
  return out;
}
