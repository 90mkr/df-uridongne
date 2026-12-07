// 동네 전화번호부 — 「찾는 가게가 없나요?」 (대표님 12-07)
// 목록 맨 위 한 줄 → 이 화면: 안 나오는 이유 + 「이웃이 알려 주기」 · 「사장님이 직접 등록」
// 이웃 알림은 dn_reqs 에 kind fix · sid new (지금 규칙 그대로 됨, 주차장 「알려 주기」와 같은 방식)
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/data.dart';
import '../../core/fb.dart';
import '../../core/icons.dart';
import '../../core/kk.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import 'shop_sheet.dart';

void openMissing(BuildContext context, Complex c, {String? cat}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MissingPage(complex: c, cat: cat)));

// 목록 맨 위 한 줄 (잘 보이게, 그러나 한 줄만)
class MissingBar extends StatelessWidget {
  final Complex complex;
  final String? cat;
  const MissingBar({super.key, required this.complex, this.cat});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 360;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => openMissing(context, complex, cat: cat),
        child: Container(
          height: 44,
          padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
          child: Row(children: [
            const LineIcon('search', size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: '찾는 가게가 없나요?', style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                  if (!narrow) const TextSpan(text: '  이유와 등록 방법', style: TextStyle(color: kSub)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, letterSpacing: -0.2),
              ),
            ),
            const Text('알려 주기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue)),
            const Icon(Icons.chevron_right_rounded, size: 18, color: kBlue),
          ]),
        ),
      ),
    );
  }
}

class MissingPage extends StatelessWidget {
  final Complex complex;
  final String? cat;
  const MissingPage({super.key, required this.complex, this.cat});

  static const _why = [
    ('새로 연 가게', '공공 자료는 몇 달에 한 번 바뀌어서 최근에 연 가게는 늦게 들어와요.'),
    ('다른 업종으로 신고된 가게', '사업자 등록 업종이 실제와 다르면 다른 칸에 들어가 있을 수 있어요. 위 검색(돋보기)으로 이름을 찾아보세요.'),
    ('이름이 다르게 올라간 가게', '간판 이름과 등록 이름이 다르면 찾기 어렵고, 전화번호도 못 붙일 때가 있어요.'),
    ('가게가 아주 많은 동네', '음식점처럼 많은 업종은 가까운 곳부터 보여 드려서, 멀리 있는 가게는 빠질 수 있어요.'),
  ];

  @override
  Widget build(BuildContext context) => DetailPage(
        title: '찾는 가게가 없나요?',
        body: ListView(padding: const EdgeInsets.fromLTRB(kPad, 18, kPad, 30), children: [
          const Text('목록에 없는 가게도 올릴 수 있어요.', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.3)),
          const SizedBox(height: 4),
          const Text('알려 주시면 확인한 뒤 이웃 모두가 볼 수 있게 올려 드려요.', style: TextStyle(fontSize: 12.5, color: kSub, height: 1.4)),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _Pick(
                  icon: 'search',
                  title: '이웃이 알려 주기',
                  desc: '자주 가는 가게가 없으면\n이름과 위치만 알려 주세요.',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MissForm(complex: complex, cat: cat))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Pick(
                  icon: 'owner',
                  title: '사장님 직접 등록',
                  desc: '영업시간·소개까지\n무료로 올려 드려요.',
                  onTap: () => openOwnerForm(context, complex, cat: cat),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 26),
          const Text('왜 안 나오나요?', style: T.h2),
          const SizedBox(height: 10),
          for (var i = 0; i < _why.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 20, child: Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kMute, height: 1.4))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_why[i].$1, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.4)),
                    const SizedBox(height: 1),
                    Text(_why[i].$2, style: const TextStyle(fontSize: 12, color: kSub, height: 1.4)),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: const Color(0xFFF6F7F9), borderRadius: BorderRadius.circular(5)),
            child: const Text('가게 정보가 틀렸다면 그 가게를 누른 뒤 「정보 수정 신고」로 알려 주세요.', style: TextStyle(fontSize: 11.5, color: kSub, height: 1.4)),
          ),
        ]),
      );
}

class _Pick extends StatelessWidget {
  final String icon, title, desc;
  final VoidCallback onTap;
  const _Pick({required this.icon, required this.title, required this.desc, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 14, 12, 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRadius), border: Border.all(color: kCardLine), boxShadow: kShadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LineIcon(icon, size: 30),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
              const SizedBox(height: 3),
              Text(desc, style: const TextStyle(fontSize: 11.5, color: kSub, height: 1.4)),
              const Spacer(),
              const SizedBox(height: 10),
              const Row(children: [
                Text('바로 가기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kBlue)),
                Icon(Icons.chevron_right_rounded, size: 16, color: kBlue),
              ]),
            ]),
          ),
        ),
      );
}

// ---------------- 이웃이 알려 주기 ----------------
class MissForm extends StatefulWidget {
  final Complex complex;
  final String? cat;
  const MissForm({super.key, required this.complex, this.cat});
  @override
  State<MissForm> createState() => _MissFormState();
}

