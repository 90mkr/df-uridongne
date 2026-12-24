// 「어디 기준」 — 우리 단지 / 지금 내 위치 (대표님 11-26)
// 집을 나와 시내에서 화장실·약국·가게를 찾으면 우리 단지가 아니라 지금 있는 곳 기준이어야 한다.
// 근처를 찾는 기능 화면에 작은 알약 단추를 띄우고, 단지에서 멀리 나와 있으면 저절로 「지금 내 위치」로 연다.
// 기능 방은 따로 고칠 것 없음: 화면에 넘겨주는 단지(Complex)를 「지금 내 위치」 가상 단지로 바꿔 준다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'data.dart';
import 'kk.dart';
import 'theme.dart';
import 'ui.dart';

// 근처를 찾는 기능 (여기 든 기능만 알약 단추가 뜬다)
const kNearbyFeatures = {'weather', 'air', 'medical', 'toilet', 'phonebook', 'pharmacy', 'charger', 'gas', 'parking', 'pet', 'events', 'lotto', 'postcode', 'subway', 'bus', 'trash'}; // 12-24 대표님: 현위치로 두면 배출 요일표도 지금 있는 동네 것으로

// 단지에서 이만큼 떨어져 있으면 저절로 「지금 내 위치」 기준
const _farM = 1500.0;

// 이번에 앱을 켜 있는 동안 고른 기준 (null = 저절로: 멀면 내 위치)
final hereChoice = ValueNotifier<bool?>(null);
// 그 기준을 고른 곳 — 거기서 10km 넘게 움직이면 고른 것을 잊고 다시 저절로 (대표님 11-27: 송도에서 「우리 단지로」 눌러 둔 채 용인 가면 계속 송도)
// 12-05 대표님 제보 「집으로 바꿔도 현위치로 나옴」: 1.5km 는 차로 잠깐·실내 위치 튐에도 풀려서 10km 로 늘림, 껐다 켜도 기억
LatLng? _choiceAt;
const _keepM = 10000.0;
const _prefKey = 'here.choice';

void _saveChoice() {
  final v = hereChoice.value;
  prefSet(_prefKey, v == null ? '' : jsonEncode({'v': v, if (_choiceAt != null) 'lat': _choiceAt!.latitude, if (_choiceAt != null) 'lng': _choiceAt!.longitude}));
}

Future<void> _loadChoice() async {
  try {
    final t = await prefGet(_prefKey);
    if (t == null || t.isEmpty || hereChoice.value != null) return;
    final j = jsonDecode(t);
    if (j is! Map || j['v'] is! bool) return;
    final lat = (j['lat'] as num?)?.toDouble(), lng = (j['lng'] as num?)?.toDouble();
    _choiceAt = lat != null && lng != null ? LatLng(lat, lng) : null;
    hereChoice.value = j['v'] as bool;
    baseTick.value++;
    _onMyPos(); // 이미 위치를 알면 바로 10km 검사
  } catch (_) {}
}

// 지금 위치에 세운 가상 단지 (id 'here_…' — 단지 게시판·단지별 저장과 섞이지 않게)
Complex hereComplex(LatLng p, Complex home) {
  final a = areaAt(p);
  return Complex(
    id: 'here_${p.latitude.toStringAsFixed(3)}_${p.longitude.toStringAsFixed(3)}',
    name: '지금 내 위치',
    addr: a?.name ?? '',
    // 동네 범위 밖이면 빈칸(그 자리 둘레를 바로 부름) — 예전엔 집 동네(송도)를 그대로 써서 부산·서울에서 송도 자료가 나왔음 (대표님 11-29)
    areaId: a != null && a.contains(p) ? a.id : '',
    lat: p.latitude,
    lng: p.longitude,
    dong: knownDong(p),
  );
}

extension ComplexHere on Complex {
  bool get isHere => id.startsWith('here_');
}

// ───────── 앱 전체 「기준 하나」 (대표님 11-28: 기능마다 따로 바꾸게 하지 말고 한 번에) ─────────
// 홈 카드·기능 화면 모두 baseFor() 로 단지를 받는다. 홈 맨 위 「우리 집 | 지금 여기」 한 곳에서 바꾸면 전부 따라온다.
final baseTick = ValueNotifier<int>(0);
LatLng? _tickAt;

bool useHereFor(Complex home) {
  final p = myPos.value;
  if (p == null) return false;
  return hereChoice.value ?? (meters(p, home.pos) > _farM);
}

