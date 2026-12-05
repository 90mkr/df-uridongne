"""바탕화면 위젯 「내 차 주차」 (대표님 12-05)

차에서 내리면 앱을 켜지 않고 바탕화면(위젯 화면)의 알약 위젯을 한 번 눌러 바로 저장.
 - 주차 전: [녹색 동그라미] 여기 주차 / 누르면 바로 저장돼요  → 누르면 위치 저장 + 층 고르기(선택)
 - 주차 중: [녹색 동그라미] 14:32 주차 / B2 · 눌러서 찾아가기  → 누르면 걸어서 길안내(카카오맵 → 네이버 지도 → 웹)
            오른쪽 「다시 저장」 → 새 자리로 저장
저장 칸은 앱과 같은 곳(flutter.parking.car) — 앱의 「내 차 어디 댔지」와 그대로 이어짐.
앱에서 저장·출차하면 채널 dongne/widget 「refresh」로 위젯을 다시 그림.

자동 제작 때 tool/patch_android.py 다음에 실행한다.
"""
import glob
import os
import re
import shutil

MANIFEST = "android/app/src/main/AndroidManifest.xml"
RES = "android/app/src/main/res"

main_kt = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)[0]
kdir = os.path.dirname(main_kt)
pkg = re.search(r"^package\s+([\w.]+)", open(main_kt, encoding="utf-8").read(), re.M).group(1)

