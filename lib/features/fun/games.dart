// 재미 코너 게임 모음 (본부 방, 대표님 요청 12-03)
// 모두 이 휴대폰 안에서만 돌아갑니다. 서버·로그인·저장 없음 (기록을 남기고 싶으면 나중에 mydata.dart 로).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

// 공통 단추: 흰 바탕 + 옅은 테두리 (강조는 파랑 한 가지)
Widget funBtn(String label, VoidCallback onTap, {bool strong = false}) => Material(
      color: strong ? kBlue : Colors.white,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: strong ? kBlue : kCardLine)),
          child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: strong ? Colors.white : kInk)),
        ),
      ),
    );

// 가운데 큰 글 한 줄
Widget funBig(String text, {double size = 20}) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.3, color: kInk),
    );

// 1. 손가락 복불복 -----------------------------------------------------------
class FingerGame extends StatefulWidget {
  const FingerGame({super.key});
  @override
  State<FingerGame> createState() => _FingerGameState();
}

class _FingerGameState extends State<FingerGame> {
  static const _colors = [
    Color(0xFF17924F), Color(0xFFE0703C), Color(0xFF3B7DDD), Color(0xFF9B51E0), Color(0xFFD64575),
    Color(0xFF1B9AAA), Color(0xFFB08900), Color(0xFF5C6BC0), Color(0xFF2E7D32), Color(0xFFC62828),
  ];
  final Map<int, Offset> pts = {};
  final rnd = math.Random();
  Timer? timer;
  int? winner;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  // 손가락 변화가 멈추고 1.5초 뒤 한 명을 고른다
  void _schedule() {
    timer?.cancel();
    if (pts.length < 2) return;
    timer = Timer(const Duration(milliseconds: 1500), _pick);
  }

  void _pick() {
    if (pts.length < 2) return;
    final keys = pts.keys.toList();
    final w = keys[rnd.nextInt(keys.length)];
    HapticFeedback.mediumImpact();
    setState(() => winner = w);
  }

  void _down(PointerDownEvent e) {
    setState(() {
      winner = null;
      pts[e.pointer] = e.localPosition;
    });
    _schedule();
  }

  void _move(PointerMoveEvent e) {
    if (pts.containsKey(e.pointer)) setState(() => pts[e.pointer] = e.localPosition);
  }

  void _up(PointerEvent e) {
    setState(() {
      pts.remove(e.pointer);
      winner = null;
    });
    _schedule();
  }

  Widget _dot(int id, Offset p) {
    final won = winner == id;
    final d = won ? 112.0 : 66.0;
    return Positioned(
      left: p.dx - d / 2,
      top: p.dy - d / 2,
      width: d,
      height: d,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _colors[id % _colors.length],
          border: won ? Border.all(color: Colors.white, width: 5) : null,
          boxShadow: won ? const [BoxShadow(color: Colors.black26, blurRadius: 14)] : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final msg = winner != null
        ? '당첨!'
        : pts.isEmpty
            ? '손가락 여러 개를 화면에 올려 보세요'
            : pts.length < 2
                ? '한 손가락 더 올려 주세요'
                : '잠시만 기다리는 중…';
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), child: funBig(msg, size: 17)),
      Expanded(
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(color: const Color(0xFFF4F7F5), borderRadius: BorderRadius.circular(kRadius)),
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Stack(clipBehavior: Clip.none, children: [for (final e in pts.entries) _dot(e.key, e.value)]),
          ),
        ),
      ),
    ]);
  }
}

// 2. 폭탄 돌리기 -----------------------------------------------------------
class BombGame extends StatefulWidget {
  const BombGame({super.key});
  @override
  State<BombGame> createState() => _BombGameState();
}

class _BombGameState extends State<BombGame> {
  final ctrl = TextEditingController(text: '가, 나, 다, 라');
  final rnd = math.Random();
  List<String> names = [];
  int holder = 0;
  int left = 0; // 몇 초 뒤 터질지 (화면에는 안 보임)
  bool playing = false;
  bool boom = false;
  Timer? t;