/// 이 기능이 지금 볼 단지 — 근처 기능이고 「지금 여기」 기준이면 지금 위치에 세운 가상 단지
Complex baseFor(Complex home, String featureId) =>
    kNearbyFeatures.contains(featureId) && useHereFor(home) ? hereComplex(myPos.value!, home) : home;

void setHereChoice(bool? v) {
  hereChoice.value = v;
  _choiceAt = v == null ? null : myPos.value;
  _saveChoice();
  baseTick.value++;
}

void _onMyPos() {
  final p = myPos.value;
  if (p == null) return;
  // 12-17 대표님 「동래구인데 해운대구로 나와」: 지금 자리의 정확한 구를 카카오로 알아 두고 다시 그림
  if (knownAreaId(p) == null) {
    exactAreaOf(p).then((a) {
      if (a != null) baseTick.value++;
    });
  }
  // 고른 곳에서 10km 넘게 움직이면 고른 것을 잊고 다시 저절로
  // 고른 자리를 모르면(위치 없이 고름) 처음 받은 위치를 고른 자리로
  if (hereChoice.value != null && _choiceAt == null) {
    _choiceAt = p;
    _saveChoice();
  }
  if (_choiceAt != null && meters(p, _choiceAt!) > _keepM) {
    hereChoice.value = null;
    _choiceAt = null;
    _saveChoice();
    _tickAt = p;
    baseTick.value++;
    return;
  }
  // 300m 넘게 움직였을 때만 다시 그림 (걸을 때마다 깜빡이지 않게)
  if (_tickAt == null || meters(p, _tickAt!) > 300) {
    _tickAt = p;
    baseTick.value++;
  }
}

class _HereWatch with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) myLocation(ask: false);
  }
}

bool _watching = false;

/// 앱이 켜질 때 한 번 (shell): 위치를 지켜보다 바뀌면 baseTick 으로 알림 — 다시 열 때·3분마다 조용히 위치 확인
void startHereWatch() {
  if (_watching) return;
  _watching = true;
  myPos.addListener(_onMyPos);
  WidgetsBinding.instance.addObserver(_HereWatch());
  _loadChoice();
  myLocation(ask: false);
  Timer.periodic(const Duration(minutes: 3), (_) => myLocation(ask: false));
}

/// 「지금 여기」로 바꾸기 (위치 권한이 없으면 묻는다). 못 찾으면 false
Future<bool> switchToHere() async {
  final p = myPos.value ?? await myLocation(ask: true).timeout(const Duration(seconds: 12), onTimeout: () => null);
  if (p == null) return false;
  setHereChoice(true);
  return true;
}

/// 홈 맨 위 「우리 집 | 지금 여기」
class BaseSwitch extends StatefulWidget {
  final Complex home;
  final bool compact; // 홈 머리 단지 이름 옆 (날씨 자리, 대표님 11-28)
  final bool solid; // 12-06 대표님 그림: 녹색 알약 바탕 · 고른 쪽만 흰색 (글자 녹색), 나머지는 흰 글자
  final bool dark; // 12-12 대표님: 밤하늘 머리 줄 위 — 반투명 흰 알약 · 흰 글씨
  final bool bar; // 12-12 대표님: 위치 기반 화면 맨 아래 고정 띠 — 폭 가득, 글자 길게(「우리 단지 기준」·「지금 내 위치 기준」)
  const BaseSwitch({super.key, required this.home, this.compact = false, this.solid = false, this.dark = false, this.bar = false});
  @override
  State<BaseSwitch> createState() => _BaseSwitchState();
}

