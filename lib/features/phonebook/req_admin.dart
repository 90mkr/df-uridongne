// 받은 가게 신청 (관리자) — 대표님 12-07
// dn_reqs 를 한 줄씩 촘촘히: 없는 가게 알림 · 사장님 등록 · 정보 수정 신고 · 주차장 알림
// [올리기] → dn_owned/n_<신청번호> 에 add:true 로 넣으면 전화번호부에 바로 나옴 (좌표는 저장 안 함, 보여 줄 때 찾음)
// [사장님 표시] → 이미 있는 가게(sid)에 사장님 직접 관리 표시
import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:flutter/material.dart';

import '../../core/fb.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'data.dart';
import '../../core/back_nav.dart';

void openReqAdmin(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReqAdminPage()));

class ReqAdminPage extends StatefulWidget {
  const ReqAdminPage({super.key});
  @override
  State<ReqAdminPage> createState() => _ReqAdminPageState();
}

class _ReqAdminPageState extends State<ReqAdminPage> {
  List<fs.QueryDocumentSnapshot<Map<String, dynamic>>>? all;
  bool done = false; // false: 새 신청 · true: 처리한 것

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final q = await db.collection('dn_reqs').orderBy('at', descending: true).limit(300).get();
      if (mounted) setState(() => all = q.docs);
    } catch (_) {
      if (mounted) setState(() => all = []);
    }
  }

  String _kind(Map d) {
    final sid = '${d['sid'] ?? ''}';
    if (d['kind'] == 'owner') return sid.isEmpty ? '사장님 새 등록' : '사장님 정보';
    if (d['cat'] == 'parking') return '주차장';
    if (sid.startsWith('new')) return '없는 가게';
    return '정보 수정';
  }

  bool _canAdd(Map d) {
    final sid = '${d['sid'] ?? ''}';
    return d['cat'] != 'parking' && ((d['kind'] == 'owner' && sid.isEmpty) || (d['kind'] == 'fix' && sid.startsWith('new')));
  }

  Future<void> _setDone(fs.DocumentReference r, [String st = 'done']) => r.update({'st': st});

  Future<void> _add(fs.QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data();
    var cat = '${d['cat'] ?? ''}';
    if (cat.isEmpty) {
      final c = await showSheet<String>(
          context,
          (ctx) => Padding(
                padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 20),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('업종을 골라 주세요', style: T.h2),
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final k in kCats) ChoiceChipBox(k.name, on: false, onTap: () => Navigator.pop(ctx, k.id))]),
                ]),
              ));
      if (c == null) return;
      cat = c;
    }
    final sid = '${d['sid'] ?? ''}';
    final kid = sid.startsWith('new_') ? sid.substring(4) : '';
    try {
      await db.collection('dn_owned').doc('n_${doc.id}').set({
        'add': true,
        'area': '${d['area'] ?? ''}',
        'n': '${d['sname'] ?? ''}',
        'cat': cat,
        'a': '${d['addr'] ?? ''}',
        't': '${d['tel'] ?? ''}',
        'kid': kid,
        'h': '${d['hours'] ?? ''}',
        'x': d['kind'] == 'owner' ? '${d['text'] ?? ''}' : '',
        'owner': d['kind'] == 'owner',
        'req': doc.id,
        'at': fs.FieldValue.serverTimestamp(),
      });
      await _setDone(doc.reference);
      if (mounted) toast(context, '동네 가게에 올렸어요');
    } catch (_) {
      if (mounted) toast(context, '올리지 못했어요. 관리자로 로그인했는지 확인해 주세요');
    }
    _load();
  }

  Future<void> _owner(fs.QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data();
    try {
      await db.collection('dn_owned').doc('${d['sid']}').set({'area': '${d['area'] ?? ''}', 'at': fs.FieldValue.serverTimestamp()}, fs.SetOptions(merge: true));
      await _setDone(doc.reference);
      if (mounted) toast(context, '사장님 직접 관리 표시를 켰어요');
    } catch (_) {
      if (mounted) toast(context, '처리하지 못했어요');
    }
    _load();
  }

  Future<void> _del(fs.QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('이 신청을 지울까요?'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('아니요')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('지우기'))],
      ),
    );
    if (ok != true) return;
    await doc.reference.delete();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = [for (final d in all ?? const <fs.QueryDocumentSnapshot<Map<String, dynamic>>>[]) if ((d.data()['st'] == 'new') != done) d];
    final nNew = (all ?? const []).where((d) => d.data()['st'] == 'new').length;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation: 0, automaticallyImplyLeading: false, titleSpacing: 0, title: PillHead('받은 가게 신청'),),
      body: Column(children: [
        // 위 탭 (가는 선)
        Container(
          height: 38,
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
          child: Row(children: [
            _tab('새 신청 $nNew', !done, () => setState(() => done = false)),
            _tab('처리한 것', done, () => setState(() => done = true)),
          ]),
        ),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator(color: kBlue))
              : list.isEmpty
                  ? Center(child: Text(done ? '처리한 신청이 없어요' : '새 신청이 없어요', style: T.small))
                  : RefreshIndicator(
                      color: kBlue,
                      onRefresh: _load,
                      child: ListView.builder(itemCount: list.length, itemBuilder: (_, i) => _row(list[i])),
                    ),
        ),
      ]),
    );
  }

  Widget _tab(String t, bool on, VoidCallback f) => InkWell(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? kInk : Colors.transparent, width: 1))),
          child: Text(t, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w500, color: on ? kInk : kSub)),
        ),
      );

  // 한 줄 한 건, 촘촘하게 (프리스케줄러식)
  Widget _row(fs.QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final at = (d['at'] as fs.Timestamp?)?.toDate();
    final when = at == null ? '' : '${at.month}/${at.day} ${at.hour}:${at.minute.toString().padLeft(2, '0')}';
    final cat = '${d['cat'] ?? ''}';
    final catName = cat.isEmpty || cat == 'parking' ? '' : catOf(cat).name;
    final items = (d['items'] as List? ?? const []).join(', ');
    final info = [
      if (catName.isNotEmpty) catName,
      if ('${d['addr'] ?? ''}'.isNotEmpty) '${d['addr']}',
      if ('${d['tel'] ?? ''}'.isNotEmpty) '${d['tel']}',
      if ('${d['sid'] ?? ''}'.startsWith('new_')) '지도에서 고름',
      if (items.isNotEmpty && !'${d['sid'] ?? ''}'.startsWith('new')) items,
    ].join(' · ');
    final memo = [
      if ('${d['text'] ?? ''}'.isNotEmpty) '${d['text']}',
      if ('${d['hours'] ?? ''}'.isNotEmpty) '영업 ${d['hours']}',
      if ('${d['owner'] ?? ''}'.isNotEmpty) '대표 ${d['owner']}',
    ].join(' · ');
    final contact = '${d['contact'] ?? ''}';
    final isNew = d['st'] == 'new';
    final sid = '${d['sid'] ?? ''}';
    return Container(
      padding: const EdgeInsets.fromLTRB(kPad, 9, 12, 9),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 74, child: Text(_kind(d), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kSub))),
          Expanded(child: Text('${d['sname'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800))),
          Text(when, style: T.tiny),
        ]),
        if (info.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 74, top: 2), child: Text(info, style: const TextStyle(fontSize: 12, color: kSub, height: 1.35))),
        if (memo.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 74, top: 2), child: Text(memo, style: const TextStyle(fontSize: 12, color: kInk, height: 1.35))),
        Padding(
          padding: const EdgeInsets.only(left: 74, top: 6),
          child: Row(children: [
            if (contact.isNotEmpty)
              Expanded(
                child: InkWell(
                  onTap: () => callTel(contact),
                  child: Text('연락처 $contact', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBlue, decoration: TextDecoration.underline)),
                ),
              )
            else
              const Spacer(),
            if (isNew && _canAdd(d)) _btn('올리기', true, () => _add(doc)),
            if (isNew && d['kind'] == 'owner' && sid.isNotEmpty) _btn('사장님 표시', true, () => _owner(doc)),
            if (isNew) _btn('처리함', false, () async {
              await _setDone(doc.reference);
              _load();
            }),
            if (!isNew) _btn('되돌리기', false, () async {
              await _setDone(doc.reference, 'new');
              _load();
            }),
            _btn('지우기', false, () => _del(doc)),
          ]),
        ),
      ]),
    );
  }

  Widget _btn(String t, bool primary, VoidCallback f) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: InkWell(
          onTap: f,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: primary ? kBlue : Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: primary ? kBlue : kCardLine)),
            child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: primary ? Colors.white : kInk)),
          ),
        ),
      );
}
