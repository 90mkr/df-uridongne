// 동네 전화번호부 — 자료 (이 폴더는 전화번호부 담당 방만 고침)
// 업체: web/data/<동네>.json (collector/collect.py 가 카카오에서 모음)
// 콕플 맛집: 같은 동네 id 의 콕플 자료를 붙여 「콕플 맛집」 표시·구글 별점·영업시간을 보여 줌
// 이웃 추천: 파이어베이스 dn_recs (가게마다 한 사람 한 표 + 추천 스티커 최대 3개)
// 사장님 직접 관리: 파이어베이스 dn_owned (관리자가 사장님 확인 후 켬)
// 근처 주차장: 주차장 기능이 모아 둔 web/data/parking/t/<칸>.json 을 읽기만 함 (자료 모양은 주차장 방과 약속)
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/kk.dart';

class Cat {
  final String id, name, desc;
  const Cat(this.id, this.name, this.desc);
}

// 업종 (아이콘 이름 = id). 앞의 8개가 단지 홈 카드에 나온다.
// 12-07 대표님 순서: 병원·약국·음식점·세탁소·미용실·학원·철물·설비·반찬·떡집 (나머지는 「더 보기」)
// 12-10 편의점을 마트에서 떼어 음식점 다음에 둠 (반찬·떡집은 「더 보기」 첫 칸으로)
const kCats = [
  Cat('hosp', '병원', '의원·치과·한의원'),
  Cat('pharm', '약국', '약국'),
  Cat('food', '음식점', '밥집·분식·배달'),
  Cat('cvs', '편의점', 'GS25·CU·세븐일레븐 등'), // 12-10 대표님: 자주 찾는 곳이라 따로
  Cat('laundry', '세탁소', '세탁·빨래방'),
  Cat('hair', '미용실', '미용실·헤어'),
  Cat('acad', '학원', '학원·교습소'),
  Cat('hardware', '철물·설비', '철물·인테리어·설비'),
  Cat('ricecake', '반찬·떡집', '반찬가게·떡집'),
  Cat('gym', '헬스·운동', '헬스·필라테스·요가·댄스·복싱·주짓수'), // 12-10 대표님: 헬스&운동 묶음
  Cat('repair', '수선·열쇠', '옷 수선·열쇠·구두'),
  Cat('kids', '어린이집', '어린이집·유치원'),
  Cat('flower', '꽃집', '꽃·화원'),
  Cat('cafe', '카페', '커피·디저트'),
  Cat('mart', '마트·슈퍼', '장보기·정육·과일'),
  Cat('daiso', '다이소', '생활용품·잡화'), // 12-10 대표님: 따로
  Cat('olive', '올리브영', '화장품·건강용품'), // 12-10 대표님: 따로
  Cat('stationery', '문구점', '문구·팬시·학용품'), // 12-10 대표님: 따로
  Cat('bank', '은행', '은행·금융'),
  Cat('car', '자동차', '세차·정비'),
  Cat('pet', '반려동물', '동물병원·애견미용'),
  Cat('public', '공공기관', '주민센터·우체국'),
  Cat('realty', '부동산', '공인중개사'),
];

// 자동차 업종에서 뺄 주유소·충전소 (주유소는 주유소 화면에 가격과 함께 있음, 대표님 11-24)
final _fuel = RegExp(r'주유|충전|S-?OIL|칼텍스|오일뱅크|LPG|에쓰오일|현대오일|알뜰', caseSensitive: false);
bool isFuel(Shop s) => _fuel.hasMatch('${s.sub} ${s.name}');

// 업종 고르기 (자동차는 주유·충전 빼고)
List<Shop> shopsInCat(List<Shop> all, String cat) => [
      for (final s in all)
        if (s.cats.contains(cat) && !(cat == 'car' && isFuel(s))) s
    ];

Cat catOf(String id) => kCats.firstWhere((c) => c.id == id, orElse: () => kCats.first);

class Kok {
  final double grate;
  final int greviews;
  final int yt;
  final String thumb, ch; // 유튜브 영상 사진 · 채널 이름 (첫 영상)
  const Kok(this.grate, this.greviews, this.yt, {this.thumb = '', this.ch = ''});
}

// 영업 상태
enum Open { open, closing, closed, unknown }

class Shop {
  final String id, name, sub, addr, tel;
  final List<String> cats;
  final double lat, lng;
  Kok? kok;
  List<List<int>> hours = const []; // [여는 요일, 여는 시각(HHMM), 닫는 요일, 닫는 시각] — 요일 0=일요일
  bool owned = false; // 사장님 직접 관리
  String photo = ''; // 대표 사진 주소 (사장님 등록 때)
  // 번호가 없을 때 그 자리에서 카카오로 찾은 번호·장소 번호 — 화면에만 쓰고 저장하지 않음 (카카오 정책)
  String liveTel = '', kakaoId = '';
  bool liveTried = false;
  Shop(this.id, this.name, this.cats, this.sub, this.addr, this.tel, this.lat, this.lng);
  LatLng get pos => LatLng(lat, lng);
  String get phone => tel.isNotEmpty ? tel : liveTel;
  String get kakaoUrl => kakaoId.isNotEmpty
      ? 'https://place.map.kakao.com/$kakaoId'
      : RegExp(r'^\d+$').hasMatch(id)
          ? 'https://place.map.kakao.com/$id'
          : 'https://map.kakao.com/link/search/${Uri.encodeComponent(name)}';