  @override
  void dispose() {
    t?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  void _start() {
    final list = ctrl.text.split(RegExp(r'[,，\s]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (list.length < 2) {
      toast(context, '두 명 이상 적어 주세요');
      return;
    }
    t?.cancel();
    setState(() {
      names = list;
      holder = 0;
      left = 3 + rnd.nextInt(10); // 3~12초 사이 무작위
      playing = true;
      boom = false;
    });
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        left -= 1;
        if (left <= 0) {
          t?.cancel();
          playing = false;
          boom = true;
          HapticFeedback.heavyImpact();
        }
      });
    });
  }

  void _pass() {
    if (!playing) return;
    HapticFeedback.lightImpact();
    setState(() => holder = (holder + 1) % names.length);
  }

  @override
  Widget build(BuildContext context) {
    if (boom) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('펑!', style: TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: Color(0xFFC62828))),
            const SizedBox(height: 14),
            funBig('${names[holder]} 님이 걸렸어요'),
            const SizedBox(height: 24),
            funBtn('다시 하기', () => setState(() => boom = false), strong: true),
          ]),
        ),
      );
    }
    if (!playing) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('이름을 쉼표로 나눠 적어 주세요', style: T.small),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kCardLine)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kCardLine)),
            ),
          ),
          const SizedBox(height: 16),
          funBtn('시작', _start, strong: true),
        ]),
      );
    }
    return Column(children: [
      Expanded(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('지금 폭탄을 든 사람', style: T.small),
            const SizedBox(height: 10),
            funBig(names[holder], size: 34),
            const SizedBox(height: 10),
            const Text('언제 터질지 모르니 빨리 넘기세요', style: T.small),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: SizedBox(width: double.infinity, child: funBtn('다음 사람에게 넘기기', _pass, strong: true)),
      ),
    ]);
  }
}

// 3. 음식 월드컵 -----------------------------------------------------------
const _foods = [
  ('food_chicken.png', '치킨'),
  ('food_pizza.png', '피자'),
  ('food_burger.png', '햄버거'),
  ('food_gukbap.png', '국밥'),
  ('food_jokbal.png', '족발'),
  ('food_sashimi.png', '회'),
  ('food_noodle.png', '국수'),
  ('food_meat.png', '고기'),
];

class FoodCupGame extends StatefulWidget {
  const FoodCupGame({super.key});
  @override
  State<FoodCupGame> createState() => _FoodCupGameState();
}

class _FoodCupGameState extends State<FoodCupGame> {
  final rnd = math.Random();
  late List<int> cur;
  List<int> nxt = [];
  int k = 0; // 지금 대결 번호
  int? champ;

  @override
  void initState() {
    super.initState();
    _prep();
  }

  void _prep() {
    cur = List.generate(_foods.length, (i) => i)..shuffle(rnd);
    nxt = [];
    k = 0;
    champ = null;
  }

  void _reset() => setState(_prep);

  String get _round => cur.length == 2 ? '결승' : cur.length == 4 ? '준결승' : '${cur.length}강';

  void _pick(int idx) {
    HapticFeedback.selectionClick();
    setState(() {
      nxt.add(idx);
      k++;
      if (k * 2 >= cur.length) {
        if (nxt.length == 1) {
          champ = nxt.first;
        } else {
          cur = nxt;
          nxt = [];
          k = 0;
        }
      }
    });
  }

  Widget _card(int idx) => Expanded(
        child: GestureDetector(
          onTap: () => _pick(idx),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            decoration: cardBox(),
            child: Column(children: [
              Expanded(child: Image.asset('assets/art/${_foods[idx].$1}', fit: BoxFit.contain)),
              const SizedBox(height: 8),
              Text(_foods[idx].$2, style: T.title),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (champ != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          const SizedBox(height: 8),
          const Text('우승', style: T.small),
          const SizedBox(height: 10),
          Expanded(child: Image.asset('assets/art/${_foods[champ!].$1}', fit: BoxFit.contain)),
          const SizedBox(height: 10),
          funBig('${_foods[champ!].$2}!', size: 26),
          const SizedBox(height: 18),
          funBtn('다시 하기', _reset, strong: true),
        ]),
      );
    }
    final a = cur[k * 2];
    final b = cur[k * 2 + 1];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(children: [
        Text('$_round · ${k + 1} / ${cur.length ~/ 2}', style: T.small),
        const SizedBox(height: 10),
        Expanded(
          child: Row(children: [_card(a), const SizedBox(width: 10), _card(b)]),
        ),
        const SizedBox(height: 12),
        const Text('더 먹고 싶은 쪽을 누르세요', style: T.small),
      ]),
    );
  }
}

