// ⑤ 말하듯 찾기 (본부 방, 12-19 대표님): 「밤에 여는 약국」「주차」처럼 적으면 그 기능으로 바로.
// AI 없이 기능마다 사람들이 쓸 만한 말을 미리 적어 두고 맞춰 본다 (사용료 0원).
// 홈 위 찾기 칸 · 생활 도구 맨 위에서 연다.
import 'package:flutter/material.dart';

import '../features/bus/go_page.dart' show GoPage;
import '../features/registry.dart';
import 'data.dart';
import 'feature.dart';
import 'home_smart.dart';
import 'icons.dart';
import 'theme.dart';

/// 기능 id → 사람들이 찾을 때 쓸 만한 말 (띄어쓰기 없이 맞춰 봄)
const kFindWords = <String, List<String>>{
  'bus': ['버스', '정류장', '도착', '몇분', '배차', '마을버스', '광역버스', '출근', '퇴근'],
  'subway': ['지하철', '전철', '역', '열차', '막차', '첫차', '호선', '시간표', '노선'],
  'go': ['길찾기', '가는길', '어떻게가', '경로', '환승', '갈아타', '어디가', '목적지'],
  'pharmacy': ['약국', '약', '문연약국', '밤에여는', '야간약국', '주말약국', '휴일약국', '심야'],
  'medical': ['병원', '응급실', '응급', '소아과', '야간진료', '아파', '열나', '다쳤', '119', '의원', '빈병상'],
  'toilet': ['화장실', '공중화장실', '급해', '급할때'],
  'trash': ['쓰레기', '분리수거', '재활용', '음식물', '배출', '버리는날', '종량제', '대형폐기물'],
  'weather': ['날씨', '비', '눈', '우산', '미세먼지', '기온', '춥', '덥', '황사', '자외선'],
  'gas': ['주유소', '기름', '휘발유', '경유', '기름값', '최저가', '셀프주유'],
  'charger': ['충전소', '전기차', '충전기', '급속', '완속', 'ev'],
  'parking': ['주차장', '주차', '공영주차', '주차요금', '주차할곳'],
  'mycar': ['내차', '차댄곳', '주차위치', '어디댔', '지하주차장', '차어디'],
  'traffic': ['교통', '막혀', '정체', '도로', 'cctv', '교통상황', '사고'],
  'phonebook': ['가게', '전화번호', '식당', '세탁소', '편의점', '마트', '다이소', '미용실', '학원', '헬스', '필라테스', '빵집', '꽃집', '철물점', '부동산', '번호'],
  'board': ['게시판', '이웃', '소통', '나눔', '중고', '동네이야기', '단톡', '커뮤니티', '질문'],
  'roulette': ['뭐먹지', '메뉴', '점심', '저녁메뉴', '룰렛', '맛집', '배고파'],
  'events': ['행사', '축제', '이번주말', '주말', '놀거리', '가볼만한'],
  'culture': ['문화', '공연', '전시', '도서관', '강좌', '영화', '박물관', '미술관', '문화누리'],
  'school': ['학교', '급식', '시간표', '학사일정', '방학', '개학', '초등', '중학교', '고등학교'],
  'baby': ['육아', '아기', '아이', '어린이집', '유치원', '놀이터', '수유실', '예방접종', '키즈카페'],
  'pet': ['반려동물', '강아지', '고양이', '동물병원', '애견', '펫', '산책', '미용'],
  'benefit': ['지원금', '혜택', '보조금', '청년', '수당', '복지', '정책', '바우처'],
  'postcode': ['택배', '우편번호', '송장', '배송조회', '우체국', '주소'],
  'lotto': ['로또', '복권', '당첨번호', '당첨', '판매점', '번호생성'],
  'schedule': ['달력', '일정', '약속', '캘린더', '스케줄', '메모'],
  'anniv': ['기념일', '생일', '결혼기념일', '제사', '음력', 'd-day', '디데이'],
  'alarm': ['알람', '모닝콜', '깨워'],
  'timer': ['타이머', '스톱워치', '초시계', '라면'],
  'unit': ['단위', '변환', '평수', '평', '제곱미터', '인치', '근', '파운드'],
  'calc': ['계산기', '계산', '퍼센트'],
  'ruler': ['자', '길이', '센티', 'cm', '재기'],
  'level': ['수평', '수평계', '기울기', '액자'],
  'sound': ['소음', '층간소음', '데시벨', 'db', '시끄러'],
  'checklist': ['체크리스트', '할일', '준비물', '장보기', '목록'],
  'fun': ['재미', '게임', '사다리', '심심', '놀이'],
  'deals': ['실거래가', '집값', '매매', '전세', '월세', '시세', '아파트값'],
};

/// 찾기 칸 아래 예시 (누르면 바로 찾음)
const kFindExamples = ['밤에 여는 약국', '주차', '오늘 분리수거', '단지 앞 버스', '내 차 어디', '지원금', '아이 급식', '층간소음'];

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s·?!.,~]'), '');