  // 지금 영업 중인지 (영업시간 자료가 있을 때만)
  Open openAt(DateTime now) {
    if (hours.isEmpty) return Open.unknown;
    final w = now.weekday % 7; // 0=일
    final t = w * 2400 + now.hour * 100 + now.minute;
    for (final h in hours) {
      if (h.length < 4) continue;
      final a = h[0] * 2400 + h[1];
      var b = h[2] * 2400 + h[3];
      if (b <= a) b += 7 * 2400; // 일요일 밤 → 월요일 새벽
      for (final tt in [t, t + 7 * 2400]) {
        if (tt >= a && tt < b) {
          // 30분 안에 닫으면 「곧 마감」
          final left = _minutes(b) - _minutes(tt);
          return left <= 30 ? Open.closing : Open.open;
        }
      }
    }
    return Open.closed;
  }

  static int _minutes(int v) => (v ~/ 2400) * 1440 + ((v % 2400) ~/ 100) * 60 + v % 100;
}

final Map<String, List<Shop>> _cache = {};

// 예전 자료는 편의점·다이소·올리브영·문구점이 「mart」에 섞여 있거나 빠져 있음 → 업종 소분류가 편의점이면 「cvs」로 (12-10)
List<String> _cats(Map s) {
  final cs = [for (final c in (s['c'] as List? ?? const [])) '$c'];
  if ('${s['s'] ?? ''}'.contains('편의점')) {
    cs.remove('mart');
    if (!cs.contains('cvs')) cs.insert(0, 'cvs');
  }
  // 다이소·올리브영·문구점은 가게 이름·업종으로 골라 따로 (12-10)
  final n = '${s['n'] ?? ''}', sub = '${s['s'] ?? ''}';
  String? own;
  if (n.contains('다이소')) {
    own = 'daiso';
  } else if (n.contains('올리브영')) {
    own = 'olive';
  } else if (sub.contains('문구') || n.contains('문구') || n.contains('문방구')) {
    own = 'stationery';
  }
  // 헬스·운동: 학원으로 잡힌 필라테스·요가·댄스·복싱·주짓수도 이 칸으로 (12-10)
  if (own == null && RegExp(r'헬스|피트니스|필라테스|요가|댄스|무용|발레|복싱|권투|주짓수|격투').hasMatch('$n $sub')) {
    if (cs.remove('acad') || cs.isEmpty) own = 'gym';
  }
  if (own != null) {
    cs.remove('mart');
    if (!cs.contains(own)) cs.insert(0, own);
  }
  return cs;
}
final Map<String, List<Shop>> _kokTops = {};
final Map<String, String> _updated = {};

String updatedOf(String areaId) => _updated[areaId] ?? '';
List<Shop> kokTops(String areaId) => _kokTops[areaId] ?? const [];

// 준비된 동네가 아닌 단지(전국): 카카오에서 그 자리 둘레를 바로 불러온다 (다리가 7일 묶어 둠)
// 분야 → 카카오 분류 코드(c) 또는 검색어(k) + 이름·분류에 꼭 들어갈 말 — collector/collect.py 의 CATS 와 같게
const _liveRules = <String, List<(String, String, List<String>)>>{
  'food': [('c', 'FD6', [])],
  'cafe': [('c', 'CE7', [])],
  'mart': [('c', 'MT1', [])],
  'cvs': [('c', 'CS2', [])],
  'hosp': [('c', 'HP8', [])],
  'pharm': [('c', 'PM9', [])],
  'kids': [('c', 'PS3', [])],
  'acad': [('c', 'AC5', [])],
  'laundry': [('k', '세탁소', ['세탁', '크리닝', '클리닝']), ('k', '빨래방', ['빨래', '세탁', '코인'])],
  'ricecake': [('k', '떡집', ['떡']), ('k', '반찬가게', ['반찬'])],
  'hair': [('k', '미용실', ['미용', '헤어', 'hair', 'Hair', 'HAIR'])],
  'flower': [('k', '꽃집', ['꽃', '플라워', 'flower', 'Flower'])],
  'repair': [('k', '옷수선', ['수선']), ('k', '열쇠', ['열쇠', '키']), ('k', '구두수선', ['구두', '수선'])],
  'hardware': [('k', '철물점', ['철물', '공구']), ('k', '인테리어', ['인테리어', '도배', '설비'])],
  'realty': [('c', 'AG2', [])],
  'bank': [('c', 'BK9', [])],
  'car': [('k', '세차장', ['세차']), ('k', '카센터', ['카센터', '정비', '자동차'])],
  'pet': [('k', '동물병원', ['동물', '펫', '애견', '애완']), ('k', '애견미용', ['애견', '펫', '강아지', '도그'])],
  'public': [('c', 'PO3', [])],
  'daiso': [('k', '다이소', ['다이소'])],
  'olive': [('k', '올리브영', ['올리브영'])],
  'stationery': [('k', '문구점', ['문구', '문방구', '팬시', '알파'])],
  'gym': [
    ('k', '헬스장', ['헬스', '피트니스', '휘트니스', 'GYM', 'Gym', 'gym', 'PT']),
    ('k', '필라테스', ['필라테스', 'pilates', 'Pilates', 'PILATES']),
    ('k', '요가', ['요가', 'yoga', 'Yoga', 'YOGA']),
    ('k', '댄스학원', ['댄스', '무용', 'dance', 'Dance', 'DANCE', '발레']),
    ('k', '복싱', ['복싱', '권투', '킥복싱', 'boxing', 'Boxing', 'BOXING']),
    ('k', '주짓수', ['주짓수', 'jiu', 'Jiu', 'JIU', 'MMA', '격투']),
  ],
};