// 4. 밸런스 게임 -----------------------------------------------------------
const _balance = [
  ['평생 라면만 먹기', '평생 치킨만 먹기'],
  ['여행은 바다', '여행은 산'],
  ['아침형 인간', '저녁형 인간'],
  ['하루만 투명 인간 되기', '하루만 하늘 날기'],
  ['과거로 가기', '미래로 가기'],
  ['비 오는 날 산책', '눈 오는 날 산책'],
  ['커피가 평생 무료', '차가 평생 무료'],
  ['혼밥이 편하다', '여럿이 먹는 밥이 좋다'],
  ['극장에서 영화 보기', '집에서 편하게 영화 보기'],
  ['월급 300에 야근 많음', '월급 250에 칼퇴'],
  ['매일 10분 일찍 일어나기', '매일 10분 늦게 자기'],
  ['여름이 더 긴 해', '겨울이 더 긴 해'],
  ['다시 태어나면 고양이', '다시 태어나면 강아지'],
  ['고기 없이 살기', '채소 없이 살기'],
];

class BalanceGame extends StatefulWidget {
  const BalanceGame({super.key});
  @override
  State<BalanceGame> createState() => _BalanceGameState();
}

class _BalanceGameState extends State<BalanceGame> {
  final rnd = math.Random();
  late List<List<String>> deck;
  int i = 0;
  int? chosen;

  @override
  void initState() {
    super.initState();
    _prep();
  }

  void _prep() {
    deck = [..._balance]..shuffle(rnd);
    i = 0;
    chosen = null;
  }

  void _reset() => setState(_prep);

  Widget _choice(int side) => Expanded(
        child: GestureDetector(
          onTap: chosen == null
              ? () {
                  HapticFeedback.selectionClick();
                  setState(() => chosen = side);
                }
              : null,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: chosen == side ? kBlue : Colors.white,
              borderRadius: BorderRadius.circular(kRadius),
              border: Border.all(color: chosen == side ? kBlue : kCardLine),
            ),
            child: Text(
              deck[i][side],
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.3, color: chosen == side ? Colors.white : kInk),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(children: [
        Text('${i + 1} / ${deck.length}', style: T.small),
        const SizedBox(height: 16),
        Expanded(
          child: Column(children: [
            _choice(0),
            const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('또는', style: T.small)),
            _choice(1),
          ]),
        ),
        const SizedBox(height: 16),
        if (chosen != null)
          SizedBox(
            width: double.infinity,
            child: funBtn(i + 1 < deck.length ? '다음' : '처음부터', () {
              if (i + 1 < deck.length) {
                setState(() {
                  i++;
                  chosen = null;
                });
              } else {
                _reset();
              }
            }, strong: true),
          )
        else
          Text('둘 중 하나를 골라 주세요', style: T.small, textAlign: TextAlign.center),
      ]),
    );
  }
}

// 5. 두뇌 테스트 (숫자 기억) -----------------------------------------------
class MemoryGame extends StatefulWidget {
  const MemoryGame({super.key});
  @override
  State<MemoryGame> createState() => _MemoryGameState();
}

enum _MemPhase { idle, show, input, done }

class _MemoryGameState extends State<MemoryGame> {
  final rnd = math.Random();
  final ctrl = TextEditingController();
  _MemPhase phase = _MemPhase.idle;
  int len = 3;
  int score = 0;
  String digits = '';
  Timer? t;

