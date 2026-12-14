// 휴대폰 저장(12-14) 파일 이름: 같은 주소는 늘 같은 이름, 다른 주소는 다른 이름 (어긋나면 저장한 자료를 못 찾거나 남의 자료를 씀)
import 'package:flutter_test/flutter_test.dart';
import 'package:dongne/core/data.dart';

void main() {
  test('같은 주소는 같은 파일 이름', () {
    const u = 'https://raw.githubusercontent.com/90mkr/df-uridongne/store/a1.json';
    expect(jcacheKey(u), jcacheKey(u));
    expect(jcacheKey(u).length, 16);
  });
  test('다른 주소는 다른 파일 이름', () {
    final names = {
      for (var i = 0; i < 2000; i++) jcacheKey('https://raw.githubusercontent.com/90mkr/df-uridongne/main/web/data/bus/grid/${i}_$i.json'),
    };
    expect(names.length, 2000);
  });
  test('보관 기간', () {
    expect(kKeepDay < kKeepWeek && kKeepWeek < kKeepMonth, isTrue);
  });
}
