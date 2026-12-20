// 12-20 대표님: 달력에 음력 · 명절 · 공휴일 · 주요 기념일(이벤트 날)을 기본으로 표시
//  공휴일 빨간 날은 약국 자료와 같은 목록(isHoliday · 대체공휴일·선거일 포함)을 쓰고, 이름만 여기서 붙인다.
import 'package:klc/klc.dart' as klc;

import '../features/anniv/data.dart' show lunarToSolar;
import '../features/pharmacy/data.dart' show isHoliday;

/// 그날 이름표: 공휴일(빨강)인지 · 이름
class KDay {
  final String name;
  final bool holiday; // 쉬는 날 (빨간 날)
  const KDay(this.name, this.holiday);

  /// 달력 칸(좁음)에 쓰는 짧은 이름 — 4글자 넘으면 잘려 보여서
  String get short => _short[name] ?? name;
}

const _short = {
  '크리스마스이브': '이브', '밸런타인데이': '밸런타인', '화이트데이': '화이트', '빼빼로데이': '빼빼로',
  '부처님오신날': '석가탄신', '근로자의 날': '근로자날', '설날 연휴': '연휴', '추석 연휴': '연휴',
  '대체공휴일': '대체휴일', '정월대보름': '대보름', '스승의 날': '스승의날', '성년의 날': '성년의날',
  '국군의 날': '국군의날', '지방선거일': '선거일',
};

String _key(int m, int d) => '$m-$d';

// 양력 공휴일
const _solarHoliday = {
  '1-1': '신정', '3-1': '삼일절', '5-5': '어린이날', '6-6': '현충일',
  '8-15': '광복절', '10-3': '개천절', '10-9': '한글날', '12-25': '성탄절',
};

// 양력 주요 이벤트 날 (쉬지 않음)
const _solarEvent = {
  '2-14': '밸런타인데이', '3-14': '화이트데이', '4-5': '식목일', '5-1': '근로자의 날',
  '5-8': '어버이날', '5-15': '스승의 날', '7-17': '제헌절', '10-1': '국군의 날',
  '10-31': '핼러윈', '11-11': '빼빼로데이', '12-24': '크리스마스이브',
};

// 음력 주요 이벤트 날 (쉬지 않음)
const _lunarEvent = {'1-15': '정월대보름', '5-5': '단오', '7-7': '칠석'};

// 선거일 등 해마다 다른 쉬는 날
const _special = {'2026-06-03': '지방선거일'};

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _lunarCache = <String, (int, int, bool)?>{};

/// 양력 → 음력 (월, 일, 윤달). 바꿀 수 없으면 null
(int, int, bool)? lunarOf(DateTime d) => _lunarCache.putIfAbsent(_ymd(d), () {
      try {
        klc.setSolarDate(d.year, d.month, d.day);
        final s = klc.getLunarIsoFormat(); // 예) 2026-11-02 · 윤달이면 뒤에 표시가 붙음
        final p = s.substring(0, 10).split('-');
        return (int.parse(p[1]), int.parse(p[2]), s.length > 10);
      } catch (_) {
        return null;
      }
    });

/// 칸에 쓰는 짧은 음력 (예: 「11.2」, 윤달 「윤4.1」)
String lunarText(DateTime d) {
  final l = lunarOf(d);
  if (l == null) return '';
  return '${l.$3 ? '윤' : ''}${l.$1}.${l.$2}';
}

final _yearCache = <int, Map<String, KDay>>{};

Map<String, KDay> _year(int y) => _yearCache.putIfAbsent(y, () {
      final out = <String, KDay>{};
      void put(DateTime? d, KDay k) {
        if (d != null) out.putIfAbsent(_ymd(d), () => k);
      }

      // 명절 연휴: 설날·추석은 앞뒤 하루까지
      for (final (m, dd, name) in [(1, 1, '설날'), (8, 15, '추석')]) {
        final day = lunarToSolar(y, m, dd);
        if (day == null) continue;
        put(day, KDay(name, true));
        put(day.subtract(const Duration(days: 1)), KDay('$name 연휴', true));
        put(day.add(const Duration(days: 1)), KDay('$name 연휴', true));
      }
      put(lunarToSolar(y, 4, 8), const KDay('부처님오신날', true));
      _solarHoliday.forEach((k, v) {
        final p = k.split('-');
        put(DateTime(y, int.parse(p[0]), int.parse(p[1])), KDay(v, true));
      });
      _lunarEvent.forEach((k, v) {
        final p = k.split('-');
        put(lunarToSolar(y, int.parse(p[0]), int.parse(p[1])), KDay(v, false));
      });
      _solarEvent.forEach((k, v) {
        final p = k.split('-');
        put(DateTime(y, int.parse(p[0]), int.parse(p[1])), KDay(v, false));
      });
      // 성년의 날: 5월 셋째 월요일
      var may = DateTime(y, 5, 1);
      while (may.weekday != DateTime.monday) {
        may = may.add(const Duration(days: 1));
      }
      put(may.add(const Duration(days: 14)), const KDay('성년의 날', false));
      return out;
    });

/// 그날 명절·공휴일·이벤트 (없으면 null)
KDay? kdayOf(DateTime d) {
  final k = _year(d.year)[_ymd(d)];
  final red = isHoliday(d);
  if (k != null) return k.holiday || !red ? k : KDay(k.name, true);
  if (_special[_ymd(d)] case final s?) return KDay(s, true);
  if (red) {
    // 목록에는 쉬는 날인데 이름이 없으면: 바로 앞 며칠 안에 공휴일이 있으면 대체공휴일
    for (var i = 1; i <= 3; i++) {
      final p = _year(d.year)[_ymd(d.subtract(Duration(days: i)))];
      if (p != null && p.holiday) return const KDay('대체공휴일', true);
    }
    return const KDay('공휴일', true);
  }
  return null;
}

/// 쉬는 날(빨간 날)인가
bool isRedDay(DateTime d) => isHoliday(d) || (kdayOf(d)?.holiday ?? false);