Future<List<Shop>> _liveShops(Complex c) async {
  final key = 'live_${c.id}';
  final have = _cache[key];
  if (have != null) return have;
  final shops = <String, Shop>{};
  final at = {'x': '${c.lng}', 'y': '${c.lat}', 'radius': '2000', 'sort': 'distance'};
  await Future.wait([
    for (final e in _liveRules.entries)
      for (final r in e.value)
        (r.$1 == 'c' ? kkAll('category', {...at, 'category_group_code': r.$2}) : kkAll('keyword', {...at, 'radius': _alwaysLive[e.key] ?? '2000', 'query': r.$2})).then((docs) {
          for (final d in docs) {
            final name = '${d['place_name'] ?? ''}'.trim();
            final cname = '${d['category_name'] ?? ''}';
            if (r.$3.isNotEmpty && !r.$3.any((w) => name.contains(w) || cname.contains(w))) continue;
            final id = '${d['id'] ?? ''}';
            final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
            if (id.isEmpty || lat == null || lng == null) continue;
            final old = shops[id];
            if (old != null) {
              if (!old.cats.contains(e.key)) old.cats.add(e.key);
              continue;
            }
            final road = '${d['road_address_name'] ?? ''}';
            shops[id] = Shop(id, name, [e.key], cname.split('>').last.trim(), road.isNotEmpty ? road : '${d['address_name'] ?? ''}', '${d['phone'] ?? ''}'.trim(), lat, lng);
          }
        }),
  ]);
  final list = shops.values.toList();
  mergeAdded(list, await _addedShops(c.areaId, c) ?? const []); // 12-25: 동네 번호가 있으면 그 동네 신청으로 (예전엔 늘 빈 번호로 찾아 안 나왔음)
  if (list.isNotEmpty) _cache[key] = list;
  return list;
}

// 전화번호가 없는 가게: 누르는 순간 카카오에서 그 가게를 찾아 번호를 화면에만 보여 준다 (저장·묶어 두기 없음)
Future<String> livePhone(Shop s) async {
  if (s.phone.isNotEmpty || s.liveTried) return s.phone;
  s.liveTried = true;
  String norm(String t) => t.replaceAll(RegExp(r'[\s()·\-]'), '').toLowerCase();
  final n = norm(s.name.split(' ').first);
  final docs = await kkAll('keyword', {'query': s.name, 'x': '${s.lng}', 'y': '${s.lat}', 'radius': '300', 'sort': 'distance'}, pages: 1);
  for (final d in docs) {
    final pn = norm('${d['place_name'] ?? ''}');
    if (pn.isEmpty || n.isEmpty || !(pn.contains(n) || n.contains(pn))) continue;
    s.kakaoId = '${d['id'] ?? ''}';
    s.liveTel = '${d['phone'] ?? ''}'.trim();
    if (s.liveTel.isNotEmpty) break;
  }
  return s.phone;
}

// 12-15 대표님(양산 덕계): 모아 둔 동네 자료가 시·군 가운데 쪽만 덮어 넓은 시의 끝 동네(덕계·웅상 등)는 비어 있음
//   → 투썸이 200m 앞에 있는데 9.6km 밖 가게만 나옴. 그 자리 1.5km 안에 모아 둔 가게가 적으면 그 자리 둘레를 바로 불러 합침
//   (동네 묶음 자료는 건드리지 않고 이 자리에만)
Future<List<Shop>> _coverGap(List<Shop> list, Complex? at) async {
  if (at == null) return list;
  var near = 0;
  for (final s in list) {
    if (meters(at.pos, LatLng(s.lat, s.lng)) < 1500 && ++near >= 30) return list;
  }
  final live = await _liveShops(at);
  if (live.isEmpty) return list;
  final ids = {for (final s in list) s.id};
  return [...list, ...live.where((s) => !ids.contains(s.id))];
}

