// 우리동네 디자인 규칙 (본부 방만 고침)
// ─ 색: 글자·선은 거의 검정(kInk), 강조는 녹색(kBlue, 12-01 파랑→녹색) 한 가지. 줄마다 반복되는 표시는 회색, 녹색은 꼭 짚을 것 하나에만.
// ─ 글꼴: Pretendard. 제목은 굵은 말 + 가는 말을 섞는다 (예: 「동네」 굵게 + 「전화번호부」 가늘게).
// ─ 카드: 흰 바탕 + 둥근 모서리 14 + 1px 옅은 회색 선 + 아주 옅은 그림자(아래로 처지지 않게 고르게).
// ─ 화면 바탕은 아주 옅은 회색(kBg), 카드는 흰색. 테두리는 1px 넘게 쓰지 않는다.
// ─ 아이콘: 가는 선 + 옅은 면 (icons.dart의 LineIcon). 동그라미 안에 넣지 않는다.
import 'package:flutter/material.dart';

const kBlue = Color(0xFF17924F); // 강조 — 12-01 대표님: 파랑 → 네이버 같은 녹색 (이름은 그대로 kBlue)
const kInk = Color(0xFF17181C); // 글자·선
const kSub = Color(0xFF6B6F7A);
const kMute = Color(0xFF9A9EA8);
const kLine = Color(0xFFE1E6EE); // 칸 안 나눔선
const kCardLine = Color(0xFFC4D3CA); // 12-01 대표님: 카드 테두리 — 전(옅음)과 「어디로 가세요?」(진함)의 가운데
const kSoft = Color(0xFFE8F5EE); // 아이콘 옅은 면 (녹색 계열)
const kSoftGreen = Color(0xFFE7F6EE);
const kSoftOrange = Color(0xFFFFEFE3);
const kSoftYellow = Color(0xFFFFF4D6);
const kBg = Colors.white; // 12-01 대표님: 화면 바탕 흰색 (녹색 기운 뺌)
const kAppName = '니즈콕'; // 앱 이름 (11-26 요기콕 → 니즈콕, 11-28 → 우동콕, 11-30 다시 니즈콕 「필요한 걸 콕」 — 「우리동네 콕」 상표가 먼저 있고 발음도 니즈가 쉬움. 앱 고유 번호는 그대로)

const kRadius = 7.0; // 12-01 대표님: 둥글기 전체 반으로 → 「어디로 가세요?」 칸 기준 7로 통일 (안쪽 단추는 5)
const kPad = 20.0; // 휴대폰 화면 양옆 여백

// 12-01 대표님: 그림자는 앞에서 빛이 비치듯 사방에 고르게·옅게 (아래로 두껍게 처지지 않게, 오프셋 없음)
final kShadow = [
  BoxShadow(color: const Color(0xFF14291D).withValues(alpha: 0.08), blurRadius: 8, offset: Offset.zero),
  BoxShadow(color: const Color(0xFF14291D).withValues(alpha: 0.04), blurRadius: 2, offset: Offset.zero),
];

// 홈(단지 홈) 위젯 카드 모양 — 홈만 박스 (12-11 대표님: 위젯이니까)
BoxDecoration homeCardBox({double r = kRadius, Color color = Colors.white, bool shadow = true}) => BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: kCardLine, width: 1),
      boxShadow: shadow ? kShadow : null,
    );

// 지도 위에 뜨는 칸(교통 소식·범례·단추 등) — 12-12 대표님 「안보임 설명글」: 박스를 없애니 지도 위 글이 비쳐 안 보임 → 지도 위만 흰 바탕+옅은 그림자
BoxDecoration floatBox({double r = kRadius}) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: kCardLine, width: 1),
      boxShadow: kShadow,
    );

// 상세 화면 카드 모양 — 12-11 대표님(밤): 「모든 박스 없애세요. 복잡했던 이유가 이거였네」
// 테두리·그림자 없이 바탕만 (흰 화면 위라 사실상 박스 없음). 바탕색을 따로 준 곳(고른 칸 등)만 색이 남음.
BoxDecoration cardBox({double r = kRadius, Color color = Colors.white, bool shadow = true}) => BoxDecoration(
      color: color == Colors.white ? null : color,
      borderRadius: BorderRadius.circular(r),
    );

/// 홈 위젯용: Ink(누르는 물결 카드)는 그림자가 잘려 안 보임 → 바깥에 그림자만 따로 깔아 줌
Widget homeShadowWrap(Widget child, {double r = kRadius}) =>
    DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(r), boxShadow: kShadow), child: child);

/// 상세 화면용: 12-11 박스 없애기 — 그림자 없음
Widget shadowWrap(Widget child, {double r = kRadius}) => child;

// 글자 크기 (작고 촘촘하게, 크기 차이로 위계)
class T {
  static const h1 = TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.25);
  static const h2 = TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.25);
  static const thin = TextStyle(fontWeight: FontWeight.w300);
  static const title = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: -0.3);
  static const body = TextStyle(fontSize: 13, height: 1.4);
  static const small = TextStyle(fontSize: 11.5, color: kSub, height: 1.35);
  static const tiny = TextStyle(fontSize: 10.5, color: kSub, height: 1.3);
}

ThemeData dongneTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Pretendard',
    colorScheme: ColorScheme.fromSeed(seedColor: kBlue, primary: kBlue, surface: Colors.white),
    scaffoldBackgroundColor: kBg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: kBlue.withValues(alpha: 0.04),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: kInk, displayColor: kInk),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      foregroundColor: kInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Pretendard', fontSize: 17, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.3),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: kInk),
    // 12-11 대표님: 화면 바뀔 때 오른쪽에서 미끄러져 들어오지 말고 그 자리에서 빠르게 페이드인.
    // 왼쪽 끝에서 오른쪽으로 밀면 이전 화면(12-10)은 그대로 둠
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeInPlaceTransitions(),
      TargetPlatform.iOS: FadeInPlaceTransitions(),
      TargetPlatform.fuchsia: FadeInPlaceTransitions(),
      TargetPlatform.linux: FadeInPlaceTransitions(),
      TargetPlatform.macOS: FadeInPlaceTransitions(),
      TargetPlatform.windows: FadeInPlaceTransitions(),
    }),
  );
}


/// 그 자리에서 빠른 페이드인 (전환 시간의 앞 절반만 써서 약 0.15초) + 왼쪽 끝 밀어 이전 화면
class FadeInPlaceTransitions extends PageTransitionsBuilder {
  const FadeInPlaceTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final fade = CurvedAnimation(parent: animation, curve: const Interval(0, 0.5, curve: Curves.easeOut), reverseCurve: const Interval(0.5, 1, curve: Curves.easeIn));
    return FadeTransition(
      opacity: fade,
      child: route.isFirst ? child : _EdgeSwipeBack(route: route, child: child),
    );
  }
}

class _EdgeSwipeBack extends StatefulWidget {
  final PageRoute route;
  final Widget child;
  const _EdgeSwipeBack({required this.route, required this.child});
  @override
  State<_EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<_EdgeSwipeBack> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      widget.child,
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: 22,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _dx = 0,
          onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
          onHorizontalDragEnd: (d) {
            if (_dx > 60 || (d.primaryVelocity ?? 0) > 500) {
              if (widget.route.isCurrent) widget.route.navigator?.maybePop();
            }
            _dx = 0;
          },
        ),
      ),
    ]);
  }
}
