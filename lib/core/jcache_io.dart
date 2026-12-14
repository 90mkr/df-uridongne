// 휴대폰 저장 (안드로이드·아이폰) — jcache.dart 가 웹이 아닐 때만 씀
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Directory? _dir;

Future<Directory?> _root() async {
  if (_dir != null) return _dir;
  try {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/jcache');
    if (!await d.exists()) await d.create(recursive: true);
    _dir = d;
  } catch (_) {}
  return _dir;
}

/// 저장해 둔 글과 저장한 지 지난 시간 (없으면 null)
Future<(String, Duration)?> diskRead(String key) async {
  try {
    final d = await _root();
    if (d == null) return null;
    final f = File('${d.path}/$key.json');
    if (!await f.exists()) return null;
    final age = DateTime.now().difference(await f.lastModified());
    return (await f.readAsString(), age);
  } catch (_) {
    return null;
  }
}

Future<void> diskWrite(String key, String body) async {
  try {
    final d = await _root();
    if (d == null) return;
    final tmp = File('${d.path}/$key.tmp');
    await tmp.writeAsString(body, flush: true);
    await tmp.rename('${d.path}/$key.json');
  } catch (_) {}
}

/// 오래된 저장 파일 지우기 (다른 동네를 둘러본 자료가 쌓이지 않게)
Future<void> diskPrune(Duration older) async {
  try {
    final d = await _root();
    if (d == null) return;
    final now = DateTime.now();
    await for (final e in d.list()) {
      if (e is File && now.difference(await e.lastModified()) > older) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}
