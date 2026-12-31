"""지하철 「가는 중」 알림 (대표님 12-24) — tool/ride/*.kt 를 앱에 넣고 서비스·권한·채널(dongne/ride)을 잇는다.
자동 제작 때 tool/patch_widget.py 다음에 실행한다.

플레이 콘솔: 앞에 띄우는 서비스(특별 용도)를 쓰므로 「앱 콘텐츠 → 포그라운드 서비스 권한」 신고가 필요하다.
"""
import glob
import os
import re
import sys

# 앱 스위치(ride_ctl.dart 의 kRideGuide)가 꺼져 있으면 서비스·권한도 넣지 않는다 — 플레이 신고가 필요 없게 (대표님 12-31)
if os.environ.get("RIDE") != "1" and "bool.fromEnvironment('RIDE', defaultValue: true)" not in open("lib/features/subway/ride_ctl.dart", encoding="utf-8").read():
    print("지하철 가는 중 알림: 꺼짐 (kRideGuide)")
    sys.exit(0)

MANIFEST = "android/app/src/main/AndroidManifest.xml"
RES = "android/app/src/main/res"
main_kt = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)[0]
kdir = os.path.dirname(main_kt)
mk = open(main_kt, encoding="utf-8").read()
pkg = re.search(r"^package\s+([\w.]+)", mk, re.M).group(1)

for f in ("RideCore.kt", "RideService.kt"):
    s = open(f"tool/ride/{f}", encoding="utf-8").read().replace("package PKG", f"package {pkg}", 1)
    open(os.path.join(kdir, f), "w", encoding="utf-8").write(s)

if "dongne/ride" not in mk:
    hook = "super.configureFlutterEngine(flutterEngine)\n"
    assert hook in mk
    mk = mk.replace(hook, hook + """        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dongne/ride").setMethodCallHandler { call, result ->
            val c = applicationContext
            when (call.method) {
                "start" -> { RideService.prefs(c).edit().clear().putString("json", call.argument<String>("json")).commit(); result.success(RideService.send(c, RideService.START)) }
                "set" -> { RideService.prefs(c).edit().putString("json", call.argument<String>("json")).commit(); result.success(RideService.send(c, RideService.SET)) }
                "get" -> result.success(RideService.load(c))
                "at" -> result.success(RideService.send(c, RideService.AT, call.argument<Int>("i") ?: 0, call.argument<Int>("j") ?: 0))
                "miss" -> result.success(RideService.send(c, RideService.MISS, call.argument<Int>("i") ?: 0))
                "stop" -> result.success(if (RideService.load(c) == null) true else RideService.send(c, RideService.STOP))
                else -> result.notImplemented()
            }
        }
""", 1)
    open(main_kt, "w", encoding="utf-8").write(mk)

os.makedirs(os.path.join(RES, "drawable"), exist_ok=True)
open(os.path.join(RES, "drawable", "df_ride_ic.xml"), "w", encoding="utf-8").write("""<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M12,2C8,2 5,2.5 5,6v9.5C5,17.4 6.6,19 8.5,19L7,20.5V21h2.2l2,-2h1.6l2,2H17v-0.5L15.5,19c1.9,0 3.5,-1.6 3.5,-3.5V6C19,2.5 16,2 12,2zM8.5,17C7.7,17 7,16.3 7,15.5S7.7,14 8.5,14s1.5,0.7 1.5,1.5S9.3,17 8.5,17zM11,10H7V6h4v4zM15.5,17c-0.8,0 -1.5,-0.7 -1.5,-1.5s0.7,-1.5 1.5,-1.5 1.5,0.7 1.5,1.5S16.3,17 15.5,17zM17,10h-4V6h4v4z"/>
</vector>
""")

s = open(MANIFEST, encoding="utf-8").read()
for perm in ("FOREGROUND_SERVICE", "FOREGROUND_SERVICE_SPECIAL_USE", "WAKE_LOCK", "VIBRATE", "POST_PROMOTED_NOTIFICATIONS"):
    if f'"android.permission.{perm}"' not in s:
        s = s.replace("<application", f'<uses-permission android:name="android.permission.{perm}"/>\n    <application', 1)
if ".RideService" not in s:
    s = s.replace("</application>", """
        <service android:name=".RideService" android:exported="false" android:foregroundServiceType="specialUse">
            <property android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="User-started live subway trip guide: shows current station and remaining time, and alerts before the get-off station. Ends on arrival or when the user taps End." />
        </service>
    </application>""", 1)
open(MANIFEST, "w", encoding="utf-8").write(s)
print("지하철 가는 중 알림 넣음")
