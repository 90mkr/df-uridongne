package PKG

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

// 지하철 「가는 중」 고정 알림 (대표님 12-24 「카카오처럼 알림으로」)
//  - 이용자가 앱에서 「지하철 안내 시작」을 눌렀을 때만 켜지고, 도착하거나 「끝내기」를 누르면 바로 꺼진다.
//  - 위치(GPS)를 쓰지 않는다. 시간표 + 이용자가 누른 「탔어요」 + (서울 노선) 공공 실시간 도착 정보로만 셈한다.
//  - 앱을 밀어서 꺼도 혼자 돈다 (셈은 RideCore).
class RideService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val net = Executors.newSingleThreadExecutor()
    private var core: RideCore? = null
    private var api = ""
    private var lock: PowerManager.WakeLock? = null
    private var shown = ""
    private var doneAt = 0L
    private var began = 0L
    private var polledAt = 0L
    private var tno = "" // 찾은 열차 번호 (실시간)
    private var tnoConf = 0L // 그 열차를 찾을 때의 「탔어요」 시각
    private var realAt = 0L // 실시간으로 마지막에 맞춘 때

    private val tick = object : Runnable {
        override fun run() {
            step()
            if (core != null) main.postDelayed(this, 5000)
        }
    }

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        channels(this)
        val act = intent?.action ?: ""
        if (core == null || act == START) {
            val s = load(this)
            core = s?.let { try { parse(it) } catch (e: Exception) { null } }
            api = try { JSONObject(s ?: "{}").optString("api") } catch (e: Exception) { "" }
            shown = ""
            doneAt = 0
            tno = ""
            realAt = 0
            began = now()
        }
        // 앞에 띄우는 서비스로 켜면 5초 안에 알림을 꼭 띄워야 함 (안 띄우면 앱이 죽음)
        val n = build() ?: Notification.Builder(this, CH).setSmallIcon(R.drawable.df_ride_ic).setContentTitle("지하철 안내").build()
        try {
            if (Build.VERSION.SDK_INT >= 34) startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE) else startForeground(ID, n)
        } catch (e: Exception) {
            finish()
            return START_NOT_STICKY
        }
        val c = core
        if (c == null || act == STOP) {
            nm(this).cancel(ID + 1) // 직접 끝내면 「다음 역이에요」 알림도 함께 지움 (12-31 가상 휴대폰 시험에서 남아 있었음)
            finish()
            return START_NOT_STICKY
        }
        val i = intent?.getIntExtra("i", 0) ?: 0
        val j = intent?.getIntExtra("j", 0) ?: 0
        when (act) {
            AT -> if (i in c.legs.indices && j in c.legs[i].stops.indices) c.at(i, j, now())
            MISS -> if (i in c.legs.indices) c.miss(i, now())
            SET -> load(this)?.let { try { val f = parse(it); c.from = f.from; c.conf = f.conf; c.pin.clear(); c.pin.putAll(f.pin); c.shift.clear(); c.shift.putAll(f.shift) } catch (e: Exception) {} }
        }
        if (act == AT || act == MISS || act == SET) {
            tno = ""
            realAt = 0
            polledAt = 0
            doneAt = 0
            save()
        }
        if (lock == null) {
            lock = (getSystemService(Context.POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "needzkok:ride").apply { setReferenceCounted(false); acquire(5 * 3600 * 1000L) }
        }
        main.removeCallbacks(tick)
        main.post(tick)
        return START_STICKY
    }

    private fun step() {
        val c = core ?: return
        val t = now()
        val s = c.resolve(t)
        if (t - began > 5 * 3600) return finish()
        // 같은 알림은 한 번만. 시각을 다시 맞춰 아직 멀어졌으면 잊었다가 그때 다시 울림 (내릴 때를 놓치지 않게)
        val a = c.alert(t)
        val sp = prefs(this)
        val last = sp.getString("fired", "") ?: ""
        if ((a?.key ?: "") != last) {
            sp.edit().putString("fired", a?.key ?: "").apply()
            if (a != null) ring(a)
        }
        if (s.phase == 2) {
            if (doneAt == 0L) doneAt = t
            if (t - doneAt > 90) return finish()
        }
        val key = text(c, s).toString() + "|" + c.from + "|" + bar(c, s) / 30
        if (key != shown) {
            shown = key
            build()?.let { nm(this).notify(ID, it) }
        }
        poll(c, s, t)
    }

    private fun finish() {
        core = null
        main.removeCallbacks(tick)
        clear(this)
        lock?.let { try { if (it.isHeld) it.release() } catch (e: Exception) {} }
        lock = null
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        main.removeCallbacks(tick)
        lock?.let { try { if (it.isHeld) it.release() } catch (e: Exception) {} }
        net.shutdownNow()
        super.onDestroy()
    }

    // ---- 글 ----
    // (제목, 내용, 상태줄 짧은 글)
    private fun text(c: RideCore, s: RNow): Triple<String, String, String> {
        val l = c.legs[s.leg]
        val fin = s.leg == c.legs.size - 1
        val stop = RideCore.stn(l.stops.last())
        val goal = if (fin) "" else " · ${RideCore.stn(c.to)}까지 ${RideCore.leftMin(s.total)}"
        return when (s.phase) {
            0 -> {
                if (s.secs < 0) return Triple("${RideCore.stn(l.stops[0])}에서 이어 탈 열차가 없어요", "오늘 ${l.line} 열차가 끝났어요", "열차 없음")
                val k = c.picks()[s.leg]
                val tr = l.trains[k]
                // 시간표가 없는 노선: 몇 시 열차라고 말하지 않음
                if (tr.end.isEmpty()) return Triple("${RideCore.stn(l.stops[0])} · ${l.line} 타는 곳", "열차에 타면 「지금 탔어요」를 눌러 주세요 · ${stop}까지 ${s.left}정거장", "타는 곳")
                val hm = SimpleDateFormat("HH:mm", Locale.KOREA).apply { timeZone = TimeZone.getTimeZone("Asia/Seoul") }.format((tr.t[0] + (c.shift[s.leg] ?: 0L)) * 1000)
                Triple(
                    "${RideCore.stn(l.stops[0])} $hm 열차 · ${if (s.secs < 60) "곧 출발" else RideCore.leftMin(s.secs) + " 뒤"}",
                    "${l.line} ${tr.end}행 · ${stop}까지 ${s.left}정거장${if (fin) "" else " 가서 갈아타기"}",
                    if (s.secs < 60) "곧 출발" else RideCore.leftMin(s.secs))
            }
            1 -> {
                val nx = RideCore.stn(l.stops[s.idx + 1])
                if (s.left <= 1) Triple("다음 역에서 내려요 · $stop", (if (s.secs < 60) "곧 도착" else "약 ${RideCore.leftMin(s.secs)} 뒤 도착") + (if (fin) "" else " · ${c.legs[s.leg + 1].line} 갈아타기"), "다음 역")
                else Triple("지금 ${RideCore.stn(l.stops[s.idx])} · ${RideCore.leftMin(s.secs)} 남음", "다음 $nx · ${stop}까지 ${s.left}정거장${if (fin) "" else " (갈아타기)"}$goal", RideCore.leftMin(s.secs))
            }
            else -> Triple("${stop}에 도착했어요", "안내를 마칠게요", "도착")
        }
    }

    private fun legSecs(c: RideCore, i: Int): Int {
        val k = c.picks().getOrNull(i) ?: 0
        val t = c.legs[i].trains[k].t
        return maxOf(60L, t.last() - t[0]).toInt()
    }

    // 막대 자리 (초) — 앞 구간 합 + 지금 구간에서 간 만큼
    private fun bar(c: RideCore, s: RNow): Int {
        var a = 0
        for (i in 0 until s.leg) a += legSecs(c, i)
        if (s.phase == 1) a += maxOf(0, legSecs(c, s.leg) - s.secs.toInt())
        if (s.phase == 2) a += legSecs(c, s.leg)
        return a
    }

    private fun build(): Notification? {
        val c = core ?: return null
        val t = now()
        val s = c.resolve(t)
        val (title, body, short) = text(c, s)
        val real = realAt > 0 && t - realAt < 120
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CH) else @Suppress("DEPRECATION") Notification.Builder(this)
        b.setSmallIcon(R.drawable.df_ride_ic)
            .setContentTitle(title)
            .setContentText(body)
            .setSubText(if (real) "실시간" else if (c.legs[s.leg].trains[0].end.isEmpty()) "어림" else if (c.conf > 0) "탄 시각 기준" else "시간표 기준")
            .setColor(0xFF17924F.toInt())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_NAVIGATION)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open())
        if (Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        if (s.phase == 0 && s.secs >= 0) {
            b.addAction(act("지금 탔어요", AT, s.leg, 0, 1))
            if (c.legs[s.leg].trains[0].end.isNotEmpty()) b.addAction(act("다음 열차", MISS, s.leg, 0, 2))
        } else if (s.phase == 1 && s.left > 1) {
            b.addAction(act("지금 ${RideCore.stn(c.legs[s.leg].stops[s.idx + 1])}", AT, s.leg, s.idx + 1, 1))
        }
        b.addAction(act("끝내기", STOP, 0, 0, 3))
        val p = bar(c, s)
        if (Build.VERSION.SDK_INT >= 36) Live.apply(b, List(c.legs.size) { legSecs(c, it) to c.legs[it].color.toInt() }, p, short, Icon.createWithResource(this, R.drawable.df_ride_ic))
        else b.setProgress(c.legs.indices.sumOf { legSecs(c, it) }, p, false)
        return b.build()
    }

    private fun act(label: String, a: String, i: Int, j: Int, code: Int): Notification.Action {
        val pi = PendingIntent.getService(this, 7210 + code, Intent(this, RideService::class.java).setAction(a).putExtra("i", i).putExtra("j", j), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        return Notification.Action.Builder(Icon.createWithResource(this, R.drawable.df_ride_ic), label, pi).build()
    }

    private fun open(): PendingIntent = PendingIntent.getActivity(this, 7220,
        Intent(this, MainActivity::class.java).setAction("$packageName.OPEN_ride").putExtra("dn_open", "ride").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    // 내릴 때: 위로 튀어나오는 알림 + 진동 (무음이어도 떨리게 알람 성격으로)
    private fun ring(a: RAlert) {
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CH2).setTimeoutAfter(75000) else @Suppress("DEPRECATION") Notification.Builder(this).setPriority(Notification.PRIORITY_HIGH)
        nm(this).notify(ID + 1, b.setSmallIcon(R.drawable.df_ride_ic).setContentTitle(a.title).setContentText(a.body).setColor(0xFF17924F.toInt()).setAutoCancel(true)
            .setCategory(Notification.CATEGORY_ALARM).setVisibility(Notification.VISIBILITY_PUBLIC).setContentIntent(open()).build())
        try {
            @Suppress("DEPRECATION") val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            val pat = if (a.key.endsWith("b")) longArrayOf(0, 700, 250, 700, 250, 700) else longArrayOf(0, 500, 200, 500)
            val aa = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createWaveform(pat, -1), aa) else v.vibrate(pat, -1)
        } catch (e: Exception) {}
    }

    // ---- 서울시 실시간 도착 정보 (앱이 이미 쓰는 다리 /sw/<역>) ----
    // 「탔어요」를 누른 뒤에만: 다음 역에 내 예상 시각 앞뒤 100초 안에 들어오는 같은 방향 열차가 딱 하나면 그 열차 번호를 내 열차로 봄.
    // 그 뒤로는 같은 번호가 다음 역에 닿는 때로 계속 맞춤. 애매하거나 자료가 없으면 시간표대로
    private fun poll(c: RideCore, s: RNow, t: Long) {
        val i = s.leg
        val l = c.legs[i]
        val line = LINE_ID[l.rt] ?: return
        if (s.phase != 1 || c.conf == 0L || c.from != i || api.isEmpty() || t - polledAt < 25) return
        polledAt = t
        val conf = c.conf
        val j = s.idx + 1
        try {
            net.execute {
                try {
                    val h = URL(api + "/sw/" + URLEncoder.encode(l.stops[j], "UTF-8")).openConnection() as HttpURLConnection
                    h.connectTimeout = 6000
                    h.readTimeout = 8000
                    h.setRequestProperty("X-App", "dongne")
                    val o = try { JSONObject(h.inputStream.bufferedReader().readText()) } finally { h.disconnect() }
                    val a = o.optJSONArray("realtimeArrivalList")
                    if (a != null) main.post { real(c, i, j, line, a, conf) }
                } catch (e: Exception) {}
            }
        } catch (e: Exception) {}
    }

    private fun real(c: RideCore, i: Int, j: Int, line: String, a: JSONArray, conf: Long) {
        if (core !== c || c.conf != conf || c.from != i) return
        val t = now()
        val k = c.picks().getOrNull(i) ?: return
        val up = c.legs[i].ud == "U"
        val f = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.KOREA).apply { timeZone = TimeZone.getTimeZone("Asia/Seoul") }
        val eta = HashMap<String, Long>()
        for (x in 0 until a.length()) {
            val o = a.optJSONObject(x) ?: continue
            val ud = o.optString("updnLine")
            if (o.optString("subwayId") != line || (ud.contains("상") || ud.contains("내")) != up) continue
            val at = try { f.parse(o.optString("recptnDt"))!!.time / 1000 } catch (e: Exception) { continue }
            if (Math.abs(t - at) > 180) continue // 묵었거나 시계가 어긋난 자료 (신분당선은 4분 앞선 시각이 올 때가 있음)
            val left = o.optString("barvlDt").toLongOrNull() ?: 0L
            val cd = o.optString("arvlCd")
            val e = if (left > 0) at + left else if (cd == "0") at + 20 else if (cd == "1") at else continue
            val no = o.optString("btrainNo")
            if (no.isNotEmpty()) eta[no] = e
        }
        if (tno.isEmpty() || tnoConf != conf) {
            // 방금 탔다고 누른 때(3분 안)에만 찾음 — 시간이 지나면 앞뒤 열차와 헷갈림
            if (t - conf > 180) return
            val want = c.time(i, k, j)
            val near = eta.filter { Math.abs(it.value + 20 - want) <= 100 }
            if (near.size != 1) return
            tno = near.keys.first()
            tnoConf = conf
        }
        val sh = c.realShift(i, j, eta[tno] ?: return) ?: return
        realAt = t
        if (Math.abs(sh - (c.shift[i] ?: 0L)) >= 20) {
            c.shift[i] = sh
            save()
            shown = ""
            step()
        }
    }

    private fun save() {
        val c = core ?: return
        try {
            val o = JSONObject(load(this) ?: return)
            o.put("from", c.from).put("conf", c.conf).put("real", realAt)
            o.put("pin", JSONObject().also { m -> c.pin.forEach { (k, v) -> m.put("$k", v) } })
            o.put("shift", JSONObject().also { m -> c.shift.forEach { (k, v) -> m.put("$k", v) } })
            prefs(this).edit().putString("json", o.toString()).apply()
        } catch (e: Exception) {}
    }

    companion object {
        // 서울시 자료의 노선 번호 (앱 lib/features/subway/data.dart 의 _swLine 과 같음)
        val LINE_ID = mapOf("1호선" to "1001", "2호선" to "1002", "3호선" to "1003", "4호선" to "1004", "5호선" to "1005", "6호선" to "1006", "7호선" to "1007", "8호선" to "1008", "9호선" to "1009",
            "경의중앙선" to "1063", "공항철도" to "1065", "경춘선" to "1067", "수인분당선" to "1075", "신분당선" to "1077", "우이신설선" to "1092", "서해선" to "1093", "경강선" to "1081")

        const val ID = 7201
        const val CH = "ride"
        const val CH2 = "ride_alert"
        const val START = "ride.START"
        const val STOP = "ride.STOP"
        const val AT = "ride.AT"
        const val MISS = "ride.MISS"
        const val SET = "ride.SET"

        fun now() = System.currentTimeMillis() / 1000
        fun prefs(c: Context) = c.getSharedPreferences("df_ride", Context.MODE_PRIVATE)
        fun load(c: Context): String? = prefs(c).getString("json", null)
        fun clear(c: Context) = prefs(c).edit().clear().apply()
        fun nm(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        fun send(c: Context, action: String, i: Int = 0, j: Int = 0): Boolean = try {
            val it = Intent(c, RideService::class.java).setAction(action).putExtra("i", i).putExtra("j", j)
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(it) else c.startService(it)
            true
        } catch (e: Exception) { false }

        fun channels(c: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            nm(c).createNotificationChannel(NotificationChannel(CH, "지하철 가는 중", NotificationManager.IMPORTANCE_LOW).apply { description = "지금 역과 남은 시간을 계속 보여 줘요"; setShowBadge(false) })
            nm(c).createNotificationChannel(NotificationChannel(CH2, "지하철 내릴 때 알림", NotificationManager.IMPORTANCE_HIGH).apply { description = "내리기 한 정거장 전과 내릴 역에서 알려요"; enableVibration(false); setShowBadge(false) })
        }

        fun parse(s: String): RideCore {
            val o = JSONObject(s)
            val la = o.getJSONArray("legs")
            val legs = List(la.length()) { x ->
                val l = la.getJSONObject(x)
                val st = l.getJSONArray("stops")
                val tr = l.getJSONArray("trains")
                RLeg(l.getString("line"), l.optString("ud"), l.optString("rt"), l.getLong("color"), l.getLong("gap"), List(st.length()) { st.getString(it) },
                    List(tr.length()) { k -> val q = tr.getJSONObject(k); val a = q.getJSONArray("t"); RTrain(q.optString("e"), LongArray(a.length()) { a.getLong(it) }) })
            }
            val c = RideCore(o.getString("to"), legs)
            c.from = o.optInt("from")
            c.conf = o.optLong("conf")
            o.optJSONObject("pin")?.let { m -> m.keys().forEach { c.pin[it.toInt()] = m.getInt(it) } }
            o.optJSONObject("shift")?.let { m -> m.keys().forEach { c.shift[it.toInt()] = m.getLong(it) } }
            return c
        }
    }
}

// 안드로이드 16 「실시간 알림」 — 노선 색 막대 위로 열차가 움직이고, 상태 줄·잠금 화면에 남은 시간
@androidx.annotation.RequiresApi(36)
private object Live {
    fun apply(b: Notification.Builder, legs: List<Pair<Int, Int>>, p: Int, short: String, icon: Icon) {
        val st = Notification.ProgressStyle().setStyledByProgress(true).setProgressTrackerIcon(icon)
        st.setProgressSegments(legs.map { Notification.ProgressStyle.Segment(it.first).setColor(it.second) })
        st.setProgress(p.coerceIn(0, legs.sumOf { it.first }))
        b.setStyle(st).setShortCriticalText(short)
        b.extras.putBoolean("android.requestPromotedOngoing", true)
    }
}