CAR_KT = '''package PKG

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import android.widget.Toast
import org.json.JSONObject
import java.util.Calendar

// 앱과 같은 저장 칸 (shared_preferences: FlutterSharedPreferences / flutter.<키>)
object CarStore {
    private const val FILE = "FlutterSharedPreferences"
    private const val KEY = "flutter.parking.car"
    private const val PHOTO = "flutter.parking.carPhoto"

    fun read(ctx: Context): JSONObject? {
        val s = ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(KEY, null) ?: return null
        if (s.isEmpty()) return null
        return try {
            val o = JSONObject(s)
            if (o.has("y")) o else null
        } catch (e: Exception) {
            null
        }
    }

    fun park(ctx: Context, lat: Double, lng: Double) {
        val o = JSONObject().put("y", lat).put("x", lng).put("t", System.currentTimeMillis()).put("m", "").put("f", 0)
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit()
            .putString(KEY, o.toString())
            .putString(PHOTO, "") // 지난 자리 사진은 지움
            .commit()
    }

    fun memo(ctx: Context, m: String) {
        val o = read(ctx) ?: return
        o.put("m", m)
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putString(KEY, o.toString()).commit()
    }
}

class CarWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx)
        for (id in ids) mgr.updateAppWidget(id, v)
    }

    companion object {
        const val PARK = "PKG.CAR_PARK"
        const val FIND = "PKG.CAR_FIND"

        fun refresh(ctx: Context) {
            try {
                val mgr = AppWidgetManager.getInstance(ctx)
                val ids = mgr.getAppWidgetIds(ComponentName(ctx, CarWidget::class.java))
                if (ids.isEmpty()) return
                val v = views(ctx)
                for (id in ids) mgr.updateAppWidget(id, v)
            } catch (e: Exception) {
            }
        }

        private fun tap(ctx: Context, action: String, req: Int): PendingIntent {
            val i = Intent(ctx, CarActionActivity::class.java).setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        fun views(ctx: Context): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_car_widget)
            val car = CarStore.read(ctx)
            if (car == null) {
                v.setTextViewText(R.id.df_car_title, "여기 주차")
                v.setTextViewText(R.id.df_car_sub, "누르면 바로 저장돼요")
                v.setViewVisibility(R.id.df_car_again, View.GONE)
                v.setOnClickPendingIntent(R.id.df_car_root, tap(ctx, PARK, 1))
            } else {
                val c = Calendar.getInstance().apply { timeInMillis = car.optLong("t") }
                val hm = String.format("%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE))
                val today = Calendar.getInstance()
                val day = if (c.get(Calendar.YEAR) == today.get(Calendar.YEAR) && c.get(Calendar.DAY_OF_YEAR) == today.get(Calendar.DAY_OF_YEAR)) "" else "${c.get(Calendar.MONTH) + 1}/${c.get(Calendar.DAY_OF_MONTH)} "
                val memo = car.optString("m", "")
                v.setTextViewText(R.id.df_car_title, "$day$hm 주차")
                v.setTextViewText(R.id.df_car_sub, if (memo.isNotEmpty()) "$memo · 찾아가기" else "눌러서 찾아가기")
                v.setViewVisibility(R.id.df_car_again, View.VISIBLE)
                v.setOnClickPendingIntent(R.id.df_car_root, tap(ctx, FIND, 2))
                v.setOnClickPendingIntent(R.id.df_car_again, tap(ctx, PARK, 3))
            }
            return v
        }
    }
}

// 화면 없이(투명) 잠깐 떠서 저장·길안내만 하고 닫힘
class CarActionActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private var finished = false
    private var lm: LocationManager? = null
    private var listener: LocationListener? = null
    private var cancel: CancellationSignal? = null

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        when (intent?.action) {
            CarWidget.FIND -> { find(); finish() }
            CarWidget.PARK -> park()
            else -> finish()
        }
    }

    private fun toast(s: String) = Toast.makeText(applicationContext, s, Toast.LENGTH_SHORT).show()

    private fun find() {
        val car = CarStore.read(this) ?: run { toast("저장된 주차 위치가 없어요"); return }
        val lat = car.optDouble("y")
        val lng = car.optDouble("x")
        val name = Uri.encode("내 차")
        val urls = listOf(
            "kakaomap://route?ep=$lat,$lng&by=FOOT",
            "nmap://route/walk?dlat=$lat&dlng=$lng&dname=$name&appname=$packageName",
            "https://map.kakao.com/link/to/$name,$lat,$lng",
        )
        for (u in urls) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return
            } catch (e: ActivityNotFoundException) {
            } catch (e: Exception) {
            }
        }
        toast("길안내 앱을 열 수 없어요")
    }

    private fun granted(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun park() {
        if (!granted(Manifest.permission.ACCESS_FINE_LOCATION) && !granted(Manifest.permission.ACCESS_COARSE_LOCATION)) {
            // 위치 허용 창을 바탕화면 위에 바로 띄움 (12-05 대표님: 허용을 어디서 하는지 몰라서)
            requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), 7)
            return
        }
        val m = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        lm = m
        toast("주차 위치 확인 중…")
        // 방금(3분 안) 운전해 들어오며 잡힌 위치 — 지하 주차장은 GPS 가 안 잡혀 이게 더 정확함
        var last: Location? = null
        try {
            for (p in m.getProviders(true)) {
                @Suppress("MissingPermission")
                val l = m.getLastKnownLocation(p) ?: continue
                if (System.currentTimeMillis() - l.time > 3 * 60 * 1000) continue
                if (last == null || l.accuracy < last.accuracy) last = l
            }
        } catch (e: Exception) {
        }
        val fallback = last
        main.postDelayed({ done(null, fallback) }, 7000)
        try {
            val prov = when {
                Build.VERSION.SDK_INT >= 31 && m.allProviders.contains(LocationManager.FUSED_PROVIDER) && m.isProviderEnabled(LocationManager.FUSED_PROVIDER) -> LocationManager.FUSED_PROVIDER
                m.isProviderEnabled(LocationManager.GPS_PROVIDER) && granted(Manifest.permission.ACCESS_FINE_LOCATION) -> LocationManager.GPS_PROVIDER
                m.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
                else -> null
            }
            if (prov == null) {
                done(null, fallback)
                return
            }
            if (Build.VERSION.SDK_INT >= 30) {
                val cs = CancellationSignal()
                cancel = cs
                @Suppress("MissingPermission")
                m.getCurrentLocation(prov, cs, mainExecutor) { l -> done(l, fallback) }
            } else {
                val ls = LocationListener { l -> done(l, fallback) }
                listener = ls
                @Suppress("MissingPermission", "DEPRECATION")
                m.requestSingleUpdate(prov, ls, Looper.getMainLooper())
            }
        } catch (e: Exception) {
            done(null, fallback)
        }
    }

    private fun done(now: Location?, last: Location?) {
        if (finished) return
        finished = true
        main.removeCallbacksAndMessages(null)
        try { cancel?.cancel() } catch (e: Exception) {}
        try { listener?.let { lm?.removeUpdates(it) } } catch (e: Exception) {}
        var loc = now ?: last
        if (now != null && last != null && now.accuracy > 60 && last.accuracy < now.accuracy) loc = last
        if (loc == null) {
            toast("위치를 찾지 못했어요. 휴대폰 위치(GPS)를 켜 주세요")
            finish()
            return
        }
        CarStore.park(this, loc.latitude, loc.longitude)
        CarWidget.refresh(this)
        floors()
    }

    // 층 고르기 (선택) — 안 누르면 8초 뒤 저절로 닫힘
    private fun floors() {
        val items = arrayOf("B1", "B2", "B3", "B4", "B5", "지상", "건너뛰기")
        val d = AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
            .setTitle("주차 위치를 저장했어요\\n몇 층인가요? (선택)")
            .setItems(items) { _, i ->
                if (i < items.size - 1) {
                    CarStore.memo(this, items[i])
                    CarWidget.refresh(this)
                }
            }
            .setOnDismissListener { finish() }
            .create()
        try {
            d.show()
            main.postDelayed({ try { if (d.isShowing) d.dismiss() } catch (e: Exception) {} }, 8000)
        } catch (e: Exception) {
            toast("주차 위치를 저장했어요")
            finish()
        }
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, res: IntArray) {
        super.onRequestPermissionsResult(code, perms, res)
        if (code != 7) return
        if (res.any { it == PackageManager.PERMISSION_GRANTED }) {
            park()
        } else {
            toast("위치를 허용해야 주차 위치를 저장할 수 있어요")
            finish()
        }
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
'''.replace("PKG", pkg)