// 12-19 수정 지시서 1-2: 공공(소상공인) 자료 정리
//  - 이름이 「***」로 가려진 가게는 뺌 (전화·찾기가 안 됨)
//  - 같은 이름·같은 주소로 두 번 들어온 가게는 한 번만 (「지에스25현대더 테라스점」 2번)
//  - 전자담배 가게가 편의점으로 들어온 것은 편의점에서 뺌
List<Shop> cleanShops(List<Shop> all) {
  String key(Shop s) => '${s.name.replaceAll(RegExp(r'\s'), '')}|${s.addr.replaceAll(RegExp(r'\s'), '')}';
  final seen = <String, Shop>{};
  final out = <Shop>[];
  for (final s in all) {
    if (s.name.trim().isEmpty || s.name.contains('***')) continue;
    if (s.cats.contains('cvs') && RegExp(r'담배|베이프|vape', caseSensitive: false).hasMatch(s.name)) {
      s.cats.remove('cvs');
      if (s.cats.isEmpty) continue;
    }
    final k = key(s);
    final old = seen[k];
    if (old != null) {
      for (final c in s.cats) {
        if (!old.cats.contains(c)) old.cats.add(c);
      }
      continue;
    }
    seen[k] = s;
    out.add(s);
  }
  return out;
}

