package PKG

// 따로 돌리는 시험: sed 's/PKG/x/' 후 kotlinc RideCore.kt RideCoreTest.kt → 같은 상황을 test/ride_1224_test.dart 에서도 확인
private fun eq(a: Any?, b: Any?, m: String) { if ("$a" != "$b") throw AssertionError("$m: $a != $b") }

fun sample(): RideCore {
    fun tr(e: String, t0: Long, vararg d: Long) = RTrain(e, LongArray(d.size + 1).also { a -> a[0] = t0; for (i in d.indices) a[i + 1] = a[i] + d[i] * 60 })
    val a = RLeg("인천1호선", "U", "", 0xFF7CA8D5, 0, listOf("센트럴파크", "인천대입구", "동막", "부평"), listOf(tr("박촌", 1000, 2, 3, 4), tr("검단", 1600, 2, 3, 4), tr("검단", 2200, 2, 3, 4)))
    val b = RLeg("1호선", "U", "1호선", 0xFF0052A4, 240, listOf("부평", "부개", "송내"), listOf(tr("의정부", 1700, 3, 2), tr("양주", 1900, 3, 2), tr("소요산", 2600, 3, 2), tr("양주", 3200, 3, 2)))
    return RideCore("송내", listOf(a, b))
}

fun main() {
    var r = sample()
    var s = r.resolve(940); eq(listOf(s.phase, s.leg, s.secs), listOf(0, 0, 60L), "기다림")
    eq(r.picks(), listOf(0, 1), "1540+240=1780 뒤 첫 열차")
    s = r.resolve(1130); eq(listOf(s.phase, s.idx, s.left, s.secs), listOf(1, 1, 2, 410L), "가는 중")
    eq(s.arrive, 1900L + 300, "도착 시각")
    s = r.resolve(1560); eq(listOf(s.phase, s.leg, s.secs), listOf(0, 1, 340L), "갈아타기 기다림")
    s = r.resolve(2200); eq(s.phase, 2, "도착")
    eq(r.alert(1290), null, "두 정거장 전엔 조용")
    eq(r.alert(1310)?.key, "0:0:a", "한 정거장 전"); eq(r.alert(1510)?.key, "0:0:b", "내릴 때")
    // 늦은 열차: 2분 늦게 탔다고 누름
    r.at(0, 0, 1120); eq(r.shift[0], 120L, "2분 늦음"); eq(r.resolve(1130).idx, 0, "아직 첫 역"); eq(r.picks(), listOf(0, 1), "1660+240=1900 딱 맞음")
    r.at(0, 2, 1500); eq(r.resolve(1501).idx, 2, "역 맞추기"); eq(r.picks(), listOf(0, 2), "늦어져 다음 열차로")
    // 놓침
    r = sample(); eq(r.miss(0, 1010), true, "다음 열차"); eq(r.pin[0], 1, "다음 열차 번호"); eq(r.resolve(1010).phase, 0, "다시 기다림")
    // 둘째 구간에서 바로 맞춤 → 앞 구간으로 안 돌아감
    r = sample(); r.at(1, 1, 1500); s = r.resolve(1500); eq(listOf(s.phase, s.leg, s.idx), listOf(1, 1, 1), "둘째 구간")
    // 실시간
    r = sample(); r.at(0, 0, 1000); eq(r.realShift(0, 1, 2, 1180, 1200), 60L, "1분 늦게 출발"); eq(r.realShift(0, 1, 2, 1180, 1500), null, "묵은 값")
    // 끊김
    r = sample(); r.at(0, 0, 3400 - 540 + 60); eq(r.resolve(3500).secs, -1L, "이어 탈 열차 없음")
    println("RideCore 시험 통과")
}
