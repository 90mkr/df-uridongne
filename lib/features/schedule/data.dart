// 일정 자료 (대표님 12-04: 생활 도구 「일정 관리」) — 이 휴대폰에만 저장 (prefs: sched.list)
// 달력에 찍히고, 다가오면 첫 화면 소식 맨 위에 뜹니다 (feature.dart 의 brief).
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/data.dart';
import '../../core/home_widget.dart';

class Sched {
  final int id;
  final String title;
  final DateTime date; // 날짜 (시각 없음)
  final String time; // 'HH:mm' 또는 '' (없음)
  const Sched({required this.id, required this.title, required this.date, this.time = ''});

  Map<String, dynamic> toJson() => {'id': id, 't': title, 'd': '${date.year}-${date.month}-${date.day}', 'tm': time};

  static Sched fromJson(Map j) {
    final p = '${j['d']}'.split('-');
    return Sched(
      id: (j['id'] as num).toInt(),
      title: '${j['t'] ?? ''}',
      date: DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
      time: '${j['tm'] ?? ''}',
    );
  }
}

final schedules = ValueNotifier<List<Sched>>(const []);
bool _schedLoaded = false;

Future<List<Sched>> loadScheds() async {
  if (_schedLoaded) return schedules.value;
  _schedLoaded = true;
  try {
    final s = await prefGet('sched.list');
    if (s != null && s.isNotEmpty) schedules.value = [for (final j in jsonDecode(s) as List) Sched.fromJson(j as Map)];
  } catch (_) {}
  return schedules.value;
}

Future<void> saveScheds(List<Sched> l) async {
  schedules.value = List.unmodifiable(l);
  await prefSet('sched.list', jsonEncode([for (final s in l) s.toJson()]));
  paintWidgets(); // 바탕화면 「일정」 위젯 (12-05)
}

/// 그날의 일정 (시각순)
List<Sched> schedOn(DateTime d) {
  final l = [
    for (final s in schedules.value)
      if (s.date.year == d.year && s.date.month == d.month && s.date.day == d.day) s,
  ];
  l.sort((a, b) => a.time.compareTo(b.time));
  return l;
}

/// 오늘 이후 일정 (날짜순, 같은 날은 시각순)
List<Sched> upcomingScheds(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final l = [for (final s in schedules.value) if (!s.date.isBefore(today)) s];
  l.sort((a, b) {
    final c = a.date.compareTo(b.date);
    return c != 0 ? c : a.time.compareTo(b.time);
  });
  return l;
}