// at: 이 단지(또는 「지금 내 위치」) 둘레 — 모아 둔 동네 자료가 없으면 그 자리에서 바로 부른다 (대표님 11-29 신사동: 집 둘레로 불러 아무것도 안 나오던 것)
Future<List<Shop>> shopsOf(String areaId, {Complex? at}) async {
  if (areaId.isEmpty) {
    final c = at ?? complex.value;
    return c == null ? const [] : _liveShops(c);
  }
  final have = _cache[areaId];
  if (have != null) return have.isEmpty && at != null ? _liveShops(at) : _withPublic(await _coverGap(await _withAdded(have, areaId, at), at), at);
  final r = await Future.wait([getJsonKept('$storeBase$areaId.json', kKeepDay), getJsonKept('$kKokpleDataUrl$areaId.json', kKeepDay)]);
  final j = r[0] is Map ? r[0] as Map : const {};
  final list = cleanShops(<Shop>[
    for (final s in (j['shops'] as List? ?? const []))
      if (s is Map && s['y'] != null && s['x'] != null)
        Shop('${s['id']}', '${s['n'] ?? ''}', _cats(s), '${s['s'] ?? ''}', '${s['a'] ?? ''}', '${s['t'] ?? ''}',
            (s['y'] as num).toDouble(), (s['x'] as num).toDouble())
  ]);
  _updated[areaId] = '${j['updated'] ?? ''}';
  // 동네 목록에는 있지만 아직 가게를 안 모은 곳(서울 등) → 그 자리 둘레를 바로 부른다
  if (list.isEmpty && at != null) return _liveShops(at);
  final byId = {for (final s in list) s.id: s};
  final tops = <Shop>[];
  final k = r[1] is Map ? r[1] as Map : const {};
  for (final p in (k['places'] as List? ?? const [])) {
    if (p is! Map) continue;
    final id = '${p['id']}';
    final vids = p['vids'] is List ? p['vids'] as List : const [];
    final v0 = vids.isNotEmpty && vids.first is Map ? vids.first as Map : const {};
    final kok = Kok((p['grate'] as num?)?.toDouble() ?? 0, (p['greviews'] as num?)?.toInt() ?? 0, vids.length,
        thumb: v0['id'] == null ? '' : 'https://i.ytimg.com/vi/${v0['id']}/mqdefault.jpg', ch: '${v0['ch'] ?? ''}');
    var s = byId[id] ?? _sameShop(list, p);
    if (s == null) {
      final lat = (p['lat'] as num?)?.toDouble(), lng = (p['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      s = Shop(id, '${p['name'] ?? ''}', [p['kind'] == 'cafe' ? 'cafe' : 'food'], '${p['cat'] ?? ''}', '${p['addr'] ?? ''}', '${p['tel'] ?? ''}', lat, lng);
      list.add(s);
      byId[id] = s;
    }
    s.kok = kok;
    final h = p['hours'];
    if (h is List) {
      s.hours = [
        for (final x in h)
          if (x is List && x.length >= 4) [for (final v in x.take(4)) (v as num).toInt()]
      ];
    }
    tops.add(s);
  }
  double score(Shop s) => s.kok!.grate * math.log(s.kok!.greviews + 2);
  tops.sort((a, b) => score(b).compareTo(score(a)));
  _kokTops[areaId] = tops;
  // 관리자가 올린 가게 (이웃 알림·사장님 등록, 12-07)
  _cache[areaId] = list;
  // 사장님 직접 관리 표시 (있으면)
  _loadOwned(areaId, byId);
  return _withPublic(await _coverGap(await _withAdded(list, areaId, at), at), at);
}

// 전국 자료(소상공인 상가정보)에는 주민센터·구청·우체국 같은 공공기관이 없다 → 그 자리 둘레 공공기관만 카카오에서 바로 붙임 (대표님 11-29 신사동 주민센터)
final Map<String, List<Shop>> _pubLive = {};
const _alwaysLive = {'daiso': '5000', 'olive': '5000', 'stationery': '3000', 'gym': '3000'}; // 업종 → 찾는 반경(m)

bool _dupOf(List<Shop> list, String cat, String name, double lat, double lng) {
  String head(String t) => t.replaceAll(RegExp(r'\s'), '').replaceAll('아성', '');
  final h = head(name);
  for (final s in list) {
    if (!s.cats.contains(cat)) continue;
    final dy = (s.lat - lat) * 111000, dx = (s.lng - lng) * 88000;
    if (dx * dx + dy * dy > 3600) continue;
    final sh = head(s.name);
    if (sh.isEmpty || h.isEmpty) continue;
    final a = sh.substring(0, math.min(3, sh.length)), b = h.substring(0, math.min(3, h.length));
    if (a == b || sh.contains(b) || h.contains(a)) return true;
  }
  return false;
}
Future<List<Shop>> _withPublic(List<Shop> list, Complex? at) async {
  // 공공데이터(소상공인)에 아예 없는 분야(주민센터·은행 등)는 그 자리 둘레를 카카오에서 바로 채운다 (대표님 11-30 「은행이 안 나와」)
  if (at == null) return list;
  final have = <String>{for (final s in list) ...s.cats};
  // 공공 자료에 몇 곳만 잡히는 체인·운동 업종은 늘 카카오로 채워 합친다 (12-10 대표님 「송도에 다이소 여러 개 안 나와」 — 소상공인 자료엔 연수구 다이소가 2곳뿐)
  final miss = [for (final k in _liveRules.keys) if (!have.contains(k) || _alwaysLive.containsKey(k)) k];
  if (miss.isEmpty) return list;
  final key = 'fill_${at.id}_${miss.join(',')}';
  var add = _pubLive[key];
  if (add == null) {
    final seen = <String>{for (final s in list) s.id};
    final byId = <String, Shop>{};
    final base = {'x': '${at.lng}', 'y': '${at.lat}', 'sort': 'distance'};
    await Future.wait([
      for (final k in miss)
        for (final r in _liveRules[k]!)
          (r.$1 == 'c'
                  ? kkAll('category', {...base, 'radius': k == 'public' ? '3000' : '2000', 'category_group_code': r.$2})
                  : kkAll('keyword', {...base, 'radius': _alwaysLive[k] ?? '2000', 'query': r.$2}))
              .then((docs) {
            for (final d in docs) {
              final name = '${d['place_name'] ?? ''}'.trim();
              final cname = '${d['category_name'] ?? ''}';
              if (r.$3.isNotEmpty && !r.$3.any((w) => name.contains(w) || cname.contains(w))) continue;
              final id = '${d['id'] ?? ''}';
              final lat = double.tryParse('${d['y']}'), lng = double.tryParse('${d['x']}');
              if (id.isEmpty || lat == null || lng == null || seen.contains(id)) continue;
              // 공공 자료에 이미 있는 같은 가게(60m 안·이름 첫 낱말 같음)는 겹치지 않게
              if (_alwaysLive.containsKey(k) && _dupOf(list, k, name, lat, lng)) continue;
              final old = byId[id];
              if (old != null) {
                if (!old.cats.contains(k)) old.cats.add(k);
                continue;
              }
              final road = '${d['road_address_name'] ?? ''}';
              byId[id] = Shop(id, name, [k], cname.split('>').last.trim(), road.isNotEmpty ? road : '${d['address_name'] ?? ''}', '${d['phone'] ?? ''}'.trim(), lat, lng);
            }
          }),
    ]);
    add = byId.values.toList();
    if (add.isNotEmpty) _pubLive[key] = add;
  }
  return add.isEmpty ? list : [...list, ...add];
}

// 콕플 맛집(카카오 번호)과 공공데이터 가게(다른 번호)를 이름·거리로 이어 붙이기
Shop? _sameShop(List<Shop> list, Map p) {
  final lat = (p['lat'] as num?)?.toDouble(), lng = (p['lng'] as num?)?.toDouble();
  if (lat == null || lng == null) return null;
  String norm(String t) => t.replaceAll(RegExp(r'[\s()·\-]'), '').toLowerCase();
  final n = norm('${p['name'] ?? ''}'.split(' ').first);
  if (n.length < 2) return null;
  final at = LatLng(lat, lng);
  for (final s in list) {
    if ((s.lat - lat).abs() > 0.001 || (s.lng - lng).abs() > 0.0012) continue;
    final sn = norm(s.name);
    if ((sn.contains(n) || n.contains(norm(s.name.split(' ').first))) && meters(at, s.pos) < 80) return s;
  }
  return null;
}

Future<void> _loadOwned(String areaId, Map<String, Shop> byId) async {
  if (!await fbReady()) return;
  try {
    final q = await db.collection('dn_owned').where('area', isEqualTo: areaId).limit(500).get();
    for (final d in q.docs) {
      final s = byId[d.id];
      if (s == null) continue;
      s.owned = true;
      final ph = d.data()['photo'];
      if (ph is String) s.photo = ph;
    }
    recTick.value++;
  } catch (_) {}
}

// ---------------- 관리자가 올린 가게 (12-07 대표님: 없는 가게 알려 주기·사장님 등록) ----------------
// 파이어베이스 dn_owned 의 add:true 문서 (문서 이름 n_<신청번호>) — n 이름 · cat 업종 · a 주소 · t 전화 · kid 카카오 장소 번호 · h 영업시간 · x 소개
// 자리(좌표)는 저장하지 않는다 (카카오 정책): kid 가 있으면 이름으로 둘레를 찾아 같은 번호를, 없으면 주소로 — 화면에 쓸 때만 그 자리에서 부름
// 기준(집·지금 위치)마다 5km 안이 다르므로 자리별로 한 번씩만 찾아 둠 (못 받아 오면 null → 다음에 다시)
final Map<String, List<Shop>> _addedAt = {};
Future<List<Shop>> _withAdded(List<Shop> list, String areaId, Complex? at) async {
  final c = at ?? complex.value;
  final key = '$areaId@${c?.lat.toStringAsFixed(3)},${c?.lng.toStringAsFixed(3)}';
  var add = _addedAt[key];
  if (add == null) {
    add = await _addedShops(areaId, c);
    if (add != null) _addedAt[key] = add;
  }
  return add == null || add.isEmpty ? list : mergeAdded([...list], add);
}

Future<List<Shop>?> _addedShops(String areaId, Complex? at) async {
  if (!await fbReady()) return null;
  try {
    final q = await db.collection('dn_owned').where('area', isEqualTo: areaId).limit(500).get();
    final docs = [for (final d in q.docs) if (d.data()['add'] == true) d];
    if (docs.isEmpty) return const [];
    final out = <Shop>[];
    await Future.wait([
      for (final d in docs)
        () async {
          // 한 가게를 찾다 탈이 나도 다른 가게까지 빠지지 않게 따로 감쌈
          try {
            final s = await placeAdded(d.id, d.data(), at, kkAll);
            if (s != null) out.add(s);
          } catch (_) {}
        }(),
    ]);
    // 같은 가게를 여러 이웃이 알려 주면 한 번만
    final uniq = <Shop>[];
    for (final s in out) {
      if (!_foldAdded(uniq, s)) uniq.add(s);
    }
    return uniq;
  } catch (_) {
    return null;
  }
}

typedef KkFind = Future<List<Map>> Function(String kind, Map<String, String> q, {int pages});

String _plain(String t) => t.replaceAll(RegExp(r'[\s()·\-]'), '').toLowerCase();
String _digits(String t) => t.replaceAll(RegExp(r'[^0-9]'), '');

/// 카카오에서 찾은 곳 중 이웃이 적은 그 가게 고르기 — 전화가 같으면 바로 그곳, 아니면 이름이 같거나 「의원·점」 같은 꼬리만 붙은 곳 (가까운 순)
Map? pickPlace(List<Map> found, String name, String tel) {
  final t = _digits(tel), n = _plain(name);
  if (t.length >= 8) {
    for (final x in found) {
      if (_digits('${x['phone'] ?? ''}') == t) return x;
    }
  }
  if (n.length < 2) return null;
  for (final x in found) {
    if (_plain('${x['place_name'] ?? ''}') == n) return x;
  }
  for (final x in found) {
    if (_plain('${x['place_name'] ?? ''}').startsWith(n)) return x;
  }
  return null;
}

/// 올린 가게 한 곳의 자리 찾기: ① 카카오 장소 번호 ② 주소 ③ 가게 이름·전화 ④ 적어 준 말(「하남주공후문」) 둘레
/// 12-25 대표님 「승인한 가게가 안 나오면 열받잖아」 — 주소를 「하남주공후문」처럼 적으면 자리를 못 찾아 말없이 빠졌다 (광주 수내과)
Future<Shop?> placeAdded(String docId, Map m, Complex? at, KkFind find) async {
  final name = '${m['n'] ?? ''}'.trim(), addr = '${m['a'] ?? ''}'.trim(), kid = '${m['kid'] ?? ''}';
  if (name.isEmpty) return null;
  double? lat, lng;
  String road = addr, tel = '${m['t'] ?? ''}'.trim(), id = kid.isNotEmpty ? kid : docId;
  bool near(double? la, double? ln) => la != null && ln != null && (at == null || meters(at.pos, LatLng(la, ln)) <= 5000);
  void take(Map x) {
    lat = double.tryParse('${x['y']}');
    lng = double.tryParse('${x['x']}');
  }

  String roadOf(Map x) => '${x['road_address_name'] ?? ''}'.isNotEmpty ? '${x['road_address_name']}' : '${x['address_name'] ?? ''}';
  if (kid.isNotEmpty && at != null) {
    final r = await find('keyword', {'query': name, 'x': '${at.lng}', 'y': '${at.lat}', 'radius': '20000', 'sort': 'distance'}, pages: 1);
    for (final x in r) {
      if ('${x['id']}' != kid) continue;
      take(x);
      if (road.isEmpty) road = roadOf(x);
      if (tel.isEmpty) tel = '${x['phone'] ?? ''}'.trim();
    }
  }
  if (lat == null && addr.isNotEmpty) {
    final r = await find('address', {'query': addr}, pages: 1);
    if (r.isNotEmpty) take(r.first);
    // 짧게 적은 주소는 다른 도시의 같은 이름이 잡힐 수 있다 → 40km 넘게 떨어졌으면 버리고 아래에서 이름으로 다시
    if (kid.isEmpty && at != null && lat != null && lng != null && meters(at.pos, LatLng(lat!, lng!)) > 40000) {
      lat = null;
      lng = null;
    }
  }
  if (lat == null && at != null) {
    final base = {'x': '${at.lng}', 'y': '${at.lat}', 'radius': '5000', 'sort': 'distance'};
    final hit = pickPlace(await find('keyword', {...base, 'query': name}, pages: 1), name, tel);
    if (hit != null) {
      take(hit);
      if (roadOf(hit).isNotEmpty) road = roadOf(hit);
      if (tel.isEmpty) tel = '${hit['phone'] ?? ''}'.trim();
      if ('${hit['id'] ?? ''}'.isNotEmpty) id = '${hit['id']}';
    } else if (addr.isNotEmpty) {
      // 지도에 없는 가게: 적어 준 곳(「하남주공후문」 → 「하남주공」) 둘레에라도 보여 줌
      for (final w in {addr, addr.replaceAll(RegExp(r'\s*(정문|후문|옆|앞|뒤|맞은편|건너편|근처|상가|지하|\d+층).*$'), '')}) {
        if (w.trim().length < 2) continue;
        final r = await find('keyword', {...base, 'query': w.trim()}, pages: 1);
        if (r.isEmpty) continue;
        take(r.first);
        break;
      }
    }
  }
  if (!near(lat, lng)) return null;
  final cat = '${m['cat'] ?? ''}';
  final s = Shop(id, name, [if (cat.isNotEmpty) cat], cat.isEmpty ? '' : catOf(cat).name, road, tel, lat!, lng!);
  if (m['owner'] == true) s.owned = true;
  return s;
}

// 올린 가게가 목록에 이미 있으면(같은 번호, 또는 100m 안 같은 이름) 새로 넣지 않고 전화·사장님 표시만 얹는다 → true
bool _foldAdded(List<Shop> list, Shop a) {
  final n = _plain(a.name);
  for (final s in list) {
    final same = s.id == a.id || (_plain(s.name) == n && meters(s.pos, a.pos) < 100);
    if (!same) continue;
    if (s.phone.isEmpty && a.phone.isNotEmpty) s.liveTel = a.phone;
    if (a.owned) s.owned = true;
    for (final c in a.cats) {
      if (!s.cats.contains(c)) s.cats.add(c);
    }
    return true;
  }
  return false;
}

/// 목록에 올린 가게 합치기 (시험에서도 씀)
List<Shop> mergeAdded(List<Shop> list, List<Shop> added) {
  for (final a in added) {
    if (!_foldAdded(list, a)) list.add(a);
  }
  return list;
}

// ---------------- 이웃 추천 ----------------
// 한 사람이 가게마다 한 표 (문서 이름 = 가게id_회원id), 스티커 최대 3개

class Sticker {
  final String id, text;
  const Sticker(this.id, this.text);
}

const kStickers = [
  Sticker('kind', '친절해요'),
  Sticker('skill', '솜씨 좋아요'),
  Sticker('price', '가격이 착해요'),
  Sticker('fast', '빨라요'),
  Sticker('clean', '깨끗해요'),
  Sticker('regular', '단골이에요'),
];

String stickerText(String id) => kStickers.firstWhere((s) => s.id == id, orElse: () => const Sticker('', '')).text;

class RecSum {
  int n = 0;
  final Map<String, int> st = {};
  bool mine = false;
  List<String> myStickers = const [];
  List<String> get topStickers {
    final e = st.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final x in e.take(3)) x.key];
  }
}

