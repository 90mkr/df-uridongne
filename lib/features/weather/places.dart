// 다른 지역 날씨 (12-10 대표님)
//  ─ 「내일 부산 가는데 거기 날씨는?」, 「아이들이 있는 강원도 날씨」처럼 다른 곳도 골라 본다.
//  ─ 세부 동네까지는 필요 없음: 시·군 단위로 고르고, 없으면 이름으로 찾기.
//  ─ 자주 보는 지역은 저장해 두고 위 칸을 눌러 바로 왔다 갔다. (앱 전체 기준 위치는 안 바뀜 — 날씨 화면 안에서만)
part of 'feature.dart';

const _kPlaceKey = 'weather.places';
const _kPlaceMax = 6;

// 시·도별 대표 지역 (시청·군청 부근 좌표 — 날씨 격자는 5km 라 이 정도면 충분)
const _kPlaceBook = <String, List<(String, double, double)>>{
  '서울·인천': [('서울', 37.5665, 126.9780), ('인천', 37.4563, 126.7052), ('강화', 37.7469, 126.4878)],
  '경기': [
    ('수원', 37.2636, 127.0286), ('성남', 37.4200, 127.1267), ('고양', 37.6584, 126.8320), ('용인', 37.2411, 127.1776),
    ('부천', 37.5035, 126.7660), ('안산', 37.3219, 126.8309), ('화성', 37.1995, 126.8312), ('평택', 36.9921, 127.1129),
    ('남양주', 37.6360, 127.2165), ('의정부', 37.7381, 127.0337), ('파주', 37.7600, 126.7800), ('김포', 37.6153, 126.7156),
    ('이천', 37.2720, 127.4350), ('포천', 37.8949, 127.2003), ('가평', 37.8315, 127.5105), ('양평', 37.4917, 127.4876),
  ],
  '강원': [
    ('춘천', 37.8813, 127.7298), ('원주', 37.3422, 127.9202), ('강릉', 37.7519, 128.8761), ('속초', 38.2070, 128.5918),
    ('양양', 38.0754, 128.6189), ('동해', 37.5247, 129.1143), ('삼척', 37.4500, 129.1653), ('평창', 37.3705, 128.3903),
    ('홍천', 37.6971, 127.8888), ('정선', 37.3807, 128.6608), ('철원', 38.1467, 127.3133),
  ],
  '충청·대전·세종': [
    ('대전', 36.3504, 127.3845), ('세종', 36.4800, 127.2890), ('청주', 36.6424, 127.4890), ('충주', 36.9910, 127.9259),
    ('제천', 37.1326, 128.1910), ('단양', 36.9846, 128.3655), ('천안', 36.8151, 127.1139), ('아산', 36.7898, 127.0019),
    ('공주', 36.4466, 127.1190), ('보령', 36.3333, 126.6127), ('서산', 36.7845, 126.4503), ('태안', 36.7456, 126.2980),
    ('논산', 36.1872, 127.0987),
  ],
  '전라·광주': [
    ('광주', 35.1595, 126.8526), ('전주', 35.8242, 127.1480), ('군산', 35.9676, 126.7366), ('익산', 35.9483, 126.9577),
    ('남원', 35.4164, 127.3904), ('무주', 36.0068, 127.6608), ('부안', 35.7316, 126.7335), ('목포', 34.8118, 126.3922),
    ('여수', 34.7604, 127.6622), ('순천', 34.9506, 127.4872), ('광양', 34.9407, 127.6959), ('담양', 35.3211, 126.9882),
    ('해남', 34.5735, 126.5992), ('완도', 34.3110, 126.7550),
  ],
  '경상·대구·울산': [
    ('대구', 35.8714, 128.6014), ('울산', 35.5384, 129.3114), ('포항', 36.0190, 129.3435), ('경주', 35.8562, 129.2247),
    ('구미', 36.1195, 128.3446), ('안동', 36.5684, 128.7294), ('김천', 36.1398, 128.1136), ('영주', 36.8057, 128.6241),
    ('문경', 36.5865, 128.1867), ('울진', 36.9931, 129.4004), ('울릉도', 37.4845, 130.9057),
  ],
  '부산·경남': [
    ('부산', 35.1796, 129.0756), ('해운대', 35.1631, 129.1635), ('창원', 35.2280, 128.6811), ('김해', 35.2285, 128.8894),
    ('양산', 35.3350, 129.0373), ('진주', 35.1800, 128.1076), ('통영', 34.8544, 128.4332), ('거제', 34.8806, 128.6211),
    ('사천', 35.0037, 128.0642), ('밀양', 35.5038, 128.7467), ('남해', 34.8377, 127.8924), ('거창', 35.6867, 127.9095),
  ],
  '제주': [('제주시', 33.4996, 126.5312), ('서귀포', 33.2541, 126.5600)],
};

// 날씨 화면 안에서만 쓰는 「지역」 — 단지 대신 이름·좌표만 (주소를 비워 「○○ 기준」이 겹치지 않게)
Complex _placeOf(String name, double lat, double lng) =>
    Complex(id: 'wx_${lat.toStringAsFixed(3)}_${lng.toStringAsFixed(3)}', name: name, addr: '', areaId: '', lat: lat, lng: lng);

