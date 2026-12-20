// 12-20 대표님: 달력에 음력·명절·공휴일·주요 이벤트 날 기본 표시
import 'package:dongne/core/kdays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('명절·공휴일 이름', () {
    expect(kdayOf(DateTime(2026, 2, 17))?.name, '설날');
    expect(kdayOf(DateTime(2026, 2, 16))?.name, '설날 연휴');
    expect(kdayOf(DateTime(2026, 9, 25))?.name, '추석');
    expect(kdayOf(DateTime(2026, 5, 24))?.name, '부처님오신날');
    expect(kdayOf(DateTime(2026, 3, 2))?.name, '대체공휴일');
    expect(kdayOf(DateTime(2026, 12, 25))?.holiday, isTrue);
  });

  test('주요 이벤트 날은 쉬는 날이 아님', () {
    final v = kdayOf(DateTime(2026, 2, 14));
    expect(v?.name, '밸런타인데이');
    expect(v?.holiday, isFalse);
    expect(kdayOf(DateTime(2026, 12, 24))?.name, '크리스마스이브');
  });

  test('음력', () {
    expect(lunarText(DateTime(2026, 2, 17)), '1.1');
    expect(lunarText(DateTime(2026, 9, 25)), '8.15');
  });
}
