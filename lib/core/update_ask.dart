// 앱 안 업데이트 알림 (본부, 대표님 12-11)
// 홈 맨 위(머리 줄 바로 아래)에 조그만 한 줄 「새 버전이 있어요 · 업데이트 ›」.
// - 구글 플레이에 「이 휴대폰 판보다 새 판이 있나」를 물어서 있을 때만 보인다 → 이미 업데이트한 사람에겐 안 뜸.
// - 누르면 플레이스토어로 나가지 않고 앱 안에서 뒤로 받는다(구글 공식 「유연한 업데이트」).
//   다 받으면 같은 자리가 「다시 시작하면 새 버전이 적용돼요 · 다시 시작」으로 바뀐다.
// - ✕ 로 닫으면 그 판에 대해서는 다시 안 뜬다(다음 새 판이 나오면 다시 뜸).
// - 안드로이드 앱에서만. 웹(needzkok.com)·아이폰에선 안 보임.
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

import 'data.dart';
import 'theme.dart';

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

enum _St { none, ready, downloading, done }

class UpdateBar extends StatefulWidget {
  const UpdateBar({super.key});
  @override
  State<UpdateBar> createState() => _UpdateBarState();
}

class _UpdateBarState extends State<UpdateBar> {
  static _St _st = _St.none; // 홈을 다시 그려도 상태 유지
  static int _code = 0;
  static bool _checked = false;
  StreamSubscription<InstallStatus>? _sub;

  @override
  void initState() {
    super.initState();
    if (_android && !_checked) _check();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _set(_St s) {
    _st = s;
    if (mounted) setState(() {});
  }

  Future<void> _check() async {
    _checked = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) return _set(_St.done);
      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;
      if (!info.flexibleUpdateAllowed) return;
      _code = info.availableVersionCode ?? 0;
      final closed = int.tryParse(await prefGet('update.closed') ?? '') ?? 0;
      if (_code > 0 && closed == _code) return; // 이 판은 닫아 둠
      _set(_St.ready);
    } catch (_) {
      // 플레이스토어로 설치하지 않은 판(시험용 apk 등)은 여기로 — 조용히 넘어감
    }
  }

  Future<void> _start() async {
    _set(_St.downloading);
    _sub ??= InAppUpdate.installUpdateListener.listen((s) {
      if (s == InstallStatus.downloaded) _set(_St.done);
      if (s == InstallStatus.failed || s == InstallStatus.canceled) _set(_St.ready);
    });
    try {
      final r = await InAppUpdate.startFlexibleUpdate();
      if (r != AppUpdateResult.success) _set(_St.ready); // 사용자가 구글 확인 창에서 취소
    } catch (_) {
      _set(_St.ready);
    }
  }

  Future<void> _restart() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (_) {}
  }

  Future<void> _close() async {
    if (_code > 0) await prefSet('update.closed', '$_code');
    _set(_St.none);
  }

  @override
  Widget build(BuildContext context) {
    if (!_android || _st == _St.none) return const SizedBox.shrink();
    final (String msg, String? btn, VoidCallback? tap) = switch (_st) {
      _St.ready => ('새 버전이 있어요', '업데이트', _start),
      _St.downloading => ('새 버전을 받는 중이에요', null, null),
      _St.done => ('다시 시작하면 새 버전이 적용돼요', '다시 시작', _restart),
      _St.none => ('', null, null),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPad, 6, kPad, 2),
          child: Material(
            color: kSoft,
            borderRadius: BorderRadius.circular(5),
            child: InkWell(
              borderRadius: BorderRadius.circular(5),
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 4, 7),
                child: Row(children: [
                  if (_st == _St.downloading)
                    const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 1.6, color: kBlue))
                  else
                    const Icon(Icons.system_update_alt_rounded, size: 15, color: kBlue),
                  const SizedBox(width: 8),
                  Expanded(child: Text(msg, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kInk))),
                  if (btn != null) ...[
                    Text(btn, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kBlue)),
                    const Icon(Icons.chevron_right_rounded, size: 17, color: kBlue),
                  ],
                  if (_st == _St.ready)
                    InkWell(
                      onTap: _close,
                      customBorder: const CircleBorder(),
                      child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close_rounded, size: 15, color: kMute)),
                    )
                  else
                    const SizedBox(width: 8),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