  @override
  void dispose() {
    t?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  void _start() {
    len = 3;
    score = 0;
    _round();
  }

  void _round() {
    digits = List.generate(len, (_) => rnd.nextInt(10)).join();
    ctrl.clear();
    setState(() => phase = _MemPhase.show);
    t?.cancel();
    // 자릿수만큼 보여 주는 시간을 늘린다
    t = Timer(Duration(milliseconds: 900 + len * 600), () {
      if (mounted) setState(() => phase = _MemPhase.input);
    });
  }

  void _check() {
    if (ctrl.text.trim() == digits) {
      HapticFeedback.selectionClick();
      setState(() {
        score = len;
        len++;
      });
      _round();
    } else {
      HapticFeedback.heavyImpact();
      setState(() => phase = _MemPhase.done);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (phase) {
      case _MemPhase.idle:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              funBig('잠깐 보이는 숫자를 기억해 보세요'),
              const SizedBox(height: 8),
              const Text('3자리부터 시작해서 하나씩 늘어나요', style: T.small, textAlign: TextAlign.center),
              const SizedBox(height: 22),
              funBtn('시작', _start, strong: true),
            ]),
          ),
        );
      case _MemPhase.show:
        return Center(
          child: Text(digits, style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800, letterSpacing: 10, color: kInk)),
        );
      case _MemPhase.input:
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$len자리 · 방금 본 숫자를 입력하세요', style: T.small),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, letterSpacing: 6, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kCardLine)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: kCardLine)),
              ),
              onSubmitted: (_) => _check(),
            ),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: funBtn('확인', _check, strong: true)),
          ]),
        );
      case _MemPhase.done:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              funBig(score == 0 ? '아쉬워요' : '$score자리까지 맞혔어요', size: 24),
              const SizedBox(height: 6),
              Text('정답은 $digits 였어요', style: T.small),
              const SizedBox(height: 22),
              funBtn('다시 하기', _start, strong: true),
            ]),
          ),
        );
    }
  }
}

// 6. 오늘의 퀴즈 -----------------------------------------------------------
// [문제, 보기 3개, 정답 번호(0부터), 해설]
const _quiz = [
  ['물은 표준 기압에서 몇 도에 끓을까요?', ['80도', '100도', '120도'], 1, '표준 기압에서 물은 100도에 끓어요.'],
  ['우리나라 국경일이 아닌 날은?', ['삼일절', '개천절', '추석'], 2, '추석은 명절이고 국경일은 아니에요.'],
  ['한 주는 며칠일까요?', ['5일', '7일', '8일'], 1, '일요일부터 토요일까지 7일이에요.'],
  ['1년은 약 며칠일까요?', ['365일', '300일', '400일'], 0, '지구가 태양을 한 바퀴 도는 데 약 365일 걸려요.'],
  ['성인의 뼈는 보통 몇 개일까요?', ['206개', '300개', '150개'], 0, '성인은 보통 206개예요.'],
  ['세종대왕이 만든 것은?', ['한글', '거북선', '팔만대장경'], 0, '한글은 1446년에 반포됐어요.'],
  ['세계에서 가장 넓은 바다는?', ['대서양', '태평양', '인도양'], 1, '태평양이 가장 넓어요.'],
  ['1킬로미터는 몇 미터일까요?', ['100미터', '1000미터', '10000미터'], 1, '1km는 1000m예요.'],
  ['계란 한 판은 보통 몇 개일까요?', ['10개', '20개', '30개'], 2, '계란 한 판은 보통 30개예요.'],
  ['무지개는 보통 몇 가지 색으로 말할까요?', ['5가지', '7가지', '9가지'], 1, '빨주노초파남보 일곱 가지 색이에요.'],
];

class QuizGame extends StatefulWidget {
  const QuizGame({super.key});
  @override
  State<QuizGame> createState() => _QuizGameState();
}

class _QuizGameState extends State<QuizGame> {
  final rnd = math.Random();
  late int idx;
  int? picked;

  @override
  void initState() {
    super.initState();
    // 오늘 날짜에 맞춘 문제로 시작
    final now = DateTime.now();
    idx = now.difference(DateTime(now.year, 1, 1)).inDays % _quiz.length;
  }

  void _next() {
    setState(() {
      idx = (idx + 1 + rnd.nextInt(_quiz.length - 1)) % _quiz.length;
      picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _quiz[idx];
    final ans = q[2] as int;
    final opts = q[1] as List<String>;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('오늘의 퀴즈', style: T.small),
        const SizedBox(height: 8),
        funBig(q[0] as String, size: 18),
        const SizedBox(height: 18),
        for (var i = 0; i < opts.length; i++) ...[
          SizedBox(
            width: double.infinity,
            child: GestureDetector(
              onTap: picked == null
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => picked = i);
                    }
                  : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: picked != null && i == ans ? const Color(0xFFE7F6EE) : Colors.white,
                  borderRadius: BorderRadius.circular(kRadius),
                  border: Border.all(color: picked == i ? kBlue : kCardLine),
                ),
                child: Text(opts[i], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (picked != null) ...[
          const SizedBox(height: 8),
          Text(picked == ans ? '맞혔어요!' : '아쉬워요, 정답은 ${opts[ans]}', style: T.h2),
          const SizedBox(height: 4),
          Text(q[3] as String, style: T.small),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: funBtn('다음 문제', _next, strong: true)),
        ],
      ]),
    );
  }
}