class _BaseSwitchState extends State<BaseSwitch> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: baseTick,
        builder: (context, _, __) {
          final here = useHereFor(widget.home);
          final homeName = widget.home.mine;
          final cp = widget.compact && !widget.bar;
          final br = widget.bar;
          final sd = widget.solid;
          final dk = widget.dark && !sd;
          Widget seg(bool on, IconData ic, String t, VoidCallback tap) => Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: on || busy ? null : tap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: br ? 32 : sd ? 26 : cp ? 22 : 34,
                    // 12-05 대표님: 「어느 게 선택인지 헷갈린다」 → 고른 쪽만 초록으로 칠함 (바탕은 옅은 회색)
                    decoration: BoxDecoration(
                      color: sd ? (on ? Colors.white : Colors.transparent) : on ? (dk ? Colors.white.withValues(alpha: 0.28) : kBlue) : Colors.transparent,
                      borderRadius: BorderRadius.circular(sd ? 13 : 9),
                    ),
                    padding: EdgeInsets.symmetric(horizontal: cp ? 3 : 8),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(ic, size: br ? 15 : sd ? 13 : cp ? 10 : 15, color: sd ? (on ? kBlue : Colors.white) : on ? Colors.white : (dk ? Colors.white70 : kSub)),
                      SizedBox(width: cp ? 2 : 5),
                      Flexible(
                        child: Text(t,
                            maxLines: 1,
                            softWrap: false,
                            overflow: cp ? TextOverflow.visible : TextOverflow.ellipsis, // 머리 단추는 「…」 없이 고정 (대표님 11-28)
                            style: TextStyle(fontSize: br ? 13 : sd ? 12.5 : cp ? 10 : 12.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: sd ? (on ? kBlue : Colors.white) : on ? Colors.white : (dk ? Colors.white70 : kSub), letterSpacing: -0.3)),
                      ),
                    ]),
                  ),
                ),
              );
          final row = Row(children: [
              seg(!here, Icons.home_rounded, cp ? '집' : '$homeName 기준', () => setHereChoice(false)),
              seg(here, busy ? Icons.more_horiz_rounded : Icons.my_location_rounded, cp ? '현위치' : br ? '지금 내 위치 기준' : '현위치 기준', () async {
                setState(() => busy = true);
                final ok = await switchToHere();
                if (!mounted) return;
                setState(() => busy = false);
                if (!ok) toast(context, '위치를 찾지 못했어요. 위치 권한을 켜 주세요');
              }),
            ]);
          // 화면 위에 떠 있을 때 글자 밑 노란 두 줄이 생기지 않게 Material 로 감쌈 (대표님 11-28)
          return Material(
            type: MaterialType.transparency,
            child: Container(
            width: br ? double.infinity : sd ? 132 : cp ? 112 : 260,
            padding: EdgeInsets.all(sd ? 2 : cp ? 2 : 3),
            decoration: sd
                ? BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(15))
                : dk
                ? BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white.withValues(alpha: 0.22)))
                : BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE3E6EA))), // 옅은 회색 바탕 + 고른 쪽만 초록 (대표님 12-05), 머리 단추는 3분의 2 크기 (11-28)
            child: row,
          ),
          );
        },
      );
}

/// 기능 화면을 감싸 「우리 단지 / 지금 내 위치」 기준을 바꿔 준다
class HereFrame extends StatefulWidget {
  final String featureId;
  final Complex home;
  final Widget Function(BuildContext, Complex) builder;
  const HereFrame({super.key, required this.featureId, required this.home, required this.builder});

  @override
  State<HereFrame> createState() => _HereFrameState();
}

class _HereFrameState extends State<HereFrame> {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: baseTick,
        builder: (context, _, __) {
          final c = baseFor(widget.home, widget.featureId);
          // 12-12 대표님: 아래에 떠 있던 작은 「집|현위치」 땅콩은 작아서 안 보이고 내용을 가려 거슬림
          // → 위치를 쓰는 화면은 맨 아래에 고정 띠(하단 메뉴보다 낮게)로 늘 두고, 글자도 길게 써서 헷갈리지 않게
          final bottom = MediaQuery.of(context).padding.bottom;
          return Column(children: [
            Expanded(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(padding: MediaQuery.of(context).padding.copyWith(bottom: 0)),
                child: KeyedSubtree(key: ValueKey(c.id), child: widget.builder(context, c)),
              ),
            ),
            Material(
              color: Colors.white,
              child: Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
                padding: EdgeInsets.fromLTRB(kPad, 5, kPad, 5 + bottom),
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: BaseSwitch(home: widget.home, bar: true))),
              ),
            ),
          ]);
        },
      );
}

/// 홈 카드·업종 칸 같은 옆문으로 여는 기능 화면도 아래 「기준 단추」가 붙게 (대표님 11-28)
Future<T?> pushNearby<T>(BuildContext context, String id, Complex c, Widget Function(Complex b) page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (ctx) => featurePage(ctx, id, complex.value ?? c, (_, b) => page(b))));

/// 기능 화면 만들기 — 근처 기능이면 「어디 기준」 틀로 감싼다
Widget featurePage(BuildContext context, String id, Complex c, Widget Function(BuildContext, Complex) build) =>
    kNearbyFeatures.contains(id) ? HereFrame(featureId: id, home: c, builder: build) : build(context, c);
