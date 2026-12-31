// 내 차 어디 댔지 (이 폴더는 주차장 담당 방만 고침)
// 세운 위치·시각·주차장·층/구역 메모는 휴대폰 안(prefSet 'parking.car')에만 저장한다. 서버로 보내지 않는다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/here.dart';
import '../../core/data.dart';
import '../../core/icons.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'page.dart';

class MyCar {
  final double lat, lng;
  final DateTime at;
  final String memo; // 층·구역 (예: 「B2 · C-14」)
  final int freeMin; // 따로 받은 무료 시간 (마트·병원 등록 등), 분
  final Lot? lot; // 세운 주차장 (요금 계산용, 모르면 null)
  const MyCar({required this.lat, required this.lng, required this.at, this.memo = '', this.freeMin = 0, this.lot});

  LatLng get pos => LatLng(lat, lng);
  int minutes(DateTime now) => now.difference(at).inMinutes.clamp(0, 1 << 30);

  // 지금까지 요금 (무료 시간을 뺀 뒤 주차장 요금표로). 모르면 null
  int? cost(DateTime now) {
    final l = lot;
    if (l == null) return freeMin > 0 && minutes(now) <= freeMin ? 0 : null;
    final m = minutes(now) - freeMin;
    if (m <= 0) return 0;
    return l.costFor(m);
  }

  // 무료가 끝나는 시각: 받은 무료 시간 → 노상 주차장의 요금 시작 시각 순으로
  DateTime? freeEnds() {
    if (freeMin > 0) return at.add(Duration(minutes: freeMin));
    final l = lot;
    if (l != null && l.freeAt(at)) return l.paidFrom(at);
    return null;
  }

  Map<String, dynamic> toJson() => {'y': lat, 'x': lng, 't': at.millisecondsSinceEpoch, 'm': memo, 'f': freeMin, if (lot != null) 'lot': lot!.toCar()};

  static MyCar? fromJson(dynamic j) {
    if (j is! Map || j['y'] == null) return null;
    return MyCar(
      lat: (j['y'] as num).toDouble(),
      lng: (j['x'] as num).toDouble(),
      at: DateTime.fromMillisecondsSinceEpoch((j['t'] as num).toInt()),
      memo: '${j['m'] ?? ''}',
      freeMin: (j['f'] as num?)?.toInt() ?? 0,
      lot: j['lot'] is Map ? Lot.fromJson(j['lot']) : null,
    );
  }
}

// 앱 어디서나 지켜보는 「지금 세워 둔 차」
final myCar = ValueNotifier<MyCar?>(null);
bool _loaded = false;

// 세운 자리 사진 — 이 휴대폰에만 저장 (서버로 안 보냄). 출차 완료하면 지움
final carPhoto = ValueNotifier<Uint8List?>(null);

Future<void> saveCarPhoto(Uint8List? b) async {
  carPhoto.value = b;
  await prefSet('parking.carPhoto', b == null ? '' : base64Encode(b));
}

