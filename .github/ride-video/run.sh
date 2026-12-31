#!/bin/bash
# 가상 안드로이드에서 시연하며 녹화
PK=kr.designfeel.dongne
mkdir -p out
adb shell settings put global window_animation_scale 1
adb shell cmd alarm set-timezone Asia/Seoul || adb shell service call alarm 3 s16 Asia/Seoul
adb shell settings put system screen_off_timeout 1800000
adb shell date
adb shell locksettings set-disabled false # 잠금 화면(밀어서 열기) 켜기
adb emu geo fix 126.637689 37.396735
adb logcat -G 8M; adb logcat -c
stdbuf -oL adb logcat -v time flutter:V '*:S' > out/flutter.log &
flutter test integration_test/ride_demo_test.dart -d emulator-5554 --dart-define=SHOT=true --dart-define=SHOTS=subway > out/test.log 2>&1 &
T=$!
( for i in $(seq 1 500); do adb shell pm grant $PK android.permission.POST_NOTIFICATIONS 2>/dev/null; adb shell pm grant $PK android.permission.ACCESS_FINE_LOCATION 2>/dev/null; adb shell pm grant $PK android.permission.ACCESS_COARSE_LOCATION 2>/dev/null; sleep 2; done ) &
until_mark() { for i in $(seq 1 1500); do grep -q "MARK:$1" out/flutter.log 2>/dev/null && return 0; kill -0 $T 2>/dev/null || return 1; sleep 0.5; done; return 1; }
snap() { adb exec-out screencap -p > out/$1.png; }
until_mark REC || { snap fail; tail -40 out/test.log; exit 1; }
adb shell screenrecord --bit-rate 6000000 --time-limit 178 /sdcard/r.mp4 & R=$!
if until_mark SHADE1; then
  snap 1_app
  adb shell input keyevent HOME; sleep 3
  adb shell cmd statusbar expand-notifications; sleep 6; snap 2_shade
  adb shell dumpsys activity services $PK > out/services.txt
  adb shell dumpsys notification --noredact | grep -A40 "pkg=$PK" > out/notes.txt
  adb shell cmd statusbar collapse; sleep 1
  adb shell input keyevent SLEEP; sleep 2; adb shell input keyevent WAKEUP; sleep 6; snap 3_lock
  adb shell wm dismiss-keyguard; sleep 2
  adb shell am start -n $PK/.MainActivity; sleep 2
fi
if until_mark SHADE2; then
  adb shell cmd statusbar expand-notifications; sleep 7; snap 4_alert
  adb shell dumpsys vibrator_manager | tail -60 > out/vib.txt
  adb shell cmd statusbar collapse
fi
if until_mark SHADE3; then
  snap 5_end
  adb shell cmd statusbar expand-notifications; sleep 5; snap 6_after
  adb shell dumpsys activity services $PK > out/services_after.txt
  adb shell cmd statusbar collapse
fi
sleep 2; adb shell pkill -INT screenrecord; sleep 4
adb pull /sdcard/r.mp4 out/raw.mp4
adb logcat -d -b crash > out/crash.txt
kill $T 2>/dev/null
grep -h MARK out/flutter.log out/test.log | sort -u | head -40
exit 0
