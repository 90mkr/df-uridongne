// 12-25 대표님 「어렵게 신청했는데 안 나오면 열받잖아」 — 승인해 올린 가게가 말없이 빠지면 실패
//  광주 수내과: 주소를 「하남주공후문」으로 적어 자리를 못 찾고 목록에서 빠졌다
//  원주 솔잎: 공공 자료에 이미 있는 가게를 올려 두 번 나왔다
import 'package:dongne/core/data.dart';
import 'package:dongne/features/phonebook/data.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

const at = Complex(id: 't', name: '하남주공1차아파트', addr: '광주 광산구 월곡산정로 12', areaId: 'k12330', lat: 35.1655, lng: 126.8035);
Map place(String id, String n, String tel, double y, double x) => {'id': id, 'place_name': n, 'phone': tel, 'road_address_name': '도로명 1', 'address_name': '지번 1', 'y': '$y', 'x': '$x'};

pb.KkFind fake(Map<String, List<Map>> ans) => (kind, q, {pages = 3}) async => ans['$kind:${q['query']}'] ?? const [];

void main() {
  final su = {'add': true, 'n': '수내과', 'cat': 'hosp', 'a': '하남주공후문', 't': '0629627582', 'kid': ''};

  test('주소를 못 찾으면 가게 이름으로 찾아 보여 준다', () async {
    final s = await pb.placeAdded('n_1', su, at, fake({'keyword:수내과': [place('9', '한수내과', '', 35.166, 126.804), place('26622964', '수내과의원', '', 35.1645, 126.8050)]}));
    expect(s, isNotNull);
    expect(s!.id, '26622964');
    expect(s.addr, '도로명 1');
    expect(s.tel, '0629627582');
  });

  test('이름이 달라도 전화번호가 같으면 그 가게', () {
    final p = pb.pickPlace([place('1', '수내과의원', '062-111-2222', 0, 0), place('2', '박수내과', '062-962-7582', 0, 0)], '수내과', '0629627582');
    expect(p!['id'], '2');
  });

  test('지도에 없는 가게는 적어 준 곳 둘레에라도 나온다', () async {
    final s = await pb.placeAdded('n_1', su, at, fake({'keyword:하남주공': [place('7', '하남주공1차아파트', '', 35.1656, 126.8036)]}));
    expect(s, isNotNull);
    expect(s!.id, 'n_1');
    expect(s.addr, '하남주공후문');
  });

  test('다른 동네(5km 밖) 가게는 섞이지 않는다', () async {
    final m = {...su, 'a': '광주 어딘가 1'};
    final s = await pb.placeAdded('n_1', m, at, fake({'address:광주 어딘가 1': [{'y': '35.25', 'x': '126.80'}], 'keyword:수내과': [place('8', '수내과의원', '', 35.1645, 126.8050)]}));
    expect(s, isNull);
  });

  test('이미 있는 가게·두 번 신청한 가게는 한 번만, 전화는 얹는다', () {
    final base = [pb.Shop('MA1', '솔잎', ['cafe'], '카페', '원주 덕성길 83', '', 37.353495, 128.01343)];
    final l = pb.mergeAdded(base, [
      pb.Shop('1672656725', '솔잎', ['cafe'], '카페', '원주 덕성길 83', '033-1', 37.3535, 128.0134),
      pb.Shop('26622964', '수내과', ['hosp'], '병원', '', '', 35.1, 126.8),
      pb.Shop('26622964', '수내과', ['hosp'], '병원', '', '062-1', 35.1, 126.8),
    ]);
    expect(l.map((s) => s.id).toList(), ['MA1', '26622964']);
    expect(l.first.phone, '033-1');
    expect(l.last.phone, '062-1');
  });
}