Future<Uint8List?> takeCarPhoto() async {
  try {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1920, maxHeight: 1920, imageQuality: 72);
    return x == null ? null : await x.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<MyCar?> loadCar() async {
  if (_loaded) return myCar.value;
  _loaded = true;
  try {
    final s = await prefGet('parking.car');
    if (s != null && s.isNotEmpty) myCar.value = MyCar.fromJson(jsonDecode(s));
    final ph = await prefGet('parking.carPhoto');
    if (ph != null && ph.isNotEmpty) carPhoto.value = base64Decode(ph);
  } catch (_) {}
  _watch();
  // 바탕화면 위젯으로 저장한 것은 앱이 꺼져 있는 동안 바뀌므로, 앱으로 돌아올 때마다 다시 읽음 (12-05)
  if (!kIsWeb) _life ??= AppLifecycleListener(onResume: _reloadCar);
  return myCar.value;
}

AppLifecycleListener? _life;

Future<void> _reloadCar() async {
  try {
    final sp = await SharedPreferences.getInstance();
    await sp.reload();
    final s = sp.getString('parking.car');
    final c = (s == null || s.isEmpty) ? null : MyCar.fromJson(jsonDecode(s));
    final old = myCar.value;
    if (c?.at != old?.at || c?.memo != old?.memo || c?.lat != old?.lat) {
      myCar.value = c;
      final ph = sp.getString('parking.carPhoto');
      carPhoto.value = (ph == null || ph.isEmpty) ? null : base64Decode(ph);
      _watch();
    }
  } catch (_) {}
}

// 바탕화면에 「내 차 주차」 위젯 바로 놓기 (안드로이드 8 이상, 휴대폰이 허락할 때만) — 12-12
Future<bool> pinCarWidget() async {
  if (kIsWeb) return false;
  try {
    return await const MethodChannel('dongne/widget').invokeMethod<bool>('pinCar') ?? false;
  } catch (_) {
    return false;
  }
}

// 바탕화면 위젯 「내 차 주차」 다시 그리기 (안드로이드만)
void _widgetRefresh() {
  if (kIsWeb) return;
  const MethodChannel('dongne/widget').invokeMethod('refresh').catchError((_) => null);
}

Future<void> saveCar(MyCar? c) async {
  myCar.value = c;
  if (c == null) await saveCarPhoto(null);
  await prefSet('parking.car', c == null ? '' : jsonEncode(c.toJson()));
  _watch();
  _widgetRefresh();
}

// 무료 시간 끝나기 10분 전 알림 — 지금은 앱이 켜져 있는 동안만 (휴대폰 알림 공용 부품은 본부에 요청)
Timer? _alarm;
final carAlert = ValueNotifier<String?>(null);

void _watch() {
  _alarm?.cancel();
  final c = myCar.value;
  final end = c?.freeEnds();
  if (c == null || end == null) return;
  final at = end.subtract(const Duration(minutes: 10));
  final wait = at.difference(DateTime.now());
  if (wait.isNegative) return;
  _alarm = Timer(wait, () => carAlert.value = '무료 시간이 10분 남았어요 (${_hm(end)}까지)');
}

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String elapsedText(int m) => m < 60 ? '$m분' : (m % 60 == 0 ? '${m ~/ 60}시간' : '${m ~/ 60}시간 ${m % 60}분');

// 「1시간 20분 · 2,000원」
String carLine(MyCar c, DateTime now) {
  final m = c.minutes(now);
  final w = c.cost(now);
  return '${elapsedText(m)} · ${w == null ? '요금 모름' : (w == 0 ? '무료' : won(w))}';
}

// ---------------- 화면 ----------------

// 주차장 화면 맨 위 큰 버튼 / 주차 중 카드
class CarBar extends StatefulWidget {
  final List<Lot> lots;
  const CarBar({super.key, required this.lots});
  @override
  State<CarBar> createState() => _CarBarState();
}

class _CarBarState extends State<CarBar> {
  Timer? tick;
  @override
  void initState() {
    super.initState();
    loadCar().then((_) {
      if (mounted) setState(() {});
    });
    tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MyCar?>(
        valueListenable: myCar,
        builder: (_, c, __) {
          if (c == null) {
            return Container(
              decoration: cardBox(shadow: false), // 12-11 대표님(밤): 상세 화면은 박스 없이 (홈 카드만 박스)
              padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
              child: Row(children: [
                Image.asset('assets/icons/car.png', width: 52, height: 52),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('내 차 어디 댔지', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: kInk)),
                    SizedBox(height: 3),
                    Text('세운 자리를 저장하면\n요금 계산·찾아가기를 도와드려요', style: TextStyle(fontSize: 11.5, color: kSub, height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 8),
                _BlueBtn('여기 세웠어요', icon: Icons.add_rounded, onTap: () => parkHere(context, widget.lots)),
              ]),
            );
          }
          return CarCard(car: c);
        },
      );
}

// 주차 중 카드 (주차장 화면 · 단지 홈 공통)
class CarCard extends StatelessWidget {
  final MyCar car;
  final bool small;
  const CarCard({super.key, required this.car, this.small = false});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final end = car.freeEnds();
    return homeShadowWrap(Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => openCar(context),
        child: Ink(
          decoration: _carBox,
          padding: EdgeInsets.fromLTRB(14, small ? 10 : 12, 12, small ? 10 : 12), // 주차 카드 줄임 (대표님 11-28)
          child: Row(children: [
            Image.asset('assets/icons/car.png', width: small ? 34 : 40, height: small ? 34 : 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('주차 중', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kInk)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(car.lot?.name ?? car.memo, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny)),
                ]),
                const SizedBox(height: 2),
                Text(carLine(car, now), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? 14 : 15, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: kInk)),
                if (end != null && end.isAfter(now)) Text('무료 ${_hm(end)}까지', style: T.tiny),
              ]),
            ),
            if (!small) ...[
              const SizedBox(width: 8),
              _BlueBtn('찾아가기', iconName: 'route', onTap: () => startNav(context, name: '내 차', lat: car.lat, lng: car.lng, walk: true)),
            ] else
              const Icon(Icons.chevron_right_rounded, color: kMute),
            const HomeMore(), // 12-20 홈 카드 ⋮
          ]),
        ),
      ),
    ));
  }
}

