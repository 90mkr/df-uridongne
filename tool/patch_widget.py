"""바탕화면 위젯 「내 차 주차」 (대표님 12-05)

아파트 지하 주차 기준: 위치(GPS)보다 「기둥 사진·층」이 핵심 — 차에서 내리며 위젯 누르고 찰칵, 두 번이면 끝.
 - 주차 전 : [카메라] 주차 사진 찍기 / 카메라로 바로 저장        [층만]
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
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.ScaleGestureDetector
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

        // 앱 안 「위젯 바로 추가」 (12-12): 휴대폰이 허락하면 바탕화면에 놓기 창이 뜸
        fun pin(ctx: Context): Boolean {
            return try {
                val mgr = AppWidgetManager.getInstance(ctx)
                if (android.os.Build.VERSION.SDK_INT >= 26 && mgr.isRequestPinAppWidgetSupported) {
                    mgr.requestPinAppWidget(ComponentName(ctx, CarWidget::class.java), null, null)
                } else false
            } catch (e: Exception) {
                false
            }
        }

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
                v.setTextViewText(R.id.df_car_sub, "카메라로 바로 저장")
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
        val noCam = act == CarWidget.SHOOT && !granted(Manifest.permission.CAMERA)
        val noLoc = act == CarWidget.FLOOR && !canLocate()
        if (noCam || noLoc) {
            // 예전에 「허용 안 함」을 눌러 허용 창이 더 안 뜨는 경우: 니즈콕 권한 설정 화면을 바로 열어 줌 (대표님 12-05)
            val what = if (noCam) Manifest.permission.CAMERA else Manifest.permission.ACCESS_FINE_LOCATION
            if (!shouldShowRequestPermissionRationale(what)) {
                toast(if (noCam) "「권한」에서 카메라와 위치를 「허용」으로 바꿔 주세요" else "「권한」에서 위치를 「허용」으로 바꿔 주세요")
                try {
                    startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (e: Exception) {}
            } else {
                toast(if (noCam) "카메라를 허용해야 주차 사진을 찍을 수 있어요" else "위치를 허용해야 주차 위치를 저장할 수 있어요")
            }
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

    // 사진: 방향 바로잡고 긴 변 1920, 약 400KB — 확대해도 기둥 번호가 보이게 (12-31, 전에는 1280) (앱에서 찍는 것과 같은 크기)
    private fun encodeShot(): String {
        val path = shotFile().absolutePath
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, o)
        var n = 1
        while (maxOf(o.outWidth, o.outHeight) / (n * 2) >= 1920) n *= 2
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
        val s = minOf(1f, 1920f / maxOf(src.width, src.height))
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
        val root = FrameLayout(this).apply { setBackgroundColor(0xFF0E0F12.toInt()) }
        val bmp = CarStore.photo(this, 1920)
        if (bmp != null) {
            // 12-31 대표님 「위젯 확대되게」: 두 손가락·두 번 톡으로 확대, 끌어서 이동 (기둥 번호 읽기)
            val zoom = ZoomPhoto(this, bmp)
            zoomed = zoom
            root.addView(zoom, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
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
            isClickable = true // 단추 사이를 눌러도 뒤 사진이 움직이지 않게
            setPadding(dp(20), dp(16), dp(20), dp(30))
            setBackgroundColor(0xFF0E0F12.toInt())
        }
        bar.addView(TextView(this).apply {
            text = CarStore.time(car)
            setTextColor(0xFFFFFFFF.toInt())
            textSize = 17f
            typeface = Typeface.DEFAULT_BOLD
        })
        if (bmp != null) bar.addView(TextView(this).apply {
            text = "두 손가락으로 벌리거나 두 번 톡 누르면 커져요"
            setTextColor(0xFFA9ACB3.toInt())
            textSize = 12f
            setPadding(0, dp(3), 0, 0)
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
        // 12-05 대표님: 「다 찾았어요」는 뜻이 안 와닿음 → 앱과 같은 「출차 완료」, 찾아가기를 앞으로
        row.addView(btn("찾아가기", true) { find(); finish() }, lp(true))
        row.addView(btn("출차 완료", false) {
            CarStore.clear(this)
            CarWidget.refresh(this)
            toast("출차 완료. 저장한 주차 위치를 지웠어요")
            finish()
        }, lp(false))
        row.addView(btn("닫기", false) { finish() }, lp(false))
        bar.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(12) })
        root.addView(bar, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))
        // 아래 단추가 휴대폰 아래 막대(뒤로·홈)에 가려 잘리던 것 (대표님 12-05): 그 높이만큼 띄움
        root.setOnApplyWindowInsetsListener { _, ins ->
            @Suppress("DEPRECATION")
            val bottom = if (Build.VERSION.SDK_INT >= 30) ins.getInsets(android.view.WindowInsets.Type.systemBars()).bottom else ins.systemWindowInsetBottom
            bar.setPadding(dp(20), dp(16), dp(20), dp(22) + bottom)
            ins
        }
        // 사진은 아래 단추 줄 위쪽 공간에 맞춤 — 확대해 끌어도 사진 아래쪽이 단추에 가리지 않게
        bar.addOnLayoutChangeListener { _, _, top, _, bottom, _, _, _, _ -> zoomed?.pad(bottom - top) }
        setContentView(root)
    }

    private var zoomed: ZoomPhoto? = null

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

// 확대되는 사진: 벌리기·오므리기, 두 번 톡(3배 ↔ 처음), 끌어서 이동. 처음 크기는 화면에 꼭 맞게, 가장 크게 6배
class ZoomPhoto(ctx: Context, private val bm: Bitmap) : ImageView(ctx) {
    private val m = Matrix()
    private var z = 1f // 처음 크기 대비 배율
    private var x = 0f
    private var y = 0f
    private var foot = 0 // 아래 단추 줄 높이

    private val pinch = ScaleGestureDetector(ctx, object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
        private var fx = 0f
        private var fy = 0f
        override fun onScaleBegin(d: ScaleGestureDetector): Boolean { fx = d.focusX; fy = d.focusY; return true }
        override fun onScale(d: ScaleGestureDetector): Boolean {
            x += d.focusX - fx // 두 손가락을 함께 옮기면 사진도 따라감
            y += d.focusY - fy
            fx = d.focusX
            fy = d.focusY
            zoom(z * d.scaleFactor, fx, fy)
            return true
        }
    })
    private val taps = GestureDetector(ctx, object : GestureDetector.SimpleOnGestureListener() {
        override fun onDown(e: MotionEvent) = true
        override fun onDoubleTap(e: MotionEvent): Boolean {
            glide(if (z > 1.05f) 1f else 3f, e.x, e.y)
            return true
        }
        override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean {
            if (z <= 1f || pinch.isInProgress) return false
            x -= dx
            y -= dy
            put()
            return true
        }
    })

    init {
        setImageBitmap(bm)
        scaleType = ScaleType.MATRIX
        contentDescription = "주차 사진"
        pinch.isQuickScaleEnabled = false // 두 번 톡과 겹치지 않게
    }

    fun pad(h: Int) { if (h != foot) { foot = h; post { put() } } }

    private fun room() = maxOf(1f, (height - foot).toFloat())
    private fun fit() = minOf(width / bm.width.toFloat(), room() / bm.height)

    private fun zoom(to: Float, fx: Float, fy: Float) {
        val n = to.coerceIn(1f, 6f)
        x = fx - (fx - x) * (n / z)
        y = fy - (fy - y) * (n / z)
        z = n
        put()
    }

    private fun glide(to: Float, fx: Float, fy: Float) {
        android.animation.ValueAnimator.ofFloat(z, to).apply {
            duration = 180
            addUpdateListener { zoom(it.animatedValue as Float, fx, fy) }
            start()
        }
    }

    // 사진이 화면보다 작으면 가운데, 크면 가장자리 밖으로 빈 곳이 안 생기게
    private fun put() {
        if (width == 0 || height == 0) return
        val s = fit() * z
        val w = bm.width * s
        val h = bm.height * s
        x = if (w <= width) (width - w) / 2 else x.coerceIn(width - w, 0f)
        y = if (h <= room()) (room() - h) / 2 else y.coerceIn(room() - h, 0f)
        m.setScale(s, s)
        m.postTranslate(x, y)
        imageMatrix = m
    }

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        super.onSizeChanged(w, h, ow, oh)
        z = 1f
        put()
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        pinch.onTouchEvent(e)
        taps.onTouchEvent(e)
        return true
    }
}
'''.replace("PKG", pkg)

open(os.path.join(kdir, "CarWidget.kt"), "w", encoding="utf-8").write(CAR_KT)

# 앱 ↔ 위젯 채널 dongne/widget: refresh(내 차) · paint(전체 다시 그리기) · takeLaunch(위젯으로 켠 화면) / 앱으로: open
mk = open(main_kt, encoding="utf-8").read()
if "dongne/widget" not in mk:
    hook = "super.configureFlutterEngine(flutterEngine)\n"
    add = hook + """        widgetCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dongne/widget").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> { CarWidget.refresh(applicationContext); result.success(null) }
                    "pinCar" -> { result.success(CarWidget.pin(applicationContext)) }
                    "paint" -> { CarWidget.refresh(applicationContext); Transit.paintAll(applicationContext); Transit.schedule(applicationContext); result.success(null) }
                    "takeLaunch" -> { val v = widgetOpen; widgetOpen = null; result.success(v) }
                    else -> result.notImplemented()
                }
            }
        }
        widgetOpen = intent?.getStringExtra("dn_open")
        intent?.removeExtra("dn_open")
