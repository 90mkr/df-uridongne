// 12-19 홈 맞춤 시험 — ① 질문 세 개 ② 시간대 맞춤 ⑤ 말하듯 찾기
import 'package:dongne/core/find.dart';
import 'package:dongne/core/home_layout.dart';
import 'package:dongne/core/home_smart.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('① 버스·지하철로 다니면 버스가 맨 앞, 차 칸은 꺼짐', () {
    final p = homeFitPlan(const HomeFit(move: 'bus', kid: 'none', pet: false));
    expect(p.first.first, 'f:bus');
    expect(p.hide, containsAll(['m:gas', 'm:mycar', 'm:parking', 'm:school', 'm:pet']));
  });

  test('① 자가용 + 학교 다니는 아이 + 반려동물', () {
    final p = homeFitPlan(const HomeFit(move: 'car', kid: 'student', pet: true));
    expect(p.first.take(3), ['m:mycar', 'm:gas', 'm:parking']);
    expect(p.on, containsAll(['m:school', 'm:pet']));
    expect(p.hide.contains('m:gas'), isFalse);
    expect(p.hide.contains('m:school'), isFalse);
  });

  test('① 전기차면 주유소 대신 충전소', () {
    final p = homeFitPlan(const HomeFit(move: 'ev', kid: 'little', pet: false));
    expect(p.first, contains('m:charger'));
    expect(p.hide, contains('m:gas'));
    expect(p.first, contains('i:baby'));
  });

  const vis = ['m:schedule', 'f:roulette', 'f:subway', 'f:bus', 'm:pharmacy', 'm:events'];

  test('② 평일 아침 8시엔 버스가 맨 위로', () {
    final r = situationalLift(DateTime(2026, 12, 21, 8), vis); // 월요일
    expect(r?.id, 'f:bus');
  });

  test('② 지하철을 더 쓰면 지하철이 먼저', () {
    final r = situationalLift(DateTime(2026, 12, 21, 18), vis, busFirst: false);
    expect(r?.id, 'f:subway');
  });

  test('② 점심엔 뭐 먹지, 밤엔 약국, 주말 낮엔 약국(빈 행사 카드는 안 올림)', () {
    expect(situationalLift(DateTime(2026, 12, 22, 12), vis)?.id, 'f:roulette');
    expect(situationalLift(DateTime(2026, 12, 22, 23), vis)?.id, 'm:pharmacy');
    expect(situationalLift(DateTime(2026, 12, 19, 14), vis)?.id, 'm:pharmacy'); // 토요일
  });

  test('② 이미 맨 위면 건드리지 않음 · 낮엔 그대로', () {
    expect(situationalLift(DateTime(2026, 12, 21, 8), ['f:bus', 'm:gas']), isNull);
    expect(situationalLift(DateTime(2026, 12, 22, 15), vis), isNull);
  });

  const have = {
    'pharmacy': '지금 문 연 약국',
    'medical': '의료·안전',
    'parking': '주차 어디 하지',
    'mycar': '내 차 어디 댔지',
    'trash': '쓰레기·분리수거',
    'sound': '소음 측정기',
    'school': '학교 생활',
    'go': '어디로 가세요? 길찾기',
  };

  test('⑤ 말하듯 찾기', () {
    expect(findMatch('밤에 여는 약국', have).first, 'pharmacy');
    expect(findMatch('주차', have), containsAll(['parking', 'mycar']));
    expect(findMatch('내 차 어디', have).first, 'mycar');
    expect(findMatch('오늘 분리수거', have).first, 'trash');
    expect(findMatch('층간소음', have).first, 'sound');
    expect(findMatch('아이 급식', have).first, 'school');
    expect(findMatch('강남역 가는 길', have).first, 'go');
    expect(findMatch('', have), isEmpty);
  });
}