final _carBox = homeCardBox(shadow: false); // 그림자는 바깥 shadowWrap 이 깔아 줌 · 12-01 대표님: 테두리·그림자 다른 카드와 같게

// 파란 단추 (찾아가기 · 여기 세웠어요)
class _BlueBtn extends StatelessWidget {
  final String text;
  final IconData? icon;
  final String? iconName;
  final VoidCallback onTap;
  const _BlueBtn(this.text, {this.icon, this.iconName, required this.onTap});
  @override
  // 12-01 대표님: 색 채운 단추 대신 「길찾기」처럼 흰 바탕·옅은 테두리·녹색 글자
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: const BorderSide(color: kCardLine)),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (iconName != null) LineIcon(iconName!, size: 16, line: kBlue, fill: Colors.transparent),
              if (icon != null) Icon(icon, size: 16, color: kBlue),
              const SizedBox(width: 4),
              Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kBlue, letterSpacing: -0.3)),
            ]),
          ),
        ),
      );
}

// 단지 홈 맨 위 작은 카드 (주차 중일 때만, 아니면 빈칸)
class CarHomeCard extends StatefulWidget {
  const CarHomeCard({super.key});
  @override
  State<CarHomeCard> createState() => _CarHomeCardState();
}

class _CarHomeCardState extends State<CarHomeCard> {
  Timer? tick;
  @override
  void initState() {
    super.initState();
    loadCar().then((_) {
      if (mounted) setState(() {});
    });
    tick = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MyCar?>(
        valueListenable: myCar,
        builder: (_, c, __) => c == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 12), child: CarCard(car: c, small: true)),
      );
}

// 단지 홈 본문 카드 「내 차 어디 댔지」
class CarMainCard extends StatefulWidget {
  final Complex c;
  const CarMainCard({super.key, required this.c});
  @override
  State<CarMainCard> createState() => _CarMainCardState();
}

class _CarMainCardState extends State<CarMainCard> {
  Timer? tick;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    loadCar().then((_) {
      if (mounted) setState(() {});
    });
    tick = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  Future<void> _park() async {
    if (busy) return;
    setState(() => busy = true);
    final lots = await lotsNear(widget.c.pos, km: 2);
    if (mounted) setState(() => busy = false);
    if (!mounted) return;
    await parkHere(context, lots);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MyCar?>(
        valueListenable: myCar,
        builder: (_, car, __) => _carPart(car),
      );

  Widget _carPart(MyCar? car) {
          if (car != null) return CarCard(car: car);
          return MainRowCard(
            icon: 'car',
            bold: '내 차',
            thin: '어디 댔지',
            sub: '세운 곳을 남겨 두면 찾아가기와 예상 요금을 알려 드려요',
            trailing: _BlueBtn(busy ? '확인 중' : '여기 세웠어요', iconName: 'car', onTap: _park),
          );
  }
}

// 단지 홈: 가까운 공영주차장 3곳 (이름 · 거리 · 요금, 지금 무료면 초록) — 누르면 주차장 화면 (대표님 11-25)
class NearLotsCard extends StatefulWidget {
  final Complex c;
  const NearLotsCard({super.key, required this.c});
  @override
  State<NearLotsCard> createState() => _NearLotsCardState();
}

class _NearLotsCardState extends State<NearLotsCard> {
  List<Lot>? lots;
  @override
  void initState() {
    super.initState();
    lotsNear(widget.c.pos, km: 3).then((l) {
      if (!mounted) return;
      final pub = l.where((x) => x.kind.contains('공영')).toList();
      setState(() => lots = (pub.length >= 3 ? pub : l).take(3).toList());
    }).catchError((_) {
      if (mounted) setState(() => lots = const []);
    });
  }

  void _open() => pushNearby(context, 'parking', widget.c, (b) => ParkingPage(complex: b));

