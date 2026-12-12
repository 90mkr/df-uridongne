// 편의 도구 1번 — 단위 변환 (12-12 대표님: 「생활 도구에 편의도구 묶음, 한 페이지로」)
// 한 화면에 7가지(길이·무게·온도·넓이·부피·속도·압력). 값 한 칸 + 단위 고르기 → 아래에 나머지 단위가 모두 바로 나옴.
// 참고 앱보다 낫게: 평·근·돈·자 같은 한국 단위, 결과 줄을 누르면 그 단위로 입력 바꾸기, 길게 누르면 값 복사, 마지막 고른 것 기억.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/box_tabs.dart';
import '../../core/data.dart';
import '../../core/theme.dart';

class U {
  final String sym, name;
  final double k; // 기준 단위로 바꾸는 배수 (온도는 따로)
  const U(this.sym, this.name, this.k);
}

class Cat {
  final String name;
  final List<U> units;
  final int base; // 처음 고른 단위
  const Cat(this.name, this.units, this.base);
}

// 기준: m · kg · °C · m² · L · m/s · Pa
const kCats = [
  Cat('길이', [
    U('mm', '밀리미터', 0.001), U('cm', '센티미터', 0.01), U('m', '미터', 1), U('km', '킬로미터', 1000),
    U('in', '인치', 0.0254), U('ft', '피트', 0.3048), U('yd', '야드', 0.9144), U('mi', '마일', 1609.344),
    U('자', '자(척)', 10 / 33), // 30.3cm
  ], 1),
  Cat('무게', [
    U('mg', '밀리그램', 1e-6), U('g', '그램', 0.001), U('kg', '킬로그램', 1), U('t', '톤', 1000),
    U('lb', '파운드', 0.45359237), U('oz', '온스', 0.028349523125),
    U('근', '근(고기 600g)', 0.6), U('돈', '돈(금 3.75g)', 0.00375),
  ], 2),
  Cat('온도', [U('°C', '섭씨', 1), U('°F', '화씨', 1), U('K', '켈빈', 1)], 0),
  Cat('넓이', [
    U('m²', '제곱미터', 1), U('평', '평', 400 / 121), U('cm²', '제곱센티미터', 1e-4), U('km²', '제곱킬로미터', 1e6),
    U('ft²', '제곱피트', 0.09290304), U('ha', '헥타르', 1e4), U('a', '아르', 100), U('acre', '에이커', 4046.8564224),
  ], 0),
  Cat('부피', [
    U('mL', '밀리리터', 0.001), U('L', '리터', 1), U('cc', '시시(cm³)', 0.001), U('m³', '세제곱미터', 1000),
    U('컵', '컵(200mL)', 0.2), U('gal', '갤런(미국)', 3.785411784), U('ft³', '세제곱피트', 28.316846592),
    U('되', '되(1.8L)', 1.8),
  ], 1),
  Cat('속도', [
    U('km/h', '시속 킬로미터', 1 / 3.6), U('m/s', '초속 미터', 1), U('mph', '시속 마일', 0.44704),
    U('knot', '노트', 1852 / 3600), U('Mach', '마하(해면)', 340.29),
  ], 0),
  Cat('압력', [
    U('bar', '바', 1e5), U('psi', '제곱인치당 파운드', 6894.757293168), U('kPa', '킬로파스칼', 1000),
    U('kgf/cm²', '킬로그램힘/cm²', 98066.5), U('hPa', '헥토파스칼', 100), U('Pa', '파스칼', 1),
    U('MPa', '메가파스칼', 1e6), U('atm', '기압', 101325), U('mmHg', '수은주밀리미터', 133.322387415),
  ], 0),
];

double convert(Cat c, U from, U to, double v) {
  if (c.name == '온도') {
    final cel = switch (from.sym) { '°F' => (v - 32) * 5 / 9, 'K' => v - 273.15, _ => v };
    return switch (to.sym) { '°F' => cel * 9 / 5 + 32, 'K' => cel + 273.15, _ => cel };
  }
  return v * from.k / to.k;
}

