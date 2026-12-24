package PKG

// 지하철 「가는 중」 셈 (대표님 12-24) — lib/features/subway/ride.dart 의 Ride 와 똑같은 규칙. 한쪽을 고치면 둘 다 고칠 것.
// 안드로이드 부품을 쓰지 않아 따로 시험할 수 있음 (tool/ride/RideCoreTest.kt)
class RTrain(val end: String, val t: LongArray)

class RLeg(val line: String, val ud: String, val rt: String, val color: Long, val gap: Long, val stops: List<String>, val trains: List<RTrain>) {
    val last get() = stops.size - 1
}

// phase: 0 기다림 · 1 가는 중 · 2 도착
class RNow(val phase: Int, val leg: Int, val idx: Int, val left: Int, val secs: Long, val total: Long, val arrive: Long)

// 알릴 것: key 는 한 번만 울리려고 기억하는 이름
class RAlert(val key: String, val title: String, val body: String)

class RideCore(val to: String, val legs: List<RLeg>) {
    var from = 0
    val pin = HashMap<Int, Int>()
    val shift = HashMap<Int, Long>()
    var conf = 0L

    fun time(i: Int, k: Int, j: Int): Long = legs[i].trains[k].t[j] + (shift[i] ?: 0L)

    fun picks(): List<Int> {
        val out = ArrayList<Int>()
        var ready = 0L
        for (i in legs.indices) {
            val tr = legs[i].trains
            if (tr.isEmpty()) return out
            var k = pin[i] ?: -1
            if (k < 0) k = if (i <= from) 0 else tr.indexOfFirst { it.t[0] >= ready }
            if (k < 0) return out
            k = k.coerceIn(0, tr.size - 1)
            out.add(k)
            ready = time(i, k, legs[i].last) + (if (i + 1 < legs.size) legs[i + 1].gap else 0L)
        }
        return out
    }

    fun resolve(now: Long): RNow {
        val p = picks()
        val end = if (p.isEmpty()) now else time(p.size - 1, p.last(), legs[p.size - 1].last)
        for (i in from until p.size) {
            val n = legs[i].last
            val dep = time(i, p[i], 0)
            if (now < dep) return RNow(0, i, 0, n, dep - now, maxOf(0L, end - now), end)
            val arr = time(i, p[i], n)
            if (now < arr) {
                var j = 0
                while (j + 1 < n && time(i, p[i], j + 1) <= now) j++
                return RNow(1, i, j, n - j, arr - now, maxOf(0L, end - now), end)
            }
        }
        if (p.size < legs.size) return RNow(0, p.size, 0, legs[p.size].last, -1, -1, 0)
        return RNow(2, legs.size - 1, legs.last().last, 0, 0, 0, end)
    }

    private fun clearAfter(i: Int) {
        pin.keys.removeAll { it > i }
        shift.keys.removeAll { it > i }
    }

    fun at(i: Int, j: Int, now: Long) {
        val tr = legs[i].trains
        if (tr.isEmpty()) return
        val cur = resolve(now)
        val p = picks()
        var k = 0
        if (j > 0 && cur.phase == 1 && cur.leg == i && i < p.size) {
            k = p[i]
        } else {
            for (x in 1 until tr.size) if (Math.abs(tr[x].t[j] - now) < Math.abs(tr[k].t[j] - now)) k = x
        }
        from = i
        pin[i] = k
        shift[i] = now - tr[k].t[j]
        clearAfter(i)
        conf = now
    }

    fun miss(i: Int, now: Long): Boolean {
        val tr = legs[i].trains
        val p = picks()
        val cur = if (i < p.size) p[i] else -1
        for (x in cur + 1 until tr.size) if (tr[x].t[0] >= now) {
            from = i
            pin[i] = x
            shift.remove(i)
            clearAfter(i)
            conf = 0
            return true
        }
        return false
    }

    // 지금 울려야 할 것 (내리기 한 정거장 전 · 내릴 역 도착). 이미 지난 구간 것은 내지 않음
    fun alert(now: Long): RAlert? {
        val s = resolve(now)
        val i = s.leg
        val fin = i == legs.size - 1
        if (s.phase == 1) {
            val stop = stn(legs[i].stops.last())
            val key = "$i:${pin[i] ?: picks()[i]}"
            val next = if (fin) "" else " (${legs[i + 1].line} 갈아타기)"
            if (s.secs <= 35) return RAlert("$key:b", "이번 역은 ${stop}이에요$next", if (fin) "지금 내리세요" else "지금 내려서 ${legs[i + 1].line} 타는 곳으로 가세요")
            if (s.left <= 1) return RAlert("$key:a", "다음 역이 ${stop}이에요$next", "내릴 준비 하세요 · " + (if (s.secs < 60) "곧 도착" else "약 ${leftMin(s.secs)} 뒤 도착"))
        }
        return null
    }

    // ---- 실시간 열차 위치 (서울시) 로 맞추기 ----
    // 역 번호 c 에서 본 상태(st: 0 진입 1 도착 2 출발 3 전역출발)와 그때(at) → 이 구간을 얼마나 밀어야 하나. 못 믿을 값이면 null
    fun realShift(i: Int, c: Int, st: Int, at: Long, now: Long): Long? {
        if (c < 0 || c > legs[i].last || now - at > 180 || at - now > 60) return null
        val k = picks().getOrNull(i) ?: return null
        val t = legs[i].trains[k].t
        val s = when (st) {
            0 -> at + 40 - t[c]
            1 -> at + 20 - t[c]
            2 -> at - t[c]
            3 -> if (c == 0) return null else at - t[c - 1]
            else -> return null
        }
        return if (Math.abs(s - (shift[i] ?: 0L)) > 600) null else s
    }

    companion object {
        fun stn(s: String) = if (s.endsWith("역")) s else s + "역"
        fun leftMin(s: Long) = if (s < 60) "1분 안" else if (s >= 3600) "${s / 3600}시간 ${s % 3600 / 60}분" else "${s / 60}분"
        fun norm(s: String): String {
            val n = s.replace(Regex("\\(.*?\\)"), "").replace(Regex("[\\s.·]"), "").trim()
            return if (n.length > 2 && n.endsWith("역")) n.dropLast(1) else n
        }
    }
}