  @override
  Widget build(BuildContext context) {
    final l = lots;
    if (l != null && l.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Container(
      decoration: homeCardBox(),
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const LineIcon('parking', size: 28),
          const SizedBox(width: 8),
          const Expanded(child: MixTitle('주차', '어디 하지', size: 16)),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _open,
            child: const Padding(
              padding: EdgeInsets.fromLTRB(8, 6, 4, 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('전체 보기', style: TextStyle(fontSize: 12.5, color: kSub)),
                Icon(Icons.chevron_right_rounded, size: 18, color: kSub),
              ]),
            ),
          ),
          const HomeMore(), // 12-20 홈 카드 ⋮
        ]),
        const SizedBox(height: 6),
        if (l == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))))
        else
          for (final (i, x) in l.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEFF2F6)),
            InkWell(
              onTap: _open,
              child: SizedBox(
                height: 50,
                child: Row(children: [
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                      Text([distText(meters(widget.c.pos, x.pos)), if (x.label.isNotEmpty) x.label, if (x.spaces > 0) '${x.spaces}면'].join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kSub)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                    decoration: BoxDecoration(
                      color: x.freeAt(now) ? const Color(0xFFE3F5EB) : const Color(0xFFF1FCF6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(x.freeAt(now) ? '지금 무료' : x.feeShort,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: x.freeAt(now) ? const Color(0xFF1C8A5A) : kBlue)),
                  ),
                  const SizedBox(width: 4),
                ]),
              ),
            ),
          ],
      ]),
    );
  }
}

// 「여기 세웠어요」: 지금 위치 + 가장 가까운 주차장 자동 고르기 + 층·구역 메모 + 받은 무료 시간
Future<void> parkHere(BuildContext context, List<Lot> lots) async {
  toast(context, '지금 위치를 확인하고 있어요');
  final p = await myLocation();
  if (!context.mounted) return;
  if (p == null) {
    toast(context, '위치를 알 수 없어요. 휴대폰 위치 켜기를 확인해 주세요');
    return;
  }
  final near = [...lots]..sort((a, b) => meters(p, a.pos).compareTo(meters(p, b.pos)));
  final cands = near.where((l) => meters(p, l.pos) <= 400).take(5).toList();
  Lot? pick = cands.isNotEmpty && meters(p, cands.first.pos) <= 150 ? cands.first : null;
  final memo = TextEditingController();
  var free = 0;
  Uint8List? shot;
  await showSheet(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 16), children: [
        const MixTitle('여기', '세웠어요', size: 16.5),
        const SizedBox(height: 4),
        const Text('위치·사진은 이 휴대폰에만 저장돼요. 서버로 보내지 않아요.', style: T.tiny),
        const SizedBox(height: 14),
        const Text('주차장', style: T.title),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final l in cands) ChoiceChipBox('${l.name} · ${distText(meters(p, l.pos))}', on: pick?.id == l.id, onTap: () => set(() => pick = l)),
          ChoiceChipBox(cands.isEmpty ? '근처 주차장 정보 없음' : '목록에 없어요', on: pick == null, onTap: () => set(() => pick = null)),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Field('층·구역 (선택)', memo, hint: '예: B2 · C-14, 기둥 번호', max: 30)),
          const SizedBox(width: 8),
          // 오른쪽 사진 단추: 기둥 번호·표지판을 찍어 두기
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: InkWell(
              borderRadius: BorderRadius.circular(5),
              onTap: () async {
                final b = await takeCarPhoto();
                if (b != null) set(() => shot = b);
              },
              child: Container(
                width: 50,
                height: 50,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: kLine), color: Colors.white),
                child: shot != null ? Image.memory(shot!, fit: BoxFit.cover) : const Icon(Icons.photo_camera_outlined, size: 22, color: kSub),
              ),
            ),
          ),
        ]),
        const Text('받은 무료 시간 (마트·병원 등록 등)', style: T.title),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in const [0, 30, 60, 120, 180]) ChoiceChipBox(m == 0 ? '없음' : elapsedText(m), on: free == m, onTap: () => set(() => free = m)),
        ]),
        const SizedBox(height: 18),
        Btn('저장하기', icon: 'car', primary: true, onTap: () {
          saveCarPhoto(shot);
          saveCar(MyCar(lat: p.latitude, lng: p.longitude, at: DateTime.now(), memo: memo.text.trim(), freeMin: free, lot: pick));
          Navigator.pop(ctx);
        }),
      ]),
    ),
  );
}