class _MissFormState extends State<MissForm> {
  final name = TextEditingController();
  final addr = TextEditingController();
  final tel = TextEditingController();
  final text = TextEditingController();
  final contact = TextEditingController();
  late String cat = widget.cat ?? '';
  bool sending = false;
  // 카카오 장소 후보 (화면에만 보여 주고, 고르면 장소 번호만 보냄 — 카카오 정책)
  Timer? _t;
  List<Map> cands = const [];
  Map? picked;

  @override
  void initState() {
    super.initState();
    name.addListener(_typed);
  }

  @override
  void dispose() {
    _t?.cancel();
    name.removeListener(_typed);
    super.dispose();
  }

  String _last = '';
  void _typed() {
    final q = name.text.trim();
    if (q == _last) return;
    _last = q;
    if (picked != null && q != '${picked!['place_name']}') setState(() => picked = null);
    _t?.cancel();
    if (q.length < 2) {
      if (cands.isNotEmpty) setState(() => cands = const []);
      return;
    }
    _t = Timer(const Duration(milliseconds: 450), () async {
      final c = widget.complex;
      final r = await kkAll('keyword', {'query': q, 'x': '${c.lng}', 'y': '${c.lat}', 'radius': '5000', 'sort': 'distance'}, pages: 1);
      if (!mounted || name.text.trim() != q || picked != null) return;
      setState(() => cands = r.take(5).toList());
    });
  }

  void _pick(Map d) {
    setState(() {
      picked = d;
      cands = const [];
      _last = '${d['place_name']}';
      name.text = _last;
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _send() async {
    if (name.text.trim().isEmpty) return toast(context, '가게 이름을 적어 주세요');
    if (picked == null && addr.text.trim().isEmpty) return toast(context, '대략적인 위치를 적어 주세요');
    setState(() => sending = true);
    final kid = picked == null ? '' : '${picked!['id'] ?? ''}';
    final ok = await sendRequest({
      'kind': 'fix',
      'sid': kid.isEmpty ? 'new' : 'new_$kid',
      'sname': name.text.trim(),
      'area': widget.complex.areaId,
      'items': ['목록에 없는 가게'],
      if (cat.isNotEmpty) 'cat': cat,
      if (addr.text.trim().isNotEmpty) 'addr': addr.text.trim(),
      if (tel.text.trim().isNotEmpty) 'tel': tel.text.trim(),
      'text': text.text.trim(),
      'contact': contact.text.trim(),
    });
    if (!mounted) return;
    setState(() => sending = false);
    toast(context, ok ? '알려 주셔서 고마워요. 확인한 뒤 올려 둘게요' : '보내지 못했어요. 잠시 뒤 다시 해 주세요');
    if (ok) Navigator.pop(context);
  }

  String _addrOf(Map d) => '${d['road_address_name'] ?? ''}'.isNotEmpty ? '${d['road_address_name']}' : '${d['address_name'] ?? ''}';

  Widget _cands() => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: cardBox(shadow: false),
        child: Column(children: [
          for (var i = 0; i < cands.length; i++)
            InkWell(
              onTap: () => _pick(cands[i]),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: kLine))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${cands[i]['place_name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      Text(_addrOf(cands[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.tiny),
                    ]),
                  ),
                  const Text('이 가게', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kBlue)),
                ]),
              ),
            ),
        ]),
      );

  Widget _picked() => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
        decoration: cardBox(shadow: false),
        child: Row(children: [
          const Icon(Icons.check_rounded, size: 17, color: kBlue),
          const SizedBox(width: 6),
          Expanded(child: Text('선택한 가게 · ${_addrOf(picked!)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kSub))),
          InkWell(onTap: () => setState(() => picked = null), child: const Padding(padding: EdgeInsets.all(6), child: Text('취소', style: TextStyle(fontSize: 11.5, color: kMute)))),
        ]),
      );

  @override
  Widget build(BuildContext context) => FormPage(
        title: '없는 가게 알려 주기',
        lead: '가게 이름을 적으면 지도에 있는 가게를 찾아 드려요.\n지도에도 없는 가게라면 위치만 적어 주세요.',
        button: '보내기',
        sending: sending,
        onSend: _send,
        children: [
          Field('가게 이름', name, need: true, max: 40),
          if (picked != null) _picked() else if (cands.isNotEmpty) _cands(),
          const Text('업종', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in kCats) ChoiceChipBox(c.name, on: cat == c.id, onTap: () => setState(() => cat = cat == c.id ? '' : c.id)),
          ]),
          const SizedBox(height: 16),
          if (picked == null) ...[
            Field('위치', addr, need: true, hint: '예) ○○마트 옆 상가 1층, 송도동 ○○번지', max: 100),
            Field('전화번호 (아시면)', tel, type: TextInputType.phone, max: 20),
          ],
          Field('한마디 (선택)', text, hint: '예) 30년 된 동네 수선집이에요', lines: 2, max: 300),
          Field('연락처 (선택)', contact, hint: '확인이 필요할 때만 연락드려요 (공개 안 됨)', max: 60),
        ],
      );
}