open(os.path.join(kdir, "CarWidget.kt"), "w", encoding="utf-8").write(CAR_KT)

# 앱에서 저장·출차하면 위젯 다시 그리기
mk = open(main_kt, encoding="utf-8").read()
if "dongne/widget" not in mk:
    hook = "super.configureFlutterEngine(flutterEngine)\n"
    add = hook + '''        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dongne/widget").setMethodCallHandler { call, result ->
            if (call.method == "refresh") { CarWidget.refresh(applicationContext); result.success(null) } else result.notImplemented()
        }
'''
    if hook in mk:
        if "import io.flutter.plugin.common.MethodChannel" not in mk:
            mk = mk.replace("import io.flutter.embedding.android.FlutterActivity", "import io.flutter.embedding.android.FlutterActivity\nimport io.flutter.plugin.common.MethodChannel", 1)
        mk = mk.replace(hook, add, 1)
        open(main_kt, "w", encoding="utf-8").write(mk)

# 그림·모양
for d in ("layout", "xml", "drawable", "drawable-nodpi", "values"):
    os.makedirs(os.path.join(RES, d), exist_ok=True)
shutil.copy("assets/icons/w/car.png", os.path.join(RES, "drawable-nodpi", "df_car_icon.png"))

files = {
    "drawable/df_car_widget_bg.xml": '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#F2141519"/>
    <corners android:radius="40dp"/>
</shape>
''',
    "drawable/df_car_circle.xml": '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">
    <solid android:color="#17924F"/>
</shape>
''',
    "drawable/df_car_chip.xml": '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#26FFFFFF"/>
    <corners android:radius="14dp"/>
</shape>
''',
    "layout/df_car_widget.xml": '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/df_car_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/df_car_widget_bg"
    android:gravity="center_vertical"
    android:orientation="horizontal"
    android:paddingStart="8dp"
    android:paddingEnd="10dp">

    <FrameLayout
        android:layout_width="50dp"
        android:layout_height="50dp"
        android:background="@drawable/df_car_circle">
        <ImageView
            android:layout_width="30dp"
            android:layout_height="30dp"
            android:layout_gravity="center"
            android:src="@drawable/df_car_icon"
            android:contentDescription="내 차" />
    </FrameLayout>

    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_marginStart="11dp"
        android:layout_weight="1"
        android:orientation="vertical">
        <TextView
            android:id="@+id/df_car_title"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:text="여기 주차"
            android:textColor="#FFFFFF"
            android:textSize="17sp"
            android:textStyle="bold" />
        <TextView
            android:id="@+id/df_car_sub"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginTop="1dp"
            android:ellipsize="end"
            android:maxLines="1"
            android:text="누르면 바로 저장돼요"
            android:textColor="#A9ABB2"
            android:textSize="11.5sp" />
    </LinearLayout>

    <TextView
        android:id="@+id/df_car_again"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginStart="6dp"
        android:background="@drawable/df_car_chip"
        android:paddingStart="10dp"
        android:paddingTop="6dp"
        android:paddingEnd="10dp"
        android:paddingBottom="6dp"
        android:text="다시 저장"
        android:textColor="#E6E7EA"
        android:textSize="11sp"
        android:visibility="gone" />
</LinearLayout>
''',
    "xml/df_car_widget_info.xml": '''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="180dp"
    android:minHeight="56dp"
    android:minResizeWidth="140dp"
    android:minResizeHeight="40dp"
    android:targetCellWidth="2"
    android:targetCellHeight="1"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="0"
    android:initialLayout="@layout/df_car_widget"
    android:previewLayout="@layout/df_car_widget"
    android:description="@string/df_car_widget_desc"
    android:widgetCategory="home_screen" />
''',
    "values/df_car_widget.xml": '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="df_car_widget_label">내 차 주차</string>
    <string name="df_car_widget_desc">누르면 바로 주차 위치 저장, 다시 누르면 찾아가기</string>
</resources>
''',
}
for name, body in files.items():
    open(os.path.join(RES, name), "w", encoding="utf-8").write(body)

s = open(MANIFEST, encoding="utf-8").read()
if "CarWidget" not in s:
    add = '''
        <activity
            android:name=".CarActionActivity"
            android:exported="false"
            android:excludeFromRecents="true"
            android:taskAffinity="PKG.car"
            android:theme="@android:style/Theme.Translucent.NoTitleBar" />
        <receiver
            android:name=".CarWidget"
            android:exported="false"
            android:label="@string/df_car_widget_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/df_car_widget_info" />
        </receiver>
'''.replace("PKG", pkg)
    s = s.replace("</application>", add + "    </application>", 1)
    open(MANIFEST, "w", encoding="utf-8").write(s)
print("바탕화면 위젯(내 차 주차) 넣음")