// 내 차 화면 (세운 곳 · 경과 요금 · 찾아가기 · 출차 완료)
Future<void> openCar(BuildContext context) => showSheet(context, (ctx) {
      final c = myCar.value;
      if (c == null) return const SizedBox(height: 40);
      return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(kPad, 14, kPad, 16), children: [
        const MixTitle('내 차', '어디 댔지', size: 16.5),
        const SizedBox(height: 12),
        ...carDetail(context, ctx, c, close: () => Navigator.pop(ctx)),
      ]);
    });

// 세운 차 자세히 (아래 창 · 「내 차 어디 댔지」 화면 공통, 12-12)
List<Widget> carDetail(BuildContext context, BuildContext ctx, MyCar c, {VoidCallback? close}) {
      final now = DateTime.now();
      final end = c.freeEnds();
      final m = c.minutes(now);
      return [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(elapsedText(m), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('${_hm(c.at)}에 세움', style: T.small)),
          const Spacer(),
          Builder(builder: (_) {
            final w = c.cost(now);
            return Text(w == null ? '요금 모름' : (w == 0 ? '무료' : won(w)), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kBlue, letterSpacing: -0.4));
          }),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _kv('주차장', c.lot?.name ?? '목록에 없는 곳'),
            if (c.memo.isNotEmpty) _kv('층·구역', c.memo),
            if (c.freeMin > 0) _kv('받은 무료', elapsedText(c.freeMin)),
            if (end != null) _kv('무료 끝', end.isAfter(now) ? '${_hm(end)} (10분 전에 알려 드려요)' : '${_hm(end)} 지남'),
            if (c.lot != null && c.lot!.basicMin > 0 && !c.lot!.isFree)
              _kv('요금표', '${c.lot!.basicMin}분 ${won(c.lot!.basicWon)}${c.lot!.addMin > 0 ? ' · ${c.lot!.addMin}분마다 ${won(c.lot!.addWon)}' : ''}${c.lot!.dayWon > 0 ? ' · 하루 ${won(c.lot!.dayWon)}' : ''}'),
          ]),
        ),
        if (carPhoto.value case final ph?) ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => showDialog(
              context: ctx,
              barrierColor: const Color(0xF20E0F12),
              useSafeArea: false,
              // 화면 전체에서 벌려 확대 (사진 칸 안에서만 커지던 것), 최대 6배 — 위젯 사진과 같게 (12-31)
              builder: (d) => GestureDetector(
                onTap: () => Navigator.pop(d),
                child: SizedBox.expand(child: InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(ph, fit: BoxFit.contain)))),
              ),
            ),
            // 12-01 대표님: 넓게 잘라 보이면 기둥 번호가 잘림 → 잘라내지 않고 사진 전체를 원래 비율로 (너무 길면 화면 절반 높이까지, 눌러서 크게)
            child: Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFFF2F4F3),
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.5),
                  child: Image.memory(ph, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(5)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                    SizedBox(width: 3),
                    Text('크게 보기', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 6),
        const Text('예상 요금은 공공데이터 요금표로 계산한 값이에요. 실제 정산과 다를 수 있어요.', style: T.tiny),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Btn('출차 완료', onTap: () {
            saveCar(null);
            close?.call();
            toast(context, '출차 완료. 저장한 위치를 지웠어요');
          })),
          const SizedBox(width: 10),
          Expanded(child: Btn('찾아가기', icon: 'route', primary: true, onTap: () => startNav(ctx, name: '내 차', lat: c.lat, lng: c.lng, walk: true))),
        ]),
      ];
}

Widget _kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 70, child: Text(k, style: T.small)),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5, height: 1.35))),
      ]),
    );


// ---------------- 「내 차 어디 댔지」 화면 (12-12 대표님) ----------------
// 차는 한 대만: 안 세웠으면 바로 저장 칸, 세웠으면 세운 내용이 바로. 아래에 바탕화면 위젯 소개(가장 편한 방법).
class MyCarScreen extends StatefulWidget {
  final Complex c;
  const MyCarScreen({super.key, required this.c});
  @override
  State<MyCarScreen> createState() => _MyCarScreenState();
}

