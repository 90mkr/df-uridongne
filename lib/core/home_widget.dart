// 바탕화면 위젯 ↔ 앱 (안드로이드만, 본부) — 대표님 12-05
//
// 위젯 종류 (안드로이드 쪽 코드는 tool/patch_widget.py 가 자동 제작 때 넣음)
//  ① 니즈콕 바로가기 (4×1) : 어디 가세요? · 버스 · 지하철 · 내 차
//  ② 단지 앞 버스   (4×1) : 자주 타는 버스(없으면 가장 가까운 정류장) 도착
//  ③ 버스·지하철 도착 (4×2) : 버스 정류장 + 가까운 역
//  ④ 내 차 주차     (2×1) : 기둥 사진 (parking/car.dart)
//  ⑤ 일정          (4×2) : 다가오는 일정 (schedule — sched.list 를 위젯이 바로 읽음)
//
// 기능 방은 setWidgetPlan('bus' | 'sub', 값) 으로 위젯에 보일 자료만 넘긴다.
// 위젯의 ↻ 는 안드로이드가 직접 중간 다리(kDataProxy)로 새로 받는다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'keys.dart';

const _ch = MethodChannel('dongne/widget');
Timer? _paint;

/// 위젯을 눌러 앱이 켜졌으면 열 화면 id ('bus' · 'subway' · 'go'), 아니면 null
Future<String?> takeWidgetLaunch() async {
  if (kIsWeb) return null;
  try {
    final v = await _ch.invokeMethod<String>('takeLaunch');
    return (v == null || v.isEmpty) ? null : v;
  } catch (_) {
    return null;
  }
}

/// 앱이 켜져 있는 동안 위젯을 누르면
void onWidgetOpen(void Function(String id) f) {
  if (kIsWeb) return;
  _ch.setMethodCallHandler((call) async {
    if (call.method == 'open' && call.arguments is String) f(call.arguments as String);
    return null;
  });
}

/// 위젯에 보일 자료 한 칸 (서버 백업 대상 아님 — prefSet 대신 바로 저장)
Future<void> setWidgetPlan(String part, Object? value) async {
  if (kIsWeb) return;
  try {
    final sp = await SharedPreferences.getInstance();
    final s = sp.getString('widget.plan');
    final m = <String, dynamic>{};
    if (s != null && s.isNotEmpty) {
      final j = jsonDecode(s);
      if (j is Map) m.addAll(Map<String, dynamic>.from(j));
    }
    m[part] = value;
    m['px'] = kDataProxy;
    await sp.setString('widget.plan', jsonEncode(m));
  } catch (_) {}
  _paint?.cancel();
  _paint = Timer(const Duration(seconds: 2), () => _ch.invokeMethod('paint').catchError((_) => null));
}

/// 위젯 다시 그리기만 (자료는 위젯이 바로 읽는 경우 — 일정 등)
void paintWidgets() {
  if (kIsWeb) return;
  _paint?.cancel();
  _paint = Timer(const Duration(milliseconds: 500), () => _ch.invokeMethod('paint').catchError((_) => null));
}