final Map<String, Map<String, RecSum>> _recs = {}; // 동네 → 가게 → 합계
final recTick = ValueNotifier<int>(0); // 추천·사장님 표시가 새로 오면 화면을 다시 그림

Map<String, RecSum> recsOf(String areaId) => _recs[areaId] ?? const {};

// 12-14 대표님(사용량): 추천 기록은 동네마다 많게는 3,000건 — 화면을 열 때마다 다시 읽지 않게 10분 동안 기억하고,
// 내가 추천·취소한 것은 다시 읽지 않고 앱 안 합계만 고친다.
final Map<String, DateTime> _recsAt = {};
final Map<String, String> _recsUid = {};

Future<void> loadRecs(String areaId, {bool fresh = false}) async {
  if (!await fbReady()) return;
  final at = _recsAt[areaId];
  if (!fresh && at != null && _recsUid[areaId] == (me?.uid ?? '') && DateTime.now().difference(at) < const Duration(minutes: 10)) return;
  try {
    final q = await db.collection('dn_recs').where('area', isEqualTo: areaId).limit(3000).get();
    final out = <String, RecSum>{};
    final uid = me?.uid;
    for (final d in q.docs) {
      final m = d.data();
      final sid = '${m['sid'] ?? ''}';
      if (sid.isEmpty) continue;
      final r = out.putIfAbsent(sid, () => RecSum());
      r.n++;
      final st = [for (final x in (m['st'] as List? ?? const [])) '$x'];
      for (final x in st) {
        r.st[x] = (r.st[x] ?? 0) + 1;
      }
      if (uid != null && m['uid'] == uid) {
        r.mine = true;
        r.myStickers = st;
      }
    }
    _recs[areaId] = out;
    _recsAt[areaId] = DateTime.now();
    _recsUid[areaId] = uid ?? '';
    recTick.value++;
  } catch (_) {}
}