// 보기 좋게: 큰 수는 천 단위 쉼표, 작은 수는 유효숫자 6자리
String fmt(double v) {
  if (v.isNaN || v.isInfinite) return '-';
  if (v == 0) return '0';
  final a = v.abs();
  if (a >= 1e15 || a < 1e-9) {
    final s = v.toStringAsExponential(4).replaceAll(RegExp(r'\.?0+e'), 'e');
    return s.replaceAll('e+', '×10^').replaceAll('e-', '×10^-');
  }
  String s;
  if (a >= 1e6) {
    s = v.round().toString();
  } else {
    s = double.parse(v.toStringAsPrecision(6)).toString();
    if (s.contains('e')) s = v.toStringAsFixed(10);
    if (s.contains('.')) s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  final neg = s.startsWith('-');
  if (neg) s = s.substring(1);
  final parts = s.split('.');
  final i = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${neg ? '-' : ''}$i${parts.length > 1 ? '.${parts[1]}' : ''}';
}

class UnitPage extends StatefulWidget {
  const UnitPage({super.key});
  @override
  State<UnitPage> createState() => _UnitPageState();
}

class _UnitPageState extends State<UnitPage> {
  int cat = 0;
  final pick = <int>[for (final c in kCats) c.base]; // 분류마다 고른 단위 기억
  final ctl = TextEditingController();
  final focus = FocusNode();

  Cat get c => kCats[cat];
  U get from => c.units[pick[cat]];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final s = await prefGet('handy.unit');
    if (s == null || !mounted) return;
    final p = s.split('|');
    if (p.length < 2) return;
    setState(() {
      cat = (int.tryParse(p[0]) ?? 0).clamp(0, kCats.length - 1);
      for (final (i, x) in p[1].split(',').indexed) {
        if (i < pick.length) pick[i] = (int.tryParse(x) ?? pick[i]).clamp(0, kCats[i].units.length - 1);
      }
    });
  }

  void _save() => prefSet('handy.unit', '$cat|${pick.join(',')}');

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  double? get value {
    final t = ctl.text.replaceAll(',', '').trim();
    if (t.isEmpty || t == '-' || t == '.') return null;
    return double.tryParse(t);
  }

  void _pickUnit() async {
    final i = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(11))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(kPad, 16, kPad, 8),
            child: Text('${c.name} 입력 단위', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 10), children: [
              for (final (i, u) in c.units.indexed)
                InkWell(
                  onTap: () => Navigator.pop(context, i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: kPad, vertical: 12),
                    child: Row(children: [
                      SizedBox(width: 74, child: Text(u.sym, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: i == pick[cat] ? kBlue : kInk))),
                      Expanded(child: Text(u.name, style: const TextStyle(fontSize: 13, color: kSub))),
                      if (i == pick[cat]) const Icon(Icons.check_rounded, size: 18, color: kBlue),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
    if (i != null) {
      setState(() => pick[cat] = i);
      _save();
    }
  }

  // 결과 줄을 누르면 그 값·단위로 입력을 바꿈
  void _swap(int i, double v) {
    setState(() {
      pick[cat] = i;
      ctl.text = fmt(v).replaceAll(',', '');
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return GestureDetector(
      onTap: () => focus.unfocus(),
      behavior: HitTestBehavior.translucent,
      child: ListView(padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 30), children: [
        BoxTabs(
          labels: [for (final c in kCats) c.name],
          on: cat,
          fontSize: 13.5,
          onTap: (i) {
            setState(() => cat = i);
            _save();
          },
        ),
        const SizedBox(height: 16),
        // 값 칸
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: kCardLine),
            boxShadow: kShadow,
          ),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: ctl,
                focusNode: focus,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: kInk),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '값 입력',
                  hintStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: kMute),
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            if (ctl.text.isNotEmpty)
              IconButton(
                onPressed: () => setState(() => ctl.clear()),
                icon: const Icon(Icons.close_rounded, size: 18, color: kMute),
                visualDensity: VisualDensity.compact,
              ),
            Material(
              color: kSoftGreen,
              borderRadius: BorderRadius.circular(5),
              child: InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: _pickUnit,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 9, 9, 9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(from.sym, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kBlue)),
                    const SizedBox(width: 2),
                    const Icon(Icons.expand_more_rounded, size: 18, color: kBlue),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Text(from.name, style: const TextStyle(fontSize: 11.5, color: kMute)),
        ),
        const SizedBox(height: 14),
        // 결과
        if (v == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFF6F8F7), borderRadius: BorderRadius.circular(kRadius)),
            child: const Text('값을 넣으면 나머지 단위가 바로 나와요', style: TextStyle(fontSize: 13, color: kSub)),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(kRadius),
              border: Border.all(color: kCardLine),
              boxShadow: kShadow,
            ),
            child: Column(children: [
              for (final (n, (i, u)) in [for (final e in c.units.indexed) if (e.$1 != pick[cat]) e].indexed) ...[
                if (n > 0) const Divider(height: 1, thickness: 1, color: kLine, indent: 16, endIndent: 16),
                _row(i, u, convert(c, from, u, v)),
              ],
            ]),
          ),
        const SizedBox(height: 12),
        const Text('결과 줄을 누르면 그 단위로 바꿔 넣고, 길게 누르면 값이 복사돼요.', style: TextStyle(fontSize: 11.5, color: kMute, height: 1.4)),
      ]),
    );
  }

  Widget _row(int i, U u, double r) {
    final s = fmt(r);
    return InkWell(
      onTap: () => _swap(i, r),
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: s.replaceAll(',', '')));
        HapticFeedback.lightImpact();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$s ${u.sym} 복사했어요'), duration: const Duration(seconds: 1)));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: [
          SizedBox(width: 62, child: Text(u.sym, maxLines: 1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3))),
          Expanded(child: Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kSub))),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
        ]),
      ),
    );
  }
}