// 7. 오늘의 운세 (재미로) ------------------------------------------------------
const _fortune = [
  '좋은 소식이 조용히 찾아와요.',
  '서두르지 않아도 되는 날이에요.',
  '작은 친절이 큰 웃음으로 돌아와요.',
  '평소보다 한 걸음 가볍게 움직여 보세요.',
  '마음에 걸리던 일이 자연스럽게 풀려요.',
  '점심은 새로운 곳에서 골라 보세요.',
  '반가운 연락이 올지도 몰라요.',
  '차분히 정리하면 생각보다 많이 해낼 수 있어요.',
  '오늘은 쉬는 것도 좋은 선택이에요.',
  '뜻밖의 칭찬을 듣게 될지도 몰라요.',
];
const _luckyColor = ['초록', '파랑', '노랑', '주황', '보라', '분홍', '하양', '남색'];

class FortuneGame extends StatelessWidget {
  const FortuneGame({super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // 같은 날에는 늘 같은 결과 (날짜를 씨앗으로)
    final r = math.Random(now.year * 10000 + now.month * 100 + now.day);
    final text = _fortune[r.nextInt(_fortune.length)];
    final color = _luckyColor[r.nextInt(_luckyColor.length)];
    final num = 1 + r.nextInt(45);
    const wd = ['월', '화', '수', '목', '금', '토', '일'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${now.year}년 ${now.month}월 ${now.day}일 (${wd[now.weekday - 1]})', style: T.small),
        const SizedBox(height: 14),
        funBig(text, size: 20),
        const SizedBox(height: 22),
        _row('행운의 색', color),
        _row('행운의 숫자', '$num'),
        const SizedBox(height: 18),
        const Text('재미로 보는 운세예요. 중요한 결정은 꼭 직접 살펴보고 정하세요.', style: T.tiny),
      ]),
    );
  }

  Widget _row(String k, String v) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
        child: Row(children: [
          SizedBox(width: 96, child: Text(k, style: T.small)),
          Text(v, style: T.title),
        ]),
      );
}

// 8. 오늘 어디 갈까? ----------------------------------------------------------
const _places = [
  ['카페', '카페'],
  ['공원 산책', '공원'],
  ['전통시장', '전통시장'],
  ['박물관', '박물관'],
  ['도서관', '도서관'],
  ['영화관', '영화관'],
  ['맛집', '맛집'],
  ['찜질방', '찜질방'],
  ['대중목욕탕', '대중목욕탕'],
  ['전시회', '전시회'],
  ['키즈카페', '키즈카페'],
  ['서점', '서점'],
];

class WhereGame extends StatefulWidget {
  final Complex c;
  const WhereGame({super.key, required this.c});
  @override
  State<WhereGame> createState() => _WhereGameState();
}

class _WhereGameState extends State<WhereGame> {
  final rnd = math.Random();
  late int idx = rnd.nextInt(_places.length);

  void _another() {
    setState(() => idx = (idx + 1 + rnd.nextInt(_places.length - 1)) % _places.length);
  }

  @override
  Widget build(BuildContext context) {
    final p = _places[idx];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('오늘은 이런 곳 어때요?', style: T.small),
        const SizedBox(height: 10),
        funBig(p[0], size: 30),
        const SizedBox(height: 6),
        Text('${widget.c.name} 근처에서 찾아봐요', style: T.small),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: funBtn('지도에서 찾기', () => openUrl('https://map.naver.com/p/search/${Uri.encodeComponent('${widget.c.name} ${p[1]}')}'), strong: true),
        ),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: funBtn('다른 곳 보기', _another)),
      ]),
    );
  }
}