// 내 추천을 앱 안 합계에만 반영 (다시 읽지 않음)
void _applyMine(String areaId, String sid, List<String>? stickers) {
  final m = _recs.putIfAbsent(areaId, () => {});
  final r = m.putIfAbsent(sid, () => RecSum());
  if (r.mine) {
    r.n--;
    for (final x in r.myStickers) {
      final v = (r.st[x] ?? 0) - 1;
      if (v <= 0) {
        r.st.remove(x);
      } else {
        r.st[x] = v;
      }
    }
    r.mine = false;
    r.myStickers = const [];
  }
  if (stickers != null) {
    r.n++;
    for (final x in stickers) {
      r.st[x] = (r.st[x] ?? 0) + 1;
    }
    r.mine = true;
    r.myStickers = stickers;
  }
  if (r.n <= 0 && !r.mine) m.remove(sid);
  recTick.value++;
}

// 추천하기 · 고치기 (로그인 필요). 반환: 실패 이유 (성공이면 null)
Future<String?> saveRec(Shop s, String areaId, List<String> stickers) async {
  final u = me;
  if (u == null) return '로그인이 필요해요';
  try {
    await db.collection('dn_recs').doc('${s.id}_${u.uid}').set({
      'sid': s.id,
      'area': areaId,
      'uid': u.uid,
      'st': stickers.take(3).toList(),
      'at': fs.FieldValue.serverTimestamp(),
    });
    _applyMine(areaId, s.id, stickers.take(3).toList());
    return null;
  } catch (_) {
    return '저장하지 못했어요';
  }
}

