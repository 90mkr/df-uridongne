// 12-19 수정 지시서 시험 — 같은 고장이 다시 나가지 않게
//  1-4 실거래가: 「4억 100」처럼 「만」이 빠지면 실패, 월세는 보증금·월 이름이 붙어야 함
//  1-5 지하철: 깨진 행선지(「-2」)가 「-2행」으로 나오면 실패
//  1-2 동네 가게: 「***」 이름·같은 가게 두 번·전자담배 편의점이 남으면 실패
import 'package:dongne/features/deals/data.dart' as deals;
import 'package:dongne/features/phonebook/data.dart' as pb;
import 'package:dongne/features/subway/data.dart' as sw;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('1-4 실거래가 금액에 만이 붙는다', () {
    expect(deals.won(40100), '4억 100만');
    expect(deals.won(43000), '4억 3,000만');
    expect(deals.won(30000), '3억');
    expect(deals.won(2000), '2,000만');
    const r = deals.Rent(20261205, 8409, 17, 27000, 11, true);
    expect(deals.rentText(r), '보증금 2억 7,000만 · 월 11만');
    const j = deals.Rent(20261114, 8400, 19, 30000, 0, false);
    expect(deals.rentText(j), '전세 3억');
  });

  test('1-5 깨진 행선지는 쓰지 않는다', () {
    expect(sw.okEnd('-2'), isFalse);
    expect(sw.cleanEnd('-2'), '');
    expect(sw.cleanEnd('압구정행'), '압구정');
    expect(sw.cleanEnd('오금역'), '오금');
  });

  test('1-2 동네 가게 자료 정리', () {
    final l = pb.cleanShops([
      pb.Shop('1', '지에스25현대더 테라스점', ['cvs'], '편의점', '인천광역시 연수구 센트럴로 415', '', 37.41, 126.62),
      pb.Shop('2', '지에스25현대더 테라스점', ['cvs'], '편의점', '인천광역시 연수구 센트럴로 415', '', 37.41, 126.62),
      pb.Shop('3', '***', ['cvs'], '편의점', '인천광역시 연수구 하모니로 158', '', 37.38, 126.64),
      pb.Shop('4', '송도전자담배', ['cvs'], '편의점', '인천광역시 연수구 아트센터대로168번길 100', '', 37.40, 126.62),
      pb.Shop('5', '씨유송도더테라스 후문점', ['cvs'], '편의점', '인천광역시 연수구 센트럴로 415', '', 37.41, 126.62),
    ]);
    expect(l.map((s) => s.id).toList(), ['1', '5']);
  });
}