/// 기능 id 목록 (잘 맞는 순). [have] = 실제로 있는 기능 id → 이름
List<String> findMatch(String q, Map<String, String> have) {
  final n = _norm(q);
  if (n.isEmpty) return const [];
  final score = <String, int>{};
  for (final e in have.entries) {
    final id = e.key;
    final name = _norm(e.value);
    var s = 0;
    if (name == n) s += 100;
    if (name.contains(n)) s += 40;
    if (n.contains(name) && name.length >= 2) s += 30;
    for (final w0 in kFindWords[id] ?? const <String>[]) {
      final w = _norm(w0);
      if (w.isEmpty) continue;
      if (n == w) {
        s += 60;
      } else if (n.contains(w) && w.length >= 2) {
        s += 20 + w.length; // 긴 말이 맞을수록 위
      } else if (w.contains(n) && n.length >= 2) {
        s += 12;
      } else if (w.length == 1 && n == w) {
        s += 30;
      }
    }
    if (s > 0) score[id] = s;
  }
  final out = score.keys.toList()..sort((a, b) => score[b]!.compareTo(score[a]!));
  return out;
}

/// 지금 앱에 있는 기능 이름표 (길찾기 포함)
Map<String, String> findableNow() => {
      for (final f in features) f.id: f.name,
      if (featureById('bus') != null) 'go': '어디로 가세요? 길찾기',
    };

Future<void> openFound(BuildContext context, String id) async {
  final c = complex.value;
  if (c == null) return;
  if (id == 'go') {
    countUse('go');
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoPage(c: c)));
    return;
  }
  final f = featureById(id);
  if (f != null) openFeature(context, f);
}

class FindPage extends StatefulWidget {
  final String? first;
  const FindPage({super.key, this.first});
  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  late final ctl = TextEditingController(text: widget.first ?? '');
  final focus = FocusNode();

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  void _put(String s) {
    ctl.text = s;
    ctl.selection = TextSelection.collapsed(offset: s.length);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final have = findableNow();
    final hits = findMatch(ctl.text, have);
    final q = ctl.text.trim();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, kPad, 10),
                child: Row(children: [
                  IconButton(
                    tooltip: '뒤로',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: kInk),
                  ),
                  Expanded(
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kBlue)),
                      child: Row(children: [
                        const LineIcon('search', size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: ctl,
                            focusNode: focus,
                            autofocus: widget.first == null,
                            textInputAction: TextInputAction.search,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) {
                              if (hits.isNotEmpty) openFound(context, hits.first);
                            },
                            style: const TextStyle(fontSize: 15, color: kInk),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: '무엇을 찾으세요? 예) 밤에 여는 약국',
                              hintStyle: TextStyle(fontSize: 14, color: kMute),
                            ),
                          ),
                        ),
                        if (q.isNotEmpty)
                          IconButton(
                            tooltip: '지우기',
                            onPressed: () => _put(''),
                            icon: const Icon(Icons.close_rounded, size: 18, color: kMute),
                          ),
                      ]),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 30), children: [
                  if (q.isEmpty) ...[
                    const Text('이렇게 찾아보세요', style: TextStyle(fontSize: 12.5, color: kSub, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 7, runSpacing: 8, children: [
                      for (final e in kFindExamples)
                        InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: () => _put(e),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), border: Border.all(color: kCardLine)),
                            child: Text(e, style: const TextStyle(fontSize: 13, color: kInk)),
                          ),
                        ),
                    ]),
                  ] else if (hits.isEmpty) ...[
                    const SizedBox(height: 30),
                    const Text('딱 맞는 기능을 못 찾았어요', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    const Text('「약국」「주차」「버스」처럼 짧게 적어 보세요.\n아래 「생활 도구」 탭에 모든 기능이 있어요.', textAlign: TextAlign.center, style: T.small),
                  ] else
                    for (final (i, id) in hits.take(8).indexed) _Hit(id: id, name: have[id] ?? id, top: i == 0),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Hit extends StatelessWidget {
  final String id, name;
  final bool top;
  const _Hit({required this.id, required this.name, required this.top});
  @override
  Widget build(BuildContext context) {
    final icon = id == 'go' ? 'goroute' : (featureById(id)?.icon ?? 'pin');
    final line = kTipLines[id] ?? '';
    return InkWell(
      onTap: () => openFound(context, id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
        child: Row(children: [
          LineIcon(icon, size: top ? 36 : 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: top ? 16 : 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              if (line.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.small),
              ],
            ]),
          ),
          if (top)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(30)),
              child: const Text('바로 열기', style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700)),
            )
          else
            const Icon(Icons.chevron_right_rounded, color: kMute),
        ]),
      ),
    );
  }
}

/// 홈·생활 도구 맨 위 찾기 칸 (누르면 찾기 화면)
class FindBar extends StatelessWidget {
  const FindBar({super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FindPage())),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: homeCardBox(),
          child: const Row(children: [
            LineIcon('search', size: 20),
            SizedBox(width: 9),
            Text('무엇을 찾으세요?', style: TextStyle(fontSize: 14, color: kInk, fontWeight: FontWeight.w700)),
            SizedBox(width: 7),
            Expanded(child: Text('예) 밤에 여는 약국', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: kMute))),
          ]),
        ),
      );
}