class _MyCarScreenState extends State<MyCarScreen> {
  final memo = TextEditingController();
  var free = 0;
  Uint8List? shot;
  bool busy = false;
  Timer? tick;

  @override
  void initState() {
    super.initState();
    loadCar().then((_) {
      if (mounted) setState(() {});
    });
    tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    memo.dispose();
    super.dispose();
  }

  // 한 번 누르면 끝: 지금 위치 + 150m 안 주차장 자동 + (적었으면) 층·사진·무료 시간
  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    final p = await myLocation();
    if (!mounted) return;
    if (p == null) {
      setState(() => busy = false);
      toast(context, '위치를 알 수 없어요. 휴대폰 위치 켜기를 확인해 주세요');
      return;
    }
    final lots = await lotsNear(p, km: 1);
    final near = [...lots]..sort((a, b) => meters(p, a.pos).compareTo(meters(p, b.pos)));
    final lot = near.isNotEmpty && meters(p, near.first.pos) <= 150 ? near.first : null;
    await saveCarPhoto(shot);
    await saveCar(MyCar(lat: p.latitude, lng: p.longitude, at: DateTime.now(), memo: memo.text.trim(), freeMin: free, lot: lot));
    if (!mounted) return;
    setState(() {
      busy = false;
      shot = null;
      free = 0;
      memo.clear();
    });
    toast(context, lot == null ? '저장했어요' : '저장했어요 · ${lot.name}');
  }

  @override
  Widget build(BuildContext context) => DetailPage(
        title: '내 차 어디 댔지',
        icon: 'car',
        body: ValueListenableBuilder<MyCar?>(
          valueListenable: myCar,
          builder: (_, car, __) => ListView(padding: EdgeInsets.fromLTRB(kPad, 18, kPad, 40 + MediaQuery.paddingOf(context).bottom), children: [
            if (car == null) ..._form() else ...carDetail(context, context, car),
            const SizedBox(height: 34),
            const _WidgetIntro(),
          ]),
        ),
      );

  List<Widget> _form() => [
        Row(children: [
          Image.asset('assets/icons/car.png', width: 46, height: 46),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: '지금 ', style: TextStyle(fontWeight: FontWeight.w300)),
                TextSpan(text: '세운 곳', style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: '을 남겨요', style: TextStyle(fontWeight: FontWeight.w300)),
              ]), style: TextStyle(fontSize: 19, color: kInk, letterSpacing: -0.6, height: 1.2)),
              SizedBox(height: 3),
              Text('찾아가는 길과 (주차장이면) 예상 요금을 알려 드려요', style: TextStyle(fontSize: 12, color: kSub, height: 1.35)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        // 원터치 저장
        Material(
          color: kBlue,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _save,
            child: SizedBox(
              height: 58,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (busy)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                else
                  const Icon(Icons.my_location_rounded, size: 20, color: Colors.white),
                const SizedBox(width: 8),
                Text(busy ? '위치 확인 중…' : '지금 여기 저장', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.4)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text('한 번 누르면 지금 위치가 저장돼요. 아래는 필요할 때만 적으세요.', style: T.tiny),
        const SizedBox(height: 20),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Field('층·구역 (선택)', memo, hint: '예: B2 · C-14, 기둥 번호', max: 30)),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: InkWell(
              borderRadius: BorderRadius.circular(5),
              onTap: () async {
                final b = await takeCarPhoto();
                if (b != null && mounted) setState(() => shot = b);
              },
              child: Container(
                width: 50,
                height: 50,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: kCardLine), color: Colors.white),
                child: shot != null ? Image.memory(shot!, fit: BoxFit.cover) : const Icon(Icons.photo_camera_outlined, size: 22, color: kSub),
              ),
            ),
          ),
        ]),
        const Text('받은 무료 시간 (마트·병원 등록 등)', style: T.title),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in const [0, 30, 60, 120, 180]) ChoiceChipBox(m == 0 ? '없음' : elapsedText(m), on: free == m, onTap: () => setState(() => free = m)),
        ]),
        const SizedBox(height: 10),
        const Text('위치·사진은 이 휴대폰에만 저장돼요. 서버로 보내지 않아요.', style: T.tiny),
      ];
}

// 바탕화면 위젯 소개 — 「앱을 켜지 않고 한 번에」
class _WidgetIntro extends StatelessWidget {
  const _WidgetIntro();