Future<List<Complex>> _loadPlaces() async {
  try {
    final s = await prefGet(_kPlaceKey);
    if (s == null || s.isEmpty) return [];
    return (jsonDecode(s) as List).map(Complex.fromJson).whereType<Complex>().toList();
  } catch (_) {
    return [];
  }
}

Future<void> _savePlaces(List<Complex> list) => prefSet(_kPlaceKey, jsonEncode([for (final p in list) p.toJson()]));

// 위쪽 지역 칸: [우리 단지] [부산] [춘천] [+ 지역 추가]
class _PlaceTabs extends StatelessWidget {
  final Complex home;
  final List<Complex> saved;
  final Complex? on; // null 이면 우리 단지
  final ValueChanged<Complex?> onPick;
  final VoidCallback onAdd;
  final ValueChanged<Complex> onRemove;
  const _PlaceTabs({required this.home, required this.saved, required this.on, required this.onPick, required this.onAdd, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    Widget tab(String text, bool sel, VoidCallback tap, {VoidCallback? hold, bool lead = false}) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: tap,
            onLongPress: hold,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: sel ? const Color(0xFFF1FCF6) : Colors.white,
                border: Border.all(color: sel ? kBlue : kLine),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (lead) ...[Icon(Icons.home_rounded, size: 14, color: sel ? kBlue : kSub), const SizedBox(width: 4)],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: sel ? kBlue : kInk, fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
                ),
              ]),
            ),
          ),
        );

    final cur = on;
    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: kPad),
        children: [
          tab(home.name.isEmpty ? '우리 단지' : home.name, cur == null, () => onPick(null), lead: true),
          for (final p in saved) tab(p.name, cur?.id == p.id, () => onPick(p), hold: () => onRemove(p)),
          if (saved.length < _kPlaceMax)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: onAdd,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: kLine)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_rounded, size: 15, color: kBlue),
                    SizedBox(width: 3),
                    Text('지역 추가', style: TextStyle(fontSize: 12.5, color: kBlue, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          if (cur != null)
            TextButton(
              onPressed: () => onRemove(cur),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 32), foregroundColor: kMute),
              child: const Text('이 지역 빼기', style: TextStyle(fontSize: 11.5)),
            ),
        ],
      ),
    );
  }
}

// 지역 고르기 창 — 이름으로 찾기 + 시·도별 대표 지역
Future<Complex?> _pickPlace(BuildContext context, LatLng from) => showSheet<Complex>(context, (ctx) => _PlacePicker(from: from));

class _PlacePicker extends StatefulWidget {
  final LatLng from;
  const _PlacePicker({required this.from});
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  final q = TextEditingController();
  List<Complex> found = [];
  bool busy = false, tried = false;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final t = q.text.trim();
    if (t.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    final out = <Complex>[];
    final seen = <String>{};
    void add(String name, dynamic y, dynamic x) {
      final lat = double.tryParse('$y'), lng = double.tryParse('$x');
      if (lat == null || lng == null || name.trim().isEmpty) return;
      final p = _placeOf(name.trim(), lat, lng);
      if (seen.add(name.trim())) out.add(p);
    }

    for (final d in await kkAll('address', {'query': t}, pages: 1)) {
      // 「부산 해운대구 우동」까지만 (번지는 뺌)
      final w = '${d['address_name'] ?? ''}'.split(' ').where((s) => !RegExp(r'^[\d-]+$').hasMatch(s)).take(3).join(' ');
      add(w, d['y'], d['x']);
    }
    if (out.length < 5) {
      for (final d in await kkAll('keyword', {'query': t, 'x': '${widget.from.longitude}', 'y': '${widget.from.latitude}'}, pages: 1)) {
        add('${d['place_name'] ?? ''}', d['y'], d['x']);
      }
    }
    if (!mounted) return;
    setState(() {
      found = out.take(12).toList();
      busy = false;
      tried = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(kPad, 14, kPad, 20 + MediaQuery.of(context).viewInsets.bottom),
      children: [
        const MixTitle('다른 지역', '날씨 보기'),
        const SizedBox(height: 4),
        const Text('고른 지역은 날씨 화면 위에 저장돼, 눌러서 바로 왔다 갔다 볼 수 있어요.', style: T.small),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                isDense: true,
                hintText: '지역·동네 이름 (예: 강릉, 해운대 우동)',
                hintStyle: const TextStyle(fontSize: 13, color: kMute),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: kLine)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: kBlue)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(width: 64, child: Btn(busy ? '…' : '찾기', primary: true, h: 41, onTap: busy ? null : _search)),
        ]),
        if (found.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final p in found)
            InkWell(
              onTap: () => Navigator.pop(context, p),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
                child: Row(children: [
                  const Icon(Icons.place_outlined, size: 16, color: kSub),
                  const SizedBox(width: 6),
                  Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5))),
                  const Text('고르기', style: TextStyle(fontSize: 12, color: kBlue, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ] else if (tried && !busy) ...[
          const SizedBox(height: 10),
          const Text('찾은 곳이 없어요. 아래 지역에서 골라 주세요.', style: T.small),
        ],
        for (final e in _kPlaceBook.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kSub)),
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in e.value) ChoiceChipBox(p.$1, on: false, onTap: () => Navigator.pop(context, _placeOf(p.$1, p.$2, p.$3))),
          ]),
        ],
      ],
    );
  }
}
