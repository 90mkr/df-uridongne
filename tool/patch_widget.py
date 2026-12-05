"""바탕화면 위젯 「내 차 주차」 (대표님 12-05)

아파트 지하 주차 기준: 위치(GPS)보다 「기둥 사진·층」이 핵심 — 차에서 내리며 위젯 누르고 찰칵, 두 번이면 끝.
 - 주차 전 : [카메라] 주차 사진 찍기 / 누르면 카메라가 바로 열려요        [층만]
 - 주차 중 : [찍은 사진] 08:32 주차 · B2 / 눌러서 사진 크게 보기          [새로 찍기]
   누르면 사진 크게 보기 화면 (다 찾았어요 · 찾아가기 · 닫기)
 - 「층만」: 사진 없이 위치 + 층(B1~B5·지상)만 저장
앱을 켜지 않는다 (시작 화면 없이 투명 화면이 잠깐 떠서 카메라·저장만 하고 닫힘).
저장 칸은 앱과 같은 곳(flutter.parking.car / flutter.parking.carPhoto) — 앱의 「내 차 어디 댔지」와 그대로 이어짐.
앱에서 저장·출차하면 채널 dongne/widget 「refresh」로 위젯을 다시 그림.
위치·카메라 허용은 위젯을 처음 누를 때 바탕화면 위에 바로 묻는다.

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
import android.content.ClipData
import android.content.ComponentName
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Base64
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.RemoteViews
import android.widget.TextView
import android.widget.Toast
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Calendar

// 앱과 같은 저장 칸 (shared_preferences: FlutterSharedPreferences / flutter.<키>)
object CarStore {
    private const val FILE = "FlutterSharedPreferences"
    private const val KEY = "flutter.parking.car"
    private const val PHOTO = "flutter.parking.carPhoto"

    private fun sp(ctx: Context) = ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun read(ctx: Context): JSONObject? {
        val s = sp(ctx).getString(KEY, null) ?: return null
        if (s.isEmpty()) return null
        return try {
            val o = JSONObject(s)
            if (o.has("y")) o else null
        } catch (e: Exception) {
            null
        }
    }

    fun park(ctx: Context, lat: Double, lng: Double, memo: String, photo: String) {
        val o = JSONObject().put("y", lat).put("x", lng).put("t", System.currentTimeMillis()).put("m", memo).put("f", 0)
        sp(ctx).edit().putString(KEY, o.toString()).putString(PHOTO, photo).commit()
    }

    fun memo(ctx: Context, m: String) {
        val o = read(ctx) ?: return
        o.put("m", m)
        sp(ctx).edit().putString(KEY, o.toString()).commit()
    }

    fun clear(ctx: Context) {
        sp(ctx).edit().putString(KEY, "").putString(PHOTO, "").commit()
    }

    // 저장된 사진 (앱에서 찍은 것도 같은 칸) — 긴 변이 max 안팎이 되게 줄여 읽음
    fun photo(ctx: Context, max: Int): Bitmap? {
        val s = sp(ctx).getString(PHOTO, null) ?: return null
        if (s.isEmpty()) return null
        return try {
            val b = Base64.decode(s, Base64.DEFAULT)
            val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(b, 0, b.size, o)
            var n = 1
            while (o.outWidth / (n * 2) >= max && o.outHeight / (n * 2) >= max) n *= 2
            BitmapFactory.decodeByteArray(b, 0, b.size, BitmapFactory.Options().apply { inSampleSize = n })
        } catch (e: Exception) {
            null
        }
    }

    fun time(car: JSONObject): String {
        val c = Calendar.getInstance().apply { timeInMillis = car.optLong("t") }
        val hm = String.format("%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE))
        val t = Calendar.getInstance()
        val today = c.get(Calendar.YEAR) == t.get(Calendar.YEAR) && c.get(Calendar.DAY_OF_YEAR) == t.get(Calendar.DAY_OF_YEAR)
        val memo = car.optString("m", "")
        return (if (today) "" else "${c.get(Calendar.MONTH) + 1}/${c.get(Calendar.DAY_OF_MONTH)} ") + "$hm 주차" + (if (memo.isNotEmpty()) " · $memo" else "")
    }
}

// 카메라 앱이 사진을 써 넣을 곳 (앱 안 임시 파일 하나)
class CarShotProvider : ContentProvider() {
    private fun file() = File(context!!.cacheDir, "car_shot.jpg")
    override fun onCreate() = true
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor = ParcelFileDescriptor.open(file(), ParcelFileDescriptor.parseMode(mode))
    override fun getType(uri: Uri): String = "image/jpeg"
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val c = MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE))
        c.addRow(arrayOf<Any>("car_shot.jpg", file().length()))
        return c
    }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}

class CarWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx)
        for (id in ids) mgr.updateAppWidget(id, v)
    }

    companion object {
        const val SHOOT = "PKG.CAR_SHOOT"
        const val FLOOR = "PKG.CAR_FLOOR"
        const val VIEW = "PKG.CAR_VIEW"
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

        // 위젯 썸네일: 가운데를 정사각형으로 잘라 모서리만 살짝 둥글게
        private fun thumb(src: Bitmap): Bitmap {
            val px = 160
            val side = minOf(src.width, src.height)
            val sq = Bitmap.createBitmap(src, (src.width - side) / 2, (src.height - side) / 2, side, side)
            val sc = Bitmap.createScaledBitmap(sq, px, px, true)
            val out = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(sc, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
            Canvas(out).drawRoundRect(RectF(0f, 0f, px.toFloat(), px.toFloat()), 34f, 34f, p)
            return out
        }

        fun views(ctx: Context): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_car_widget)
            val car = CarStore.read(ctx)
            if (car == null) {
                v.setViewVisibility(R.id.df_car_circle, View.VISIBLE)
                v.setViewVisibility(R.id.df_car_photo, View.GONE)
                v.setImageViewResource(R.id.df_car_icon, R.drawable.df_car_cam)
                v.setTextViewText(R.id.df_car_title, "주차 사진 찍기")
                v.setTextViewText(R.id.df_car_sub, "누르면 카메라가 바로 열려요")
                v.setTextViewText(R.id.df_car_again, "층만")
                v.setOnClickPendingIntent(R.id.df_car_root, tap(ctx, SHOOT, 1))
                v.setOnClickPendingIntent(R.id.df_car_again, tap(ctx, FLOOR, 2))
            } else {
                val ph = CarStore.photo(ctx, 320)
                if (ph != null) {
                    v.setViewVisibility(R.id.df_car_circle, View.GONE)
                    v.setViewVisibility(R.id.df_car_photo, View.VISIBLE)
                    v.setImageViewBitmap(R.id.df_car_photo, thumb(ph))
                } else {
                    v.setViewVisibility(R.id.df_car_circle, View.VISIBLE)
                    v.setViewVisibility(R.id.df_car_photo, View.GONE)
                    v.setImageViewResource(R.id.df_car_icon, R.drawable.df_car_icon)
                }
                v.setTextViewText(R.id.df_car_title, CarStore.time(car))
                v.setTextViewText(R.id.df_car_sub, if (ph != null) "눌러서 사진 크게 보기" else "눌러서 보기")
                v.setTextViewText(R.id.df_car_again, "새로 찍기")
                v.setOnClickPendingIntent(R.id.df_car_root, tap(ctx, VIEW, 3))
                v.setOnClickPendingIntent(R.id.df_car_again, tap(ctx, SHOOT, 4))
            }
            return v
        }
    }
}

// 화면 없이(투명) 잠깐 떠서 카메라·저장·크게 보기만 하고 닫힘
class CarActionActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private var act = ""
    private var lm: LocationManager? = null
    private var listener: LocationListener? = null
    private var cancel: CancellationSignal? = null
    private var loc: Location? = null
    private var locDone = false
    private var shotDone = false
    private var saved = false

    private fun shotFile() = File(cacheDir, "car_shot.jpg")
    private fun shotUri(): Uri = Uri.parse("content://$packageName.carshot/car_shot.jpg")
    private fun toast(s: String) = Toast.makeText(applicationContext, s, Toast.LENGTH_SHORT).show()
    private fun granted(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
    private fun canLocate() = granted(Manifest.permission.ACCESS_FINE_LOCATION) || granted(Manifest.permission.ACCESS_COARSE_LOCATION)
    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        act = intent?.action ?: ""
        if (b != null && b.getBoolean("shooting")) {
            // 카메라를 여는 동안 휴대폰이 이 화면을 정리했다가 다시 만든 경우: 카메라는 다시 열지 않고 결과만 기다림
            if (canLocate()) locate() else locDone = true
            return
        }
        when (act) {
            CarWidget.VIEW -> viewer()
            CarWidget.FIND -> { find(); finish() }
            CarWidget.SHOOT, CarWidget.FLOOR -> start()
            else -> finish()
        }
    }

    override fun onSaveInstanceState(out: Bundle) {
        super.onSaveInstanceState(out)
        if (act == CarWidget.SHOOT && !shotDone) out.putBoolean("shooting", true)
    }

    // 처음 누를 때: 위치(+사진이면 카메라) 허용 창을 바탕화면 위에 바로 띄움
    private fun start() {
        val need = ArrayList<String>()
        if (!canLocate()) { need.add(Manifest.permission.ACCESS_FINE_LOCATION); need.add(Manifest.permission.ACCESS_COARSE_LOCATION) }
        if (act == CarWidget.SHOOT && !granted(Manifest.permission.CAMERA)) need.add(Manifest.permission.CAMERA)
        if (need.isNotEmpty()) {
            requestPermissions(need.toTypedArray(), 7)
            return
        }
        go()
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, res: IntArray) {
        super.onRequestPermissionsResult(code, perms, res)
        if (code != 7) return
        if (act == CarWidget.SHOOT && !granted(Manifest.permission.CAMERA)) {
            toast("카메라를 허용해야 주차 사진을 찍을 수 있어요")
            finish()
            return
        }
        if (act == CarWidget.FLOOR && !canLocate()) {
            toast("위치를 허용해야 주차 위치를 저장할 수 있어요")
            finish()
            return
        }
        go()
    }

    private fun go() {
        if (canLocate()) locate() else locDone = true
        if (act == CarWidget.SHOOT) shoot() else toast("주차 위치 확인 중…")
    }

    // ---------- 위치 ----------
    private fun locate() {
        val m = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        lm = m
        // 방금(3분 안) 운전해 들어오며 잡힌 위치 — 지하 주차장은 GPS 가 안 잡혀 이게 더 정확함
        var last: Location? = null
        var any: Location? = null
        try {
            for (p in m.getProviders(true)) {
                @Suppress("MissingPermission")
                val l = m.getLastKnownLocation(p) ?: continue
                if (any == null || l.time > any.time) any = l
                if (System.currentTimeMillis() - l.time > 3 * 60 * 1000) continue
                if (last == null || l.accuracy < last.accuracy) last = l
            }
        } catch (e: Exception) {
        }
        val fallback = last ?: any
        main.postDelayed({ onLoc(null, fallback) }, 7000)
        try {
            val prov = when {
                Build.VERSION.SDK_INT >= 31 && m.allProviders.contains(LocationManager.FUSED_PROVIDER) && m.isProviderEnabled(LocationManager.FUSED_PROVIDER) -> LocationManager.FUSED_PROVIDER
                m.isProviderEnabled(LocationManager.GPS_PROVIDER) && granted(Manifest.permission.ACCESS_FINE_LOCATION) -> LocationManager.GPS_PROVIDER
                m.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
                else -> null
            }
            if (prov == null) {
                onLoc(null, fallback)
                return
            }
            if (Build.VERSION.SDK_INT >= 30) {
                val cs = CancellationSignal()
                cancel = cs
                @Suppress("MissingPermission")
                m.getCurrentLocation(prov, cs, mainExecutor) { l -> onLoc(l, fallback) }
            } else {
                val ls = LocationListener { l -> onLoc(l, fallback) }
                listener = ls
                @Suppress("MissingPermission", "DEPRECATION")
                m.requestSingleUpdate(prov, ls, Looper.getMainLooper())
            }
        } catch (e: Exception) {
            onLoc(null, fallback)
        }
    }

    private fun onLoc(now: Location?, last: Location?) {
        if (locDone) return
        locDone = true
        try { cancel?.cancel() } catch (e: Exception) {}
        try { listener?.let { lm?.removeUpdates(it) } } catch (e: Exception) {}
        var l = now ?: last
        if (now != null && last != null && now.accuracy > 60 && last.accuracy < now.accuracy) l = last
        loc = l
        next()
    }

    // ---------- 카메라 ----------
    private fun shoot() {
        shotFile().delete()
        val uri = shotUri()
        val i = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        i.clipData = ClipData.newRawUri("", uri)
        try {
            startActivityForResult(i, 8)
        } catch (e: Exception) {
            toast("카메라를 열 수 없어요")
            finish()
        }
    }

    override fun onActivityResult(req: Int, res: Int, data: Intent?) {
        super.onActivityResult(req, res, data)
        if (req != 8) return
        shotDone = true
        if (res != RESULT_OK || shotFile().length() == 0L) {
            finish() // 찍지 않고 나오면 지난 기록 그대로
            return
        }
        toast("주차 사진 저장 중…")
        next()
    }

    // 사진: 방향 바로잡고 긴 변 1280, 약 200KB (앱에서 찍는 것과 같은 크기)
    private fun encodeShot(): String {
        val path = shotFile().absolutePath
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, o)
        var n = 1
        while (o.outWidth / (n * 2) >= 1280 && o.outHeight / (n * 2) >= 1280) n *= 2
        val src = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = n }) ?: return ""
        val ori = try {
            ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (e: Exception) { ExifInterface.ORIENTATION_NORMAL }
        val mx = Matrix()
        when (ori) {
            ExifInterface.ORIENTATION_ROTATE_90 -> mx.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> mx.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> mx.postRotate(270f)
        }
        val s = minOf(1f, 1280f / maxOf(src.width, src.height))
        mx.postScale(s, s)
        val bm = Bitmap.createBitmap(src, 0, 0, src.width, src.height, mx, true)
        val out = ByteArrayOutputStream()
        bm.compress(Bitmap.CompressFormat.JPEG, 72, out)
        shotFile().delete()
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }

    // ---------- 저장 ----------
    private fun next() {
        if (saved || isFinishing) return
        if (!locDone) return
        if (act == CarWidget.SHOOT) {
            if (!shotDone) return
            saved = true
            val photo = try { encodeShot() } catch (e: Throwable) { "" }
            val prev = CarStore.read(this)
            val l = loc
            val lat = l?.latitude ?: prev?.optDouble("y") ?: 0.0
            val lng = l?.longitude ?: prev?.optDouble("x") ?: 0.0
            CarStore.park(this, lat, lng, "", photo)
            CarWidget.refresh(this)
            toast(if (photo.isEmpty()) "사진을 저장하지 못했어요. 다시 찍어 주세요" else "주차 사진을 저장했어요")
            finish()
        } else {
            saved = true
            val l = loc
            if (l == null) {
                toast("위치를 찾지 못했어요. 휴대폰 위치(GPS)를 켜 주세요")
                finish()
                return
            }
            CarStore.park(this, l.latitude, l.longitude, "", "")
            CarWidget.refresh(this)
            floors()
        }
    }

    // 층 고르기 — 안 누르면 8초 뒤 저절로 닫힘
    private fun floors() {
        val items = arrayOf("B1", "B2", "B3", "B4", "B5", "지상", "건너뛰기")
        val d = AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
            .setTitle("주차 위치를 저장했어요\\n몇 층인가요?")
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

    // ---------- 사진 크게 보기 ----------
    private fun viewer() {
        val car = CarStore.read(this) ?: run { toast("저장된 주차 기록이 없어요"); finish(); return }
        val root = FrameLayout(this).apply { setBackgroundColor(0xF2000000.toInt()) }
        val bmp = CarStore.photo(this, 1600)
        if (bmp != null) {
            root.addView(ImageView(this).apply {
                setImageBitmap(bmp)
                scaleType = ImageView.ScaleType.FIT_CENTER
            }, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        } else {
            root.addView(TextView(this).apply {
                text = "사진 없이 위치만 저장했어요"
                setTextColor(0xFFCFD1D6.toInt())
                textSize = 14f
                gravity = Gravity.CENTER
            }, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        }
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(16), dp(20), dp(30))
            setBackgroundColor(0xD9000000.toInt())
        }
        bar.addView(TextView(this).apply {
            text = CarStore.time(car)
            setTextColor(0xFFFFFFFF.toInt())
            textSize = 17f
            typeface = Typeface.DEFAULT_BOLD
        })
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        fun btn(t: String, strong: Boolean, f: () -> Unit) = TextView(this).apply {
            text = t
            gravity = Gravity.CENTER
            textSize = 14f
            setTextColor(0xFFFFFFFF.toInt())
            setPadding(0, dp(12), 0, dp(12))
            background = GradientDrawable().apply {
                cornerRadius = dp(8).toFloat()
                setColor(if (strong) 0xFF17924F.toInt() else 0x33FFFFFF)
            }
            setOnClickListener { f() }
        }
        fun lp(first: Boolean) = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { if (!first) marginStart = dp(10) }
        row.addView(btn("다 찾았어요", true) {
            CarStore.clear(this)
            CarWidget.refresh(this)
            toast("주차 기록을 지웠어요")
            finish()
        }, lp(true))
        row.addView(btn("찾아가기", false) { find(); finish() }, lp(false))
        row.addView(btn("닫기", false) { finish() }, lp(false))
        bar.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(12) })
        root.addView(bar, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))
        setContentView(root)
    }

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

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        try { cancel?.cancel() } catch (e: Exception) {}
        try { listener?.let { lm?.removeUpdates(it) } } catch (e: Exception) {}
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
    # 가는 선 카메라 (흰색)
    "drawable/df_car_cam.xml": '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFF"
        android:pathData="M14.12,4l1.83,2L20,6v12L4,18L4,6h4.05l1.83,-2h4.24M15,2L9,2L7.17,4L4,4c-1.1,0 -2,0.9 -2,2v12c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2L22,6c0,-1.1 -0.9,-2 -2,-2h-3.17L15,2zM12,9c1.65,0 3,1.35 3,3s-1.35,3 -3,3 -3,-1.35 -3,-3 1.35,-3 3,-3m0,-2c-2.76,0 -5,2.24 -5,5s2.24,5 5,5 5,-2.24 5,-5 -2.24,-5 -5,-5z"/>
</vector>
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
        android:layout_height="50dp">
        <FrameLayout
            android:id="@+id/df_car_circle"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:background="@drawable/df_car_circle">
            <ImageView
                android:id="@+id/df_car_icon"
                android:layout_width="26dp"
                android:layout_height="26dp"
                android:layout_gravity="center"
                android:src="@drawable/df_car_cam"
                android:contentDescription="주차 사진" />
        </FrameLayout>
        <ImageView
            android:id="@+id/df_car_photo"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:scaleType="centerCrop"
            android:visibility="gone"
            android:contentDescription="찍은 주차 사진" />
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
            android:text="주차 사진 찍기"
            android:textColor="#FFFFFF"
            android:textSize="16sp"
            android:textStyle="bold" />
        <TextView
            android:id="@+id/df_car_sub"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginTop="1dp"
            android:ellipsize="end"
            android:maxLines="1"
            android:text="누르면 카메라가 바로 열려요"
            android:textColor="#A9ABB2"
            android:textSize="11.5sp" />
    </LinearLayout>

    <TextView
        android:id="@+id/df_car_again"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginStart="6dp"
        android:background="@drawable/df_car_chip"
        android:paddingStart="11dp"
        android:paddingTop="7dp"
        android:paddingEnd="11dp"
        android:paddingBottom="7dp"
        android:text="층만"
        android:textColor="#E6E7EA"
        android:textSize="11sp" />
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
    <string name="df_car_widget_desc">누르면 카메라가 바로 열려 기둥 사진으로 주차 위치를 남겨요</string>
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
        <provider
            android:name=".CarShotProvider"
            android:authorities="PKG.carshot"
            android:exported="false"
            android:grantUriPermissions="true" />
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
print("바탕화면 위젯(내 차 주차 · 사진) 넣음")