"""
    members = """
    private var widgetCh: MethodChannel? = null
    private var widgetOpen: String? = null

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        val v = intent.getStringExtra("dn_open") ?: return
        intent.removeExtra("dn_open")
        val ch = widgetCh
        if (ch != null) ch.invokeMethod("open", v) else widgetOpen = v
    }
"""
    if hook in mk:
        if "import io.flutter.plugin.common.MethodChannel" not in mk:
            mk = mk.replace("import io.flutter.embedding.android.FlutterActivity", "import io.flutter.embedding.android.FlutterActivity\nimport io.flutter.plugin.common.MethodChannel", 1)
        mk = mk.replace(hook, add, 1)
        mk = mk.replace("class MainActivity : FlutterActivity() {", "class MainActivity : FlutterActivity() {" + members, 1)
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
            android:text="카메라로 바로 저장"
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


# =====================================================================
# 니즈콕 바로가기 · 단지 앞 버스 · 버스·지하철 도착 위젯 (대표님 12-05 「①②③ 다 만들어」)
#  자료는 앱이 홈을 열 때 넘겨 둔 widget.plan (lib/core/home_widget.dart) — ↻ 를 누르면 중간 다리로 새로 받음
# =====================================================================
TRANSIT_KT = r'''package PKG

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Calendar

object Transit {
    private const val FILE = "FlutterSharedPreferences"
    private const val PLAN = "flutter.widget.plan"
    const val REFRESH = "PKG.TRANSIT_REFRESH"
    const val GREEN = 0xFF2FBF71.toInt()

    fun plan(ctx: Context): JSONObject = try {
        JSONObject(ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(PLAN, null) ?: "{}")
    } catch (e: Exception) {
        JSONObject()
    }

    private fun cache(ctx: Context) = ctx.getSharedPreferences("df_widget", Context.MODE_PRIVATE)

    // ---------- 받기 (중간 다리) ----------
    private fun get(url: String): String? = try {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 8000
        c.readTimeout = 8000
        c.setRequestProperty("X-App", "dongne")
        try {
            if (c.responseCode != 200) null else c.inputStream.bufferedReader(Charsets.UTF_8).readText()
        } finally {
            c.disconnect()
        }
    } catch (e: Exception) {
        null
    }

    private fun items(x: Any?): List<JSONObject> = when (x) {
        is JSONArray -> (0 until x.length()).mapNotNull { x.optJSONObject(it) }
        is JSONObject -> listOf(x)
        else -> emptyList()
    }

    private fun fetchStop(px: String, s: JSONObject): JSONArray? {
        val id = s.optString("i")
        val city = s.optInt("c")
        val out = JSONArray()
        if (city == 1100) { // 서울
            val body = get("$px/sb/stationinfo/getStationByUid?arsId=${Uri.encode(id)}&resultType=json&_c=30") ?: return null
            val j = try { JSONObject(body) } catch (e: Exception) { return null }
            for (x in items(j.optJSONObject("msgBody")?.opt("itemList"))) {
                for (n in listOf("1", "2")) {
                    val msg = x.optString("arrmsg$n")
                    if (msg.contains("운행종료") || msg.contains("출발대기")) continue
                    val sec = x.optString("traTime$n").toIntOrNull() ?: continue
                    val left = Regex("""\[(\d+)번째""").find(msg)?.groupValues?.get(1)?.toIntOrNull() ?: (if (msg.contains("곧 도착")) 0 else 99)
                    out.put(JSONObject().put("r", x.optString("busRouteId")).put("no", x.optString("rtNm")).put("s", sec).put("l", left))
                }
            }
        } else {
            val body = get("$px/dg/1613000/ArvlInfoInqireService/getSttnAcctoArvlPrearngeInfoList?_type=json&cityCode=$city&nodeId=${Uri.encode(id)}&numOfRows=60&pageNo=1&_c=30") ?: return null
            val j = try { JSONObject(body) } catch (e: Exception) { return null }
            val b = j.optJSONObject("response")?.optJSONObject("body") ?: return null
            val its = b.opt("items")
            for (x in if (its is JSONObject) items(its.opt("item")) else emptyList()) {
                out.put(JSONObject().put("r", x.optString("routeid")).put("no", x.optString("routeno")).put("s", x.optInt("arrtime")).put("l", x.optInt("arrprevstationcnt")))
            }
        }
        return out
    }

    private fun hhmm(ms: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = ms }
        // 12-06 대표님: 초까지 (hhmmss) — 남은 분을 내림으로 정확히 셈
        return String.format("%02d%02d%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE), c.get(Calendar.SECOND))
    }

    private fun fetchSub(px: String, sub: JSONObject, now: Long): JSONObject? {
        val name = sub.optString("sn").ifEmpty { sub.optString("n") }
        val body = get("$px/sw/${Uri.encode(name)}") ?: return null
        val j = try { JSONObject(body) } catch (e: Exception) { return null }
        val skipArr = sub.optJSONArray("skip")
        val skip = (0 until (skipArr?.length() ?: 0)).map { skipArr!!.optString(it) }.toSet()
        val u = ArrayList<Pair<Long, String>>()
        val d = ArrayList<Pair<Long, String>>()
        for (x in items(j.opt("realtimeArrivalList"))) {
            if (x.optString("subwayId") in skip) continue
            val ud = x.optString("updnLine")
            var sec = x.optString("barvlDt").toIntOrNull() ?: 0
            if (sec <= 0) sec = 60
            val dest = x.optString("bstatnNm").replace("행", "").trim()
            (if (ud.contains("상") || ud.contains("내")) u else d).add(Pair(now + sec * 1000L, dest))
        }
        fun arr(l: List<Pair<Long, String>>) = JSONArray().also { a -> l.sortedBy { it.first }.forEach { a.put(JSONArray().put(hhmm(it.first)).put(it.second)) } }
        return JSONObject().put("U", arr(u)).put("D", arr(d))
    }

    fun fetchAll(ctx: Context) {
        val p = plan(ctx)
        val px = p.optString("px")
        if (px.isEmpty()) return
        val now = System.currentTimeMillis()
        val ed = cache(ctx).edit()
        val bus = p.optJSONArray("bus")
        val done = HashSet<String>()
        for (i in 0 until (bus?.length() ?: 0)) {
            val s = bus!!.optJSONObject(i)?.optJSONObject("s") ?: continue
            val id = s.optString("i")
            if (!done.add(id)) continue
            val a = fetchStop(px, s) ?: continue
            ed.putString("b_$id", JSONObject().put("at", now).put("a", a).toString())
        }
        val sub = p.optJSONObject("sub")
        if (sub != null && sub.optBoolean("live")) {
            fetchSub(px, sub, now)?.let { ed.putString("sw", JSONObject().put("at", now).put("n", sub.optString("n")).put("tt", it).toString()) }
        }
        ed.putLong("at", now)
        ed.commit()
    }

    // ---------- 보여 줄 글 ----------
    private fun t(sec: Int, left: Int) = if (sec <= 90 || (left <= 1 && sec <= 180)) "곧 도착" else "${(sec + 59) / 60}분"

    fun hm(ms: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = ms }
        return String.format("%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE))
    }

    class Bus(val stop: String, val toward: String, val no: String, val t1: String, val t2: String, val at: Long, val fav: Boolean)

    private fun busOf(ctx: Context, e: JSONObject): Bus {
        val s = e.optJSONObject("s")
        val id = s?.optString("i") ?: ""
        var at = e.optLong("at")
        var a = e.optJSONArray("a")
        cache(ctx).getString("b_$id", null)?.let {
            try {
                val o = JSONObject(it)
                if (o.optLong("at") > at) { at = o.optLong("at"); a = o.optJSONArray("a") }
            } catch (x: Exception) {}
        }
        // 받은 뒤 흐른 시간만큼 빼서 보여 줌 — 이미 지나간 버스는 뺌 (대표님 12-05: 시간 차이)
        val gone = if (at > 0) ((System.currentTimeMillis() - at) / 1000).toInt() else 0
        val list = (0 until (a?.length() ?: 0)).mapNotNull { a!!.optJSONObject(it) }
            .map { JSONObject(it.toString()).put("s", it.optInt("s") - gone) }
            .filter { it.optInt("s") > -20 }
            .sortedBy { it.optInt("s") }
        val stop = s?.optString("n") ?: ""
        val w = e.optString("w")
        val r = e.optString("r")
        if (r.isNotEmpty()) {
            val mine = list.filter { it.optString("r") == r }
            return Bus(stop, w, e.optString("no"),
                mine.getOrNull(0)?.let { t(it.optInt("s"), it.optInt("l")) } ?: (if (at == 0L) "↻ 눌러 받기" else "도착 정보 없음"),
                mine.getOrNull(1)?.let { t(it.optInt("s"), it.optInt("l")) } ?: "", at, true)
        }
        val firsts = list.distinctBy { it.optString("r") }
        val f1 = firsts.getOrNull(0)
        val f2 = firsts.getOrNull(1)
        return Bus(stop, w, f1?.optString("no") ?: "",
            f1?.let { t(it.optInt("s"), it.optInt("l")) } ?: (if (at == 0L) "↻ 눌러 받기" else "도착 정보 없음"),
            f2?.let { "${it.optString("no")}  ${t(it.optInt("s"), it.optInt("l"))}" } ?: "", at, false)
    }

    fun buses(ctx: Context): List<Bus> {
        val b = plan(ctx).optJSONArray("bus") ?: return emptyList()
        return (0 until b.length()).mapNotNull { b.optJSONObject(it) }.map { busOf(ctx, it) }
    }

    class Sub(val title: String, val up: String, val down: String, val at: Long)

    fun sub(ctx: Context): Sub? {
        val s = plan(ctx).optJSONObject("sub") ?: return null
        val now = Calendar.getInstance()
        val today = String.format("%04d%02d%02d", now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1, now.get(Calendar.DAY_OF_MONTH))
        var tt: JSONObject? = if (s.optString("day") == today) s.optJSONObject("tt") else null
        var at = 0L
        if (s.optBoolean("live")) {
            cache(ctx).getString("sw", null)?.let {
                try {
                    val o = JSONObject(it)
                    if (o.optString("n") == s.optString("n")) { tt = o.optJSONObject("tt"); at = o.optLong("at") }
                } catch (x: Exception) {}
            }
        }
        // 12-06 대표님: 2분 40초 남으면 3분이 아니라 2분 (내림 — 그래야 안 놓침). 앱 홈 카드와 같은 셈
        val nowS = now.get(Calendar.HOUR_OF_DAY) * 3600 + now.get(Calendar.MINUTE) * 60 + now.get(Calendar.SECOND)
        fun dir(ud: String): String {
            val a = tt?.optJSONArray(ud) ?: return ""
            val next = ArrayList<Pair<Int, String>>()
            for (i in 0 until a.length()) {
                val r = a.optJSONArray(i) ?: continue
                val str = r.optString(0)
                val v = str.toIntOrNull() ?: continue
                val six = str.length >= 6
                val dep = if (six) (v / 10000) * 3600 + (v / 100 % 100) * 60 + v % 100 else (v / 100) * 3600 + (v % 100) * 60
                // 시간표(분 단위)는 그 분이 시작되고 30초까지 「곧」으로 남겨 둠
                if (dep + (if (six) 0 else 30) < nowS) continue
                next.add(Pair(if (dep <= nowS) 0 else (dep - nowS) / 60, r.optString(1)))
            }
            if (next.isEmpty()) return ""
            val dest = next[0].second
            return (if (dest.isNotEmpty()) "${dest}행 " else "") + next.take(2).joinToString(" · ") { if (it.first <= 0) "곧" else "${it.first}분" }
        }
        val up = dir("U")
        val down = dir("D")
        return Sub("${s.optString("n")}역 · ${s.optString("l")}", up.ifEmpty { if (down.isEmpty()) "열차 정보 없음" else "" }, down, at)
    }

    // ---------- 누르기 ----------
    fun open(ctx: Context, id: String, req: Int): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java).setAction("PKG.OPEN_$id").putExtra("dn_open", id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun car(ctx: Context, req: Int): PendingIntent {
        val i = Intent(ctx, CarActionActivity::class.java).setAction(CarWidget.VIEW)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun refreshTap(ctx: Context, cls: Class<*>, req: Int): PendingIntent {
        val i = Intent(ctx, cls).setAction(REFRESH)
        return PendingIntent.getBroadcast(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun paintAll(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        for (cls in listOf(GoWidget::class.java, BusWidget::class.java, ListWidget::class.java, SchedWidget::class.java)) {
            try {
                val ids = mgr.getAppWidgetIds(ComponentName(ctx, cls))
                if (ids.isEmpty()) continue
                val v = when (cls) {
                    GoWidget::class.java -> GoWidget.views(ctx)
                    BusWidget::class.java -> BusWidget.views(ctx, false)
                    SchedWidget::class.java -> SchedWidget.views(ctx)
                    else -> ListWidget.views(ctx, false)
                }
                for (id in ids) mgr.updateAppWidget(id, v)
            } catch (e: Exception) {}
        }
    }

    const val TICK = "PKG.TRANSIT_TICK"

    private fun hasTransit(ctx: Context): Boolean {
        val mgr = AppWidgetManager.getInstance(ctx)
        return mgr.getAppWidgetIds(ComponentName(ctx, BusWidget::class.java)).isNotEmpty() ||
            mgr.getAppWidgetIds(ComponentName(ctx, ListWidget::class.java)).isNotEmpty()
    }

    // 1분마다 다시 그림 — 화면이 꺼져 있으면 깨우지 않고, 켜는 순간 바로 이어서 받음 (전지·조회 한도 아낌)
    fun schedule(ctx: Context) {
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
            val pi = PendingIntent.getBroadcast(ctx, 90, Intent(ctx, BusWidget::class.java).setAction(TICK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            if (!hasTransit(ctx)) { am.cancel(pi); return }
            am.set(android.app.AlarmManager.RTC, System.currentTimeMillis() + 60_000L, pi)
        } catch (e: Exception) {}
    }

    fun kick(ctx: Context) {
        if (System.currentTimeMillis() - newest(ctx) < 110_000L) return
        try { ctx.sendBroadcast(Intent(ctx, BusWidget::class.java).setAction(REFRESH)) } catch (e: Exception) {}
    }

    fun tick(r: AppWidgetProvider, ctx: Context) {
        if (!hasTransit(ctx)) return
        val age = System.currentTimeMillis() - newest(ctx)
        if (age >= 110_000L) refreshAsync(r, ctx) else paintAll(ctx)
        schedule(ctx)
    }

    private fun newest(ctx: Context): Long {
        var at = cache(ctx).getLong("at", 0L)
        val b = plan(ctx).optJSONArray("bus")
        for (i in 0 until (b?.length() ?: 0)) at = maxOf(at, b!!.optJSONObject(i)?.optLong("at") ?: 0L)
        return at
    }

    // 「받는 중」 표시 → 받기 → 다시 그리기 (위젯 쪽 일 처리 시간 안에)
    fun refreshAsync(r: AppWidgetProvider, ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        try {
            for (id in mgr.getAppWidgetIds(ComponentName(ctx, BusWidget::class.java))) mgr.updateAppWidget(id, BusWidget.views(ctx, true))
            for (id in mgr.getAppWidgetIds(ComponentName(ctx, ListWidget::class.java))) mgr.updateAppWidget(id, ListWidget.views(ctx, true))
        } catch (e: Exception) {}
        val pending = r.goAsync()
        Thread {
            try { fetchAll(ctx) } catch (e: Throwable) {}
            paintAll(ctx)
            pending.finish()
        }.start()
    }
}

// ① 니즈콕 바로가기
class GoWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx)
        for (id in ids) mgr.updateAppWidget(id, v)
    }

    companion object {
        fun views(ctx: Context): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_go_widget)
            for (id in listOf(R.id.df_go_i_bus, R.id.df_go_i_sub, R.id.df_go_i_car, R.id.df_go_i_search)) v.setInt(id, "setColorFilter", Transit.GREEN)
            v.setOnClickPendingIntent(R.id.df_go_search, Transit.open(ctx, "go", 11))
            v.setOnClickPendingIntent(R.id.df_go_logo, Transit.open(ctx, "home", 10))
            v.setOnClickPendingIntent(R.id.df_go_bus, Transit.open(ctx, "bus", 12))
            v.setOnClickPendingIntent(R.id.df_go_sub, Transit.open(ctx, "subway", 13))
            v.setOnClickPendingIntent(R.id.df_go_car, Transit.open(ctx, "car", 14)) // 12-05: 앱 「여기 세웠어요」 창 바로
            return v
        }
    }
}

// ② 단지 앞 버스 (하나)
class BusWidget : AppWidgetProvider() {
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        when (intent.action) {
            Transit.REFRESH -> { Transit.refreshAsync(this, ctx); Transit.schedule(ctx) }
            Transit.TICK -> Transit.tick(this, ctx)
        }
    }

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx, false)
        for (id in ids) mgr.updateAppWidget(id, v)
        Transit.schedule(ctx)
        Transit.kick(ctx) // 붙이자마자·앱을 새로 깐 뒤 자료가 오래됐으면 바로 새로 받기
    }

    companion object {
        fun views(ctx: Context, busy: Boolean): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_bus_widget)
            v.setInt(R.id.df_bus_icon, "setColorFilter", Transit.GREEN)
            v.setOnClickPendingIntent(R.id.df_bus_root, Transit.open(ctx, "bus", 21))
            v.setOnClickPendingIntent(R.id.df_bus_ref, Transit.refreshTap(ctx, BusWidget::class.java, 22))
            val b = Transit.buses(ctx).firstOrNull()
            if (b == null) {
                v.setTextViewText(R.id.df_bus_stop, "단지 앞 버스")
                v.setTextViewText(R.id.df_bus_no, "")
                v.setTextViewText(R.id.df_bus_to, "니즈콕을 한 번 열면 우리 단지 버스가 나와요")
                v.setTextViewText(R.id.df_bus_t1, "")
                v.setTextViewText(R.id.df_bus_t2, "")
                v.setTextViewText(R.id.df_bus_time, "")
                return v
            }
            v.setTextViewText(R.id.df_bus_stop, b.stop)
            v.setTextViewText(R.id.df_bus_no, b.no)
            v.setTextViewText(R.id.df_bus_to, b.toward)
            v.setTextViewText(R.id.df_bus_t1, b.t1)
            v.setTextViewText(R.id.df_bus_t2, b.t2)
            v.setTextViewText(R.id.df_bus_time, if (busy) "받는 중" else if (b.at > 0) Transit.hm(b.at) + " 기준" else "")
            return v
        }
    }
}

// ③ 버스·지하철 도착 (목록)
class ListWidget : AppWidgetProvider() {
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        when (intent.action) {
            Transit.REFRESH -> { Transit.refreshAsync(this, ctx); Transit.schedule(ctx) }
            Transit.TICK -> Transit.tick(this, ctx)
        }
    }

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx, false)
        for (id in ids) mgr.updateAppWidget(id, v)
        Transit.schedule(ctx)
        Transit.kick(ctx) // 붙이자마자·앱을 새로 깐 뒤 자료가 오래됐으면 바로 새로 받기
    }

    companion object {
        private val rows = listOf(
            intArrayOf(R.id.df_l_r1, R.id.df_l_r1t, R.id.df_l_r1a, R.id.df_l_r1b),
            intArrayOf(R.id.df_l_r2, R.id.df_l_r2t, R.id.df_l_r2a, R.id.df_l_r2b),
            intArrayOf(R.id.df_l_r3, R.id.df_l_r3t, R.id.df_l_r3a, R.id.df_l_r3b),
        )

        fun views(ctx: Context, busy: Boolean): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_list_widget)
            v.setOnClickPendingIntent(R.id.df_l_ref, Transit.refreshTap(ctx, ListWidget::class.java, 31))
            v.setOnClickPendingIntent(R.id.df_l_head, Transit.open(ctx, "home", 32))
            val out = ArrayList<Array<String>>()
            var at = 0L
            for (b in Transit.buses(ctx).take(2)) {
                out.add(if (b.fav) arrayOf("${b.no}  ·  ${b.stop}", b.toward, listOf(b.t1, b.t2).filter { it.isNotEmpty() }.joinToString(" · "), "bus")
                else arrayOf(b.stop, if (b.no.isEmpty()) b.t1 else "${b.no}  ${b.t1}", b.t2, "bus"))
                at = maxOf(at, b.at)
            }
            Transit.sub(ctx)?.let {
                out.add(arrayOf(it.title, it.up, it.down, "subway"))
                at = maxOf(at, it.at)
            }
            for ((i, r) in rows.withIndex()) {
                val d = out.getOrNull(i)
                if (d == null) {
                    v.setViewVisibility(r[0], View.GONE)
                    continue
                }
                v.setViewVisibility(r[0], View.VISIBLE)
                v.setTextViewText(r[1], d[0])
                v.setTextViewText(r[2], d[1])
                v.setTextViewText(r[3], d[2])
                v.setOnClickPendingIntent(r[0], Transit.open(ctx, d[3], 40 + i))
            }
            v.setViewVisibility(R.id.df_l_empty, if (out.isEmpty()) View.VISIBLE else View.GONE)
            v.setTextViewText(R.id.df_l_time, if (busy) "받는 중" else if (at > 0) Transit.hm(at) + " 기준" else "")
            return v
        }
    }
}

// ⑤ 달력·일정 (대표님 12-05): 왼쪽 반 작은 월 달력(오늘 초록, 일정 있는 날 초록 테두리), 오른쪽 고른 날 일정 — 일정 없어도 달력으로 씀
class SchedWidget : AppWidgetProvider() {
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        val sp = ctx.getSharedPreferences("df_widget", Context.MODE_PRIVATE)
        when (intent.action) {
            PREV, NEXT -> {
                val m = month(ctx)
                m.add(Calendar.MONTH, if (intent.action == PREV) -1 else 1)
                sp.edit().putString("cal_m", "${m.get(Calendar.YEAR)}-${m.get(Calendar.MONTH)}").putString("cal_on", key(Calendar.getInstance())).commit()
                repaint(ctx)
            }
            PICK -> {
                sp.edit().putString("cal_sel", intent.getStringExtra("d") ?: "").putString("cal_on", key(Calendar.getInstance())).commit()
                repaint(ctx)
            }
        }
    }

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val v = views(ctx)
        for (id in ids) mgr.updateAppWidget(id, v)
    }

    companion object {
        const val PREV = "PKG.CAL_PREV"
        const val NEXT = "PKG.CAL_NEXT"
        const val PICK = "PKG.CAL_PICK"
        private val wd = arrayOf("일", "월", "화", "수", "목", "금", "토")

        fun key(c: Calendar) = "${c.get(Calendar.YEAR)}-${c.get(Calendar.MONTH) + 1}-${c.get(Calendar.DAY_OF_MONTH)}"

        private fun sp(ctx: Context) = ctx.getSharedPreferences("df_widget", Context.MODE_PRIVATE)

        // 날이 바뀌면 이번 달·오늘로 돌아옴
        private fun fresh(ctx: Context) = sp(ctx).getString("cal_on", "") == key(Calendar.getInstance())

        fun month(ctx: Context): Calendar {
            val c = Calendar.getInstance().apply { set(Calendar.DAY_OF_MONTH, 1); set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }
            if (!fresh(ctx)) return c
            val p = (sp(ctx).getString("cal_m", "") ?: "").split("-")
            if (p.size == 2) { p[0].toIntOrNull()?.let { c.set(Calendar.YEAR, it) }; p[1].toIntOrNull()?.let { c.set(Calendar.MONTH, it) } }
            return c
        }

        fun repaint(ctx: Context) {
            try {
                val mgr = AppWidgetManager.getInstance(ctx)
                val ids = mgr.getAppWidgetIds(ComponentName(ctx, SchedWidget::class.java))
                if (ids.isEmpty()) return
                val v = views(ctx)
                for (id in ids) mgr.updateAppWidget(id, v)
            } catch (e: Exception) {}
        }

        private fun bc(ctx: Context, action: String, req: Int, d: String = ""): PendingIntent {
            val i = Intent(ctx, SchedWidget::class.java).setAction(action).putExtra("d", d).setData(Uri.parse("dfcal://$action/$d"))
            return PendingIntent.getBroadcast(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        fun views(ctx: Context): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.df_sched_widget)
            val now = Calendar.getInstance()
            val todayKey = key(now)
            val selKey = if (fresh(ctx)) (sp(ctx).getString("cal_sel", "") ?: "").ifEmpty { todayKey } else todayKey
            // 일정 (앱 「일정 관리」 sched.list)
            val byDay = HashMap<String, MutableList<Pair<String, String>>>()
            try {
                val a = JSONArray(ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).getString("flutter.sched.list", null) ?: "[]")
                for (i in 0 until a.length()) {
                    val o = a.optJSONObject(i) ?: continue
                    byDay.getOrPut(o.optString("d")) { ArrayList() }.add(Pair(o.optString("tm"), o.optString("t")))
                }
            } catch (e: Exception) {}
            // 달력
            val m = month(ctx)
            v.setTextViewText(R.id.df_c_title, "${m.get(Calendar.MONTH) + 1}월" + if (m.get(Calendar.YEAR) != now.get(Calendar.YEAR)) "  ${m.get(Calendar.YEAR)}" else "")
            v.setOnClickPendingIntent(R.id.df_c_prev, bc(ctx, PREV, 301))
            v.setOnClickPendingIntent(R.id.df_c_next, bc(ctx, NEXT, 302))
            val lead = m.get(Calendar.DAY_OF_WEEK) - 1
            val days = m.getActualMaximum(Calendar.DAY_OF_MONTH)
            val rows = (lead + days + 6) / 7
            val cellIds = CELLS
            for (r in 0 until 6) v.setViewVisibility(ROWS[r], if (r < rows) View.VISIBLE else View.GONE)
            for (i in 0 until 42) {
                val id = cellIds[i]
                val d = i - lead + 1
                if (d < 1 || d > days) {
                    v.setTextViewText(id, "")
                    v.setInt(id, "setBackgroundResource", 0)
                    continue
                }
                val k = "${m.get(Calendar.YEAR)}-${m.get(Calendar.MONTH) + 1}-$d"
                val isToday = k == todayKey
                val isSel = k == selKey
                val has = byDay.containsKey(k)
                v.setTextViewText(id, "$d")
                v.setTextColor(id, when {
                    isToday -> 0xFFFFFFFF.toInt()
                    i % 7 == 0 -> 0xFFFF7B7B.toInt()
                    i % 7 == 6 -> 0xFF7FB2FF.toInt()
                    else -> 0xFFE6E7EA.toInt()
                })
                v.setInt(id, "setBackgroundResource", when {
                    isToday -> R.drawable.df_cal_today
                    isSel -> R.drawable.df_cal_sel
                    has -> R.drawable.df_cal_has
                    else -> 0
                })
                v.setOnClickPendingIntent(id, bc(ctx, PICK, 400 + i, k))
            }
            // 오른쪽: 고른 날 일정
            val p = selKey.split("-")
            val sc = Calendar.getInstance().apply { clear(); set(p[0].toInt(), p[1].toInt() - 1, p[2].toInt()) }
            val t0 = Calendar.getInstance().apply { clear(); set(now.get(Calendar.YEAR), now.get(Calendar.MONTH), now.get(Calendar.DAY_OF_MONTH)) }
            val diff = ((sc.timeInMillis - t0.timeInMillis) / 86400000L).toInt()
            val head = when (diff) { 0 -> "오늘"; 1 -> "내일"; -1 -> "어제"; else -> "${sc.get(Calendar.MONTH) + 1}월 ${sc.get(Calendar.DAY_OF_MONTH)}일" }
            v.setTextViewText(R.id.df_c_head, head)
            v.setTextViewText(R.id.df_c_wd, " ${wd[sc.get(Calendar.DAY_OF_WEEK) - 1]}요일")
            val list = (byDay[selKey] ?: mutableListOf()).sortedBy { it.first.ifEmpty { "00:00" } }
            for ((i, e) in ENTRIES.withIndex()) {
                val x = list.getOrNull(i)
                if (x == null) { v.setViewVisibility(e[0], View.GONE); continue }
                v.setViewVisibility(e[0], View.VISIBLE)
                v.setTextViewText(e[1], x.second)
                v.setTextViewText(e[2], x.first.ifEmpty { "하루 종일" })
            }
            v.setViewVisibility(R.id.df_c_empty, if (list.isEmpty()) View.VISIBLE else View.GONE)
            v.setTextViewText(R.id.df_c_more, if (list.size > 4) "외 ${list.size - 4}개" else "")
            v.setInt(R.id.df_c_add, "setColorFilter", Transit.GREEN)
            v.setOnClickPendingIntent(R.id.df_c_add, Transit.open(ctx, "schedule", 51))
            v.setOnClickPendingIntent(R.id.df_c_right, Transit.open(ctx, "schedule", 52))
            return v
        }

        private val CELLS = intArrayOf(R.id.df_c_0, R.id.df_c_1, R.id.df_c_2, R.id.df_c_3, R.id.df_c_4, R.id.df_c_5, R.id.df_c_6, R.id.df_c_7, R.id.df_c_8, R.id.df_c_9, R.id.df_c_10, R.id.df_c_11, R.id.df_c_12, R.id.df_c_13, R.id.df_c_14, R.id.df_c_15, R.id.df_c_16, R.id.df_c_17, R.id.df_c_18, R.id.df_c_19, R.id.df_c_20, R.id.df_c_21, R.id.df_c_22, R.id.df_c_23, R.id.df_c_24, R.id.df_c_25, R.id.df_c_26, R.id.df_c_27, R.id.df_c_28, R.id.df_c_29, R.id.df_c_30, R.id.df_c_31, R.id.df_c_32, R.id.df_c_33, R.id.df_c_34, R.id.df_c_35, R.id.df_c_36, R.id.df_c_37, R.id.df_c_38, R.id.df_c_39, R.id.df_c_40, R.id.df_c_41)
        private val ROWS = intArrayOf(R.id.df_c_row0, R.id.df_c_row1, R.id.df_c_row2, R.id.df_c_row3, R.id.df_c_row4, R.id.df_c_row5)
        private val ENTRIES = listOf(intArrayOf(R.id.df_c_er1, R.id.df_c_e1, R.id.df_c_e1t), intArrayOf(R.id.df_c_er2, R.id.df_c_e2, R.id.df_c_e2t), intArrayOf(R.id.df_c_er3, R.id.df_c_e3, R.id.df_c_e3t), intArrayOf(R.id.df_c_er4, R.id.df_c_e4, R.id.df_c_e4t))
    }
}
'''.replace("PKG", pkg)
open(os.path.join(kdir, "TransitWidget.kt"), "w", encoding="utf-8").write(TRANSIT_KT)

for src, dst in (("assets/icons/w/bus.png", "df_w_bus.png"), ("assets/icons/w/subway.png", "df_w_sub.png")):
    shutil.copy(src, os.path.join(RES, "drawable-nodpi", dst))

ICON = '''<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFF" android:pathData="%s"/>
</vector>
'''
BG = '''<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="%s"/>
    <corners android:radius="%s"/>
</shape>
'''
TV = 'android:layout_width="wrap_content" android:layout_height="wrap_content" android:maxLines="1" android:ellipsize="end"'


def go_btn(bid, iid, src, text):
    return f'''
        <LinearLayout android:id="@+id/{bid}" android:layout_width="0dp" android:layout_height="match_parent" android:layout_weight="1" android:gravity="center" android:orientation="horizontal">
            <ImageView android:id="@+id/{iid}" android:layout_width="20dp" android:layout_height="20dp" android:src="@drawable/{src}" />
            <TextView {TV} android:layout_marginStart="6dp" android:text="{text}" android:textColor="#F2F3F5" android:textSize="13.5sp" />
        </LinearLayout>'''


def bar():
    return '\n        <TextView android:layout_width="1dp" android:layout_height="14dp" android:background="#3A3C43" />'


def list_row(n):
    return f'''
    <LinearLayout android:id="@+id/df_l_r{n}" android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="6dp" android:paddingTop="10dp" android:paddingBottom="10dp"
        android:background="@drawable/df_w_row" android:orientation="vertical" android:gravity="center_vertical" android:paddingStart="12dp" android:paddingEnd="12dp">
        <TextView android:id="@+id/df_l_r{n}t" {TV} android:textColor="#FFFFFF" android:textSize="13sp" android:textStyle="bold" />
        <LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="1dp" android:orientation="horizontal">
            <TextView android:id="@+id/df_l_r{n}a" android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:maxLines="1" android:ellipsize="end" android:textColor="#C9CBD1" android:textSize="11.5sp" />
            <TextView android:id="@+id/df_l_r{n}b" {TV} android:layout_marginStart="8dp" android:textColor="#2FBF71" android:textSize="11.5sp" android:textStyle="bold" />
        </LinearLayout>
    </LinearLayout>'''


files2 = {
    "drawable/df_w_bg.xml": BG % ("#F2141519", "26dp"),
    "drawable/df_w_pill.xml": BG % ("#2A2C33", "20dp"),
    "drawable/df_w_row.xml": BG % ("#1F2127", "13dp"),
    "drawable/df_w_search.xml": ICON % "M15.5,14h-0.79l-0.28,-0.27C15.41,12.59 16,11.11 16,9.5 16,5.91 13.09,3 9.5,3S3,5.91 3,9.5 5.91,16 9.5,16c1.61,0 3.09,-0.59 4.23,-1.57l0.27,0.28v0.79l5,4.99L20.49,19l-4.99,-5zM9.5,14C7.01,14 5,11.99 5,9.5S7.01,5 9.5,5 14,7.01 14,9.5 11.99,14 9.5,14z",
    "drawable/df_w_refresh.xml": ICON % "M17.65,6.35C16.2,4.9 14.21,4 12,4c-4.42,0 -7.99,3.58 -7.99,8s3.57,8 7.99,8c3.73,0 6.84,-2.55 7.73,-6h-2.08c-0.82,2.33 -3.04,4 -5.65,4 -3.31,0 -6,-2.69 -6,-6s2.69,-6 6,-6c1.66,0 3.14,0.69 4.22,1.78L13,11h7V4l-2.35,2.35z",
    "layout/df_go_widget.xml": f'''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android" android:layout_width="match_parent" android:layout_height="match_parent"
    android:background="@drawable/df_w_bg" android:gravity="center_vertical" android:orientation="vertical" android:paddingStart="10dp" android:paddingEnd="10dp" android:paddingTop="8dp" android:paddingBottom="8dp">
    <LinearLayout android:layout_width="match_parent" android:layout_height="40dp" android:gravity="center_vertical" android:orientation="horizontal">
        <LinearLayout android:id="@+id/df_go_logo" android:layout_width="wrap_content" android:layout_height="match_parent" android:gravity="center_vertical" android:orientation="horizontal" android:paddingStart="4dp" android:paddingEnd="10dp">
            <ImageView android:layout_width="26dp" android:layout_height="26dp" android:src="@mipmap/ic_launcher" />
            <TextView {TV} android:layout_marginStart="7dp" android:text="니즈콕" android:textColor="#FFFFFF" android:textSize="15sp" android:textStyle="bold" />
        </LinearLayout>
        <LinearLayout android:id="@+id/df_go_search" android:layout_width="0dp" android:layout_height="36dp" android:layout_weight="1" android:background="@drawable/df_w_pill" android:gravity="center_vertical" android:orientation="horizontal" android:paddingStart="14dp" android:paddingEnd="14dp">
            <ImageView android:id="@+id/df_go_i_search" android:layout_width="18dp" android:layout_height="18dp" android:src="@drawable/df_w_search" />
            <TextView {TV} android:layout_marginStart="8dp" android:text="어디 가세요?" android:textColor="#B5B7BE" android:textSize="14sp" />
        </LinearLayout>
    </LinearLayout>
    <LinearLayout android:layout_width="match_parent" android:layout_height="44dp" android:layout_marginTop="6dp" android:background="@drawable/df_w_row" android:gravity="center_vertical" android:orientation="horizontal">{go_btn("df_go_bus", "df_go_i_bus", "df_w_bus", "버스")}{bar()}{go_btn("df_go_sub", "df_go_i_sub", "df_w_sub", "지하철")}{bar()}{go_btn("df_go_car", "df_go_i_car", "df_car_icon", "내 차")}
    </LinearLayout>
</LinearLayout>
''',
    "layout/df_bus_widget.xml": f'''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android" android:id="@+id/df_bus_root" android:layout_width="match_parent" android:layout_height="match_parent"
    android:background="@drawable/df_w_bg" android:orientation="vertical" android:gravity="center_vertical" android:paddingStart="18dp" android:paddingEnd="12dp" android:paddingTop="8dp" android:paddingBottom="8dp">
    <LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content" android:gravity="center_vertical" android:orientation="horizontal">
        <TextView android:id="@+id/df_bus_stop" android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:maxLines="1" android:ellipsize="end" android:textColor="#FFFFFF" android:textSize="15sp" android:textStyle="bold" />
        <TextView android:id="@+id/df_bus_time" {TV} android:textColor="#8E9098" android:textSize="11sp" />
        <ImageView android:id="@+id/df_bus_ref" android:layout_width="32dp" android:layout_height="32dp" android:padding="6dp" android:src="@drawable/df_w_refresh" android:alpha="0.75" />
    </LinearLayout>
    <LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="2dp" android:gravity="center_vertical" android:orientation="horizontal">
        <LinearLayout android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:orientation="vertical">
            <LinearLayout android:layout_width="wrap_content" android:layout_height="wrap_content" android:gravity="center_vertical" android:orientation="horizontal">
                <ImageView android:id="@+id/df_bus_icon" android:layout_width="17dp" android:layout_height="17dp" android:src="@drawable/df_w_bus" />
                <TextView android:id="@+id/df_bus_no" {TV} android:layout_marginStart="6dp" android:textColor="#FFFFFF" android:textSize="15sp" android:textStyle="bold" />
            </LinearLayout>
            <TextView android:id="@+id/df_bus_to" {TV} android:layout_marginTop="1dp" android:textColor="#9A9CA4" android:textSize="11sp" />
        </LinearLayout>
        <LinearLayout android:layout_width="wrap_content" android:layout_height="wrap_content" android:gravity="end" android:orientation="vertical" android:paddingEnd="6dp">
            <TextView android:id="@+id/df_bus_t1" {TV} android:textColor="#2FBF71" android:textSize="15sp" android:textStyle="bold" />
            <TextView android:id="@+id/df_bus_t2" {TV} android:textColor="#C9CBD1" android:textSize="12sp" />
        </LinearLayout>
    </LinearLayout>
</LinearLayout>
''',
    "layout/df_list_widget.xml": f'''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android" android:layout_width="match_parent" android:layout_height="match_parent"
    android:background="@drawable/df_w_bg" android:orientation="vertical" android:padding="10dp">
    <LinearLayout android:id="@+id/df_l_head" android:layout_width="match_parent" android:layout_height="30dp" android:gravity="center_vertical" android:orientation="horizontal" android:paddingStart="4dp">
        <ImageView android:layout_width="20dp" android:layout_height="20dp" android:src="@mipmap/ic_launcher" />
        <TextView android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:layout_marginStart="7dp" android:text="니즈콕 · 버스·지하철" android:textColor="#FFFFFF" android:textSize="13sp" android:textStyle="bold" android:maxLines="1" />
        <TextView android:id="@+id/df_l_time" {TV} android:textColor="#8E9098" android:textSize="11sp" />
        <ImageView android:id="@+id/df_l_ref" android:layout_width="30dp" android:layout_height="30dp" android:padding="6dp" android:src="@drawable/df_w_refresh" android:alpha="0.75" />
    </LinearLayout>
    <TextView android:id="@+id/df_l_empty" android:layout_width="match_parent" android:layout_height="0dp" android:layout_weight="1" android:gravity="center" android:text="니즈콕을 한 번 열면 우리 단지 버스·지하철이 나와요" android:textColor="#9A9CA4" android:textSize="12sp" android:visibility="gone" />{list_row(1)}{list_row(2)}{list_row(3)}
</LinearLayout>
''',
}


def info(name, w, h, cw, ch, desc):
    return f'''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="{w}dp" android:minHeight="{h}dp" android:minResizeWidth="180dp" android:minResizeHeight="40dp"
    android:targetCellWidth="{cw}" android:targetCellHeight="{ch}" android:resizeMode="horizontal|vertical" android:updatePeriodMillis="0"
    android:initialLayout="@layout/{name}" android:previewLayout="@layout/{name}" android:description="@string/{desc}" android:widgetCategory="home_screen" />
'''


# 12-05 대표님: 처음 놓을 때 한 칸 더 크게 나와 줄여야 했음 → 칸 수 계산(70×칸−30dp)에 맞춰 높이를 줄임 (1칸=40, 2칸=110)
files2["xml/df_go_widget_info.xml"] = info("df_go_widget", 250, 40, 4, 1, "df_go_desc")
files2["xml/df_bus_widget_info.xml"] = info("df_bus_widget", 250, 40, 4, 1, "df_bus_desc")
files2["xml/df_list_widget_info.xml"] = info("df_list_widget", 250, 110, 4, 2, "df_list_desc")
files2["values/df_transit_widgets.xml"] = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="df_go_label">니즈콕 바로가기</string>
    <string name="df_go_desc">어디 가세요? · 버스 · 지하철 · 내 차로 바로 들어가요</string>
    <string name="df_bus_label">단지 앞 버스</string>
    <string name="df_bus_desc">자주 타는 버스가 몇 분 뒤 오는지 보여 줘요</string>
    <string name="df_list_label">버스·지하철 도착</string>
    <string name="df_list_desc">우리 단지 버스와 가까운 역 열차를 한 번에 봐요</string>
</resources>
'''
for name, body in files2.items():
    open(os.path.join(RES, name), "w", encoding="utf-8").write(body if body.startswith("<?xml") else '<?xml version="1.0" encoding="utf-8"?>\n' + body)

s = open(MANIFEST, encoding="utf-8").read()
if "GoWidget" not in s:
    rec = ""
    for cls, label, info_name, extra in (("GoWidget", "df_go_label", "df_go_widget_info", ""),
                                         ("BusWidget", "df_bus_label", "df_bus_widget_info", '\n                <action android:name="PKG.TRANSIT_REFRESH" />'),
                                         ("ListWidget", "df_list_label", "df_list_widget_info", '\n                <action android:name="PKG.TRANSIT_REFRESH" />')):
        rec += f'''
        <receiver android:name=".{cls}" android:exported="false" android:label="@string/{label}">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />{extra}
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/{info_name}" />
        </receiver>
'''.replace("PKG", pkg)
    s = s.replace("</application>", rec + "    </application>", 1)
    open(MANIFEST, "w", encoding="utf-8").write(s)
print("바로가기·버스·도착 목록 위젯 넣음")

def cal_rows():
    out = ""
    for r in range(6):
        cells = "".join(f"""
            <FrameLayout android:layout_width="0dp" android:layout_height="match_parent" android:layout_weight="1">
                <TextView android:id="@+id/df_c_{r * 7 + c}" android:layout_width="21dp" android:layout_height="21dp" android:layout_gravity="center" android:gravity="center" android:textColor="#E6E7EA" android:textSize="10.5sp" />
            </FrameLayout>""" for c in range(7))
        out += f"""
        <LinearLayout android:id="@+id/df_c_row{r}" android:layout_width="match_parent" android:layout_height="0dp" android:layout_weight="1" android:orientation="horizontal">{cells}
        </LinearLayout>"""
    return out


def cal_entry(n):
    return f"""
        <LinearLayout android:id="@+id/df_c_er{n}" android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="7dp" android:orientation="horizontal">
            <TextView android:layout_width="3dp" android:layout_height="28dp" android:background="#2FBF71" />
            <LinearLayout android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:layout_marginStart="7dp" android:orientation="vertical">
                <TextView android:id="@+id/df_c_e{n}" android:layout_width="wrap_content" android:layout_height="wrap_content" android:maxLines="1" android:ellipsize="end" android:textColor="#FFFFFF" android:textSize="12.5sp" android:textStyle="bold" />
                <TextView android:id="@+id/df_c_e{n}t" android:layout_width="wrap_content" android:layout_height="wrap_content" android:maxLines="1" android:textColor="#9A9CA4" android:textSize="10.5sp" />
            </LinearLayout>
        </LinearLayout>"""


WDAYS = "".join(f'<TextView android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:gravity="center" android:text="{d}" android:textColor="{c}" android:textSize="9.5sp" />'
                for d, c in zip("일월화수목금토", ["#FF7B7B"] + ["#8E9098"] * 5 + ["#7FB2FF"]))

OVAL = """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">%s</shape>
"""

files3 = {
    "drawable/df_w_add.xml": ICON % "M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z",
    "drawable/df_cal_today.xml": OVAL % '<solid android:color="#17924F"/>',
    "drawable/df_cal_sel.xml": OVAL % '<solid android:color="#3A3D45"/>',
    "drawable/df_cal_has.xml": OVAL % '<stroke android:width="1dp" android:color="#2FBF71"/>',
    "layout/df_sched_widget.xml": f"""<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android" android:layout_width="match_parent" android:layout_height="match_parent"
    android:background="@drawable/df_w_bg" android:orientation="horizontal" android:padding="12dp">
    <LinearLayout android:layout_width="0dp" android:layout_height="match_parent" android:layout_weight="1" android:orientation="vertical">
        <LinearLayout android:layout_width="match_parent" android:layout_height="24dp" android:gravity="center_vertical" android:orientation="horizontal" android:paddingStart="4dp">
            <TextView android:id="@+id/df_c_title" android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:maxLines="1" android:textColor="#FFFFFF" android:textSize="14sp" android:textStyle="bold" />
            <TextView android:id="@+id/df_c_prev" android:layout_width="26dp" android:layout_height="24dp" android:gravity="center" android:text="‹" android:textColor="#C9CBD1" android:textSize="18sp" />
            <TextView android:id="@+id/df_c_next" android:layout_width="26dp" android:layout_height="24dp" android:gravity="center" android:text="›" android:textColor="#C9CBD1" android:textSize="18sp" />
        </LinearLayout>
        <LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="2dp" android:orientation="horizontal">{WDAYS}</LinearLayout>{cal_rows()}
    </LinearLayout>
    <TextView android:layout_width="1dp" android:layout_height="match_parent" android:layout_marginStart="10dp" android:layout_marginEnd="12dp" android:background="#2A2C33" />
    <LinearLayout android:id="@+id/df_c_right" android:layout_width="0dp" android:layout_height="match_parent" android:layout_weight="1" android:orientation="vertical">
        <LinearLayout android:layout_width="match_parent" android:layout_height="24dp" android:gravity="center_vertical" android:orientation="horizontal">
            <TextView android:id="@+id/df_c_head" android:layout_width="wrap_content" android:layout_height="wrap_content" android:textColor="#FFFFFF" android:textSize="14sp" android:textStyle="bold" />
            <TextView android:id="@+id/df_c_wd" android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1" android:textColor="#9A9CA4" android:textSize="11.5sp" />
            <ImageView android:id="@+id/df_c_add" android:layout_width="28dp" android:layout_height="28dp" android:padding="4dp" android:src="@drawable/df_w_add" android:contentDescription="일정 등록" />
        </LinearLayout>
        <TextView android:id="@+id/df_c_empty" android:layout_width="match_parent" android:layout_height="wrap_content" android:layout_marginTop="8dp" android:text="일정이 없어요" android:textColor="#8E9098" android:textSize="12sp" android:visibility="gone" />{cal_entry(1)}{cal_entry(2)}{cal_entry(3)}{cal_entry(4)}
        <TextView android:id="@+id/df_c_more" android:layout_width="wrap_content" android:layout_height="wrap_content" android:layout_marginTop="4dp" android:textColor="#8E9098" android:textSize="10.5sp" />
    </LinearLayout>
</LinearLayout>
""",
    "xml/df_sched_widget_info.xml": """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="250dp" android:minHeight="110dp" android:minResizeWidth="180dp" android:minResizeHeight="90dp"
    android:targetCellWidth="4" android:targetCellHeight="2" android:resizeMode="horizontal|vertical" android:updatePeriodMillis="3600000"
    android:initialLayout="@layout/df_sched_widget" android:previewLayout="@layout/df_sched_widget" android:description="@string/df_sched_desc" android:widgetCategory="home_screen" />
""",
    "values/df_sched_widget.xml": """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="df_sched_label">달력·일정</string>
    <string name="df_sched_desc">작은 달력과 그날 일정 — 일정이 없어도 달력으로 써요</string>
</resources>
""",
}
for name, body in files3.items():
    open(os.path.join(RES, name), "w", encoding="utf-8").write(body if body.startswith("<?xml") else '<?xml version="1.0" encoding="utf-8"?>\n' + body)

s = open(MANIFEST, encoding="utf-8").read()
if "SchedWidget" not in s:
    s = s.replace("</application>", """
        <receiver android:name=".SchedWidget" android:exported="false" android:label="@string/df_sched_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/df_sched_widget_info" />
        </receiver>
    </application>""", 1)
    open(MANIFEST, "w", encoding="utf-8").write(s)
print("일정 위젯 넣음")

# 휴대폰 자동 백업 끄기 (대표님 12-05: 지웠다 다시 깔면 예전 설정이 되살아나 처음 안내·단지 고르기·위치 안내가 안 나옴)
# 휴대폰을 바꿨을 때 되살리기는 로그인 백업(settings_sync)이 맡는다.
s = open(MANIFEST, encoding="utf-8").read()
if 'android:allowBackup="false"' not in s:
    if 'xmlns:tools=' not in s:
        s = s.replace('<manifest xmlns:android="http://schemas.android.com/apk/res/android"', '<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools"', 1)
    s = s.replace("<application", '<application android:allowBackup="false" android:fullBackupContent="false" tools:replace="android:allowBackup"', 1)
    open(MANIFEST, "w", encoding="utf-8").write(s)
print("자동 백업 끔")
