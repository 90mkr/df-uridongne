// 가게 공유하기 (12-16 대표님) — 휴대폰 공유 창(카톡·문자 등)으로 가게 이름·전화·주소와 링크를 보냄.
// 링크는 needzkok.com/shop.html (웹에서 바로 열리는 가게 한 장 + 니즈콕 받기). 앱으로 바로 여는 연결은 다음 단계.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data.dart' show kSiteUrl;
import '../../core/ui.dart';
import 'data.dart';

String shopShareUrl(Shop s) {
  final cat = s.sub.isNotEmpty ? s.sub : (s.cats.isEmpty ? '' : catOf(s.cats.first).name);
  final kid = s.kakaoId.isNotEmpty ? s.kakaoId : (RegExp(r'^\d+$').hasMatch(s.id) ? s.id : '');
  final q = <String, String>{
    'n': s.name,
    if (cat.isNotEmpty) 'c': cat,
    if (s.phone.isNotEmpty) 't': s.phone,
    if (s.addr.isNotEmpty) 'a': s.addr,
    if (kid.isNotEmpty) 'k': kid,
    'y': s.lat.toStringAsFixed(5),
    'x': s.lng.toStringAsFixed(5),
  };
  return '${kSiteUrl}shop.html?${Uri(queryParameters: q).query}';
}

String shopShareText(Shop s) {
  final cat = s.sub.isNotEmpty ? s.sub : (s.cats.isEmpty ? '' : catOf(s.cats.first).name);
  return [
    '[${s.name}]${cat.isEmpty ? '' : ' $cat'}',
    if (s.phone.isNotEmpty) '전화 ${s.phone}',
    if (s.addr.isNotEmpty) s.addr,
    '',
    '니즈콕에서 보기 ${shopShareUrl(s)}',
  ].join('\n');
}

Future<void> shareShop(BuildContext context, Shop s) async {
  final text = shopShareText(s);
  // PC 브라우저는 공유 창이 없어 메일 창이 뜨므로 복사로
  final wide = kIsWeb && MediaQuery.of(context).size.width >= 700;
  if (!wide) {
    try {
      await Share.share(text, subject: s.name);
      return;
    } catch (_) {}
  }
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, '가게 정보와 링크를 복사했어요. 카톡에 붙여 넣으세요');
}