Future<String?> removeRec(Shop s, String areaId) async {
  final u = me;
  if (u == null) return '로그인이 필요해요';
  try {
    await db.collection('dn_recs').doc('${s.id}_${u.uid}').delete();
    _applyMine(areaId, s.id, null);
    return null;
  } catch (_) {
    return '지우지 못했어요';
  }
}

// ---------------- 근처 주차장 (주차장 자료 읽기만) ----------------
class NearLot {
  final String name, fee;
  final double m;
  const NearLot(this.name, this.fee, this.m);
}

final Map<String, List<(String, String, LatLng)>> _lotTiles = {};

Future<void> loadLotsAround(LatLng p) async {
  const tile = 10;
  final keys = <String>{};
  for (final y in [p.latitude - 0.03, p.latitude, p.latitude + 0.03]) {
    for (final x in [p.longitude - 0.035, p.longitude, p.longitude + 0.035]) {
      keys.add('${(y * tile).floor()}_${(x * tile).floor()}');
    }
  }
  await Future.wait([
    for (final k in keys)
      if (!_lotTiles.containsKey(k))
        getJsonKept('${dataBase}parking/t/$k.json', kKeepWeek).then((j) {
          _lotTiles[k] = [
            for (final x in (j is Map ? (j['p'] as List? ?? const []) : const []))
              if (x is Map && x['y'] != null && x['x'] != null)
                ('${x['n'] ?? ''}', _fee(x), LatLng((x['y'] as num).toDouble(), (x['x'] as num).toDouble()))
          ];
        }),
  ]);
}

String _fee(Map x) {
  final f = '${x['f'] ?? ''}';
  if (f.contains('무료') && !f.contains('유료')) return '무료';
  final bt = x['bt'], bc = x['bc'];
  if (bt is num && bc is num && bt > 0 && bc > 0) return '${bt.toInt()}분 ${bc.toInt()}원';
  return f.contains('유료') ? '유료' : '';
}

// 가게에서 가장 가까운 주차장 (700m 안, 없으면 null)
NearLot? nearestLot(LatLng p) {
  NearLot? best;
  for (final t in _lotTiles.values) {
    for (final (n, f, pos) in t) {
      final d = meters(p, pos);
      if (d <= 700 && (best == null || d < best.m)) best = NearLot(n, f, d);
    }
  }
  return best;
}