  Future<void> _add(BuildContext context) async {
    final ok = await pinCarWidget();
    if (ok || !context.mounted) return;
    _howTo(context);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 1, color: kLine),
        const SizedBox(height: 26),
        const Text('가장 편한 방법', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kBlue)),
        const SizedBox(height: 4),
        const Text.rich(TextSpan(children: [
          TextSpan(text: '바탕화면 위젯', style: TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: '으로 한 번에', style: TextStyle(fontWeight: FontWeight.w300)),
        ]), style: TextStyle(fontSize: 21, color: kInk, letterSpacing: -0.7, height: 1.2)),
        const SizedBox(height: 8),
        const Text('앱을 켤 필요 없이, 바탕화면의 위젯을 누르면 카메라가 바로 열려요. 기둥 번호를 찍는 순간 사진과 위치가 함께 저장돼요.',
            style: TextStyle(fontSize: 13, color: kSub, height: 1.45)),
        const SizedBox(height: 18),
        const Center(child: _WidgetMock()),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: Btn('추가하는 방법', onTap: () => _howTo(context))),
          if (!kIsWeb) ...[
            const SizedBox(width: 10),
            Expanded(child: Btn('위젯 바로 추가', primary: true, onTap: () => _add(context))),
          ],
        ]),
        if (kIsWeb) ...[
          const SizedBox(height: 8),
          const Text('위젯은 안드로이드 휴대폰에 니즈콕 앱을 설치하면 쓸 수 있어요.', style: T.tiny),
        ],
      ]);
}

// 실제 위젯 모양 그대로 작게 (어두운 바탕 · 차 · 「주차 사진 찍기」 · 「층만」)
class _WidgetMock extends StatelessWidget {
  const _WidgetMock();
  @override
  Widget build(BuildContext context) => Container(
        width: 280,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFF23262D),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x2617472B), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: Row(children: [
          Image.asset('assets/icons/car.png', width: 40, height: 40),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('주차 사진 찍기', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3)),
              SizedBox(height: 2),
              Text('카메라로 바로 저장', style: TextStyle(fontSize: 11.5, color: Color(0xFFB5B7BE))),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: const Color(0xFF353943), borderRadius: BorderRadius.circular(14)),
            child: const Text('층만', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ]),
      );
}

void _howTo(BuildContext context) => showDialog(
      context: context,
      barrierColor: const Color(0x33000000),
      builder: (d) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(22, 22, 22, 18), children: [
            const Text.rich(TextSpan(children: [
              TextSpan(text: '위젯 ', style: TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: '추가하는 방법', style: TextStyle(fontWeight: FontWeight.w300)),
            ]), style: TextStyle(fontSize: 19, color: kInk, letterSpacing: -0.6)),
            const SizedBox(height: 4),
            const Text('갤럭시 기준이에요. 한 번만 해 두면 계속 써요.', style: T.tiny),
            const SizedBox(height: 18),
            for (final (i, (t, sub)) in const [
              ('바탕화면 빈 곳을 길게 누르세요', '아이콘이 없는 빈자리를 1초쯤 꾹'),
              ('아래에 나온 「위젯」을 누르세요', '배경화면·테마 옆에 있어요'),
              ('「니즈콕」을 찾아 누르세요', '위쪽 검색 칸에 니즈콕이라고 쳐도 돼요'),
              ('「내 차 주차」를 골라 「추가」', '원하는 자리로 끌어다 놓아도 돼요'),
              ('차를 세우면 위젯만 누르세요', '카메라가 열리고, 찍으면 사진·위치가 저장돼요. 사진 없이 위치만은 「층만」'),
            ].indexed) ...[
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 26,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBlue, height: 1.1)),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk, height: 1.3, letterSpacing: -0.3)),
                    const SizedBox(height: 2),
                    Text(sub, style: const TextStyle(fontSize: 12, color: kSub, height: 1.4)),
                  ]),
                ),
              ]),
              if (i < 4) Padding(padding: const EdgeInsets.fromLTRB(26, 10, 0, 10), child: Container(height: 1, color: kLine)),
            ],
            const SizedBox(height: 14),
            const Text('찾아갈 때는 위젯을 누르면 세운 시각과 사진이 바로 보여요. 「새로 찍기」로 다시 저장할 수 있어요.', style: T.tiny),
            const SizedBox(height: 16),
            Btn('알겠어요', primary: true, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );
