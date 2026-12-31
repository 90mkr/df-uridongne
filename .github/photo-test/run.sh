#!/bin/bash
PK=kr.designfeel.dongne
mkdir -p out
adb root; sleep 3; adb wait-for-device
adb install -t -r build/app/outputs/flutter-apk/app-debug.apk
pip install pillow >/dev/null 2>&1
python3 - <<'P'
from PIL import Image, ImageDraw, ImageFont
import base64, io, time
im=Image.new('RGB',(1440,1920),(70,72,76)); d=ImageDraw.Draw(im)
for i in range(0,1440,120): d.line([(i,0),(i,1920)],fill=(95,97,102),width=2)
for i in range(0,1920,120): d.line([(0,i),(1440,i)],fill=(95,97,102),width=2)
d.rectangle([600,860,720,1160],fill=(225,225,220)); d.rectangle([600,960,720,1010],fill=(120,180,60))
f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',34)
d.text((626,915),'B1',font=f,fill=(60,130,40)); d.text((612,966),'04 b',font=f,fill='white')
for n,p in {'1':(20,10),'2':(1390,10),'3':(20,1870),'4':(1390,1870)}.items(): d.text(p,n,font=f,fill='yellow')
b=io.BytesIO(); im.save(b,'JPEG',quality=72); s=base64.b64encode(b.getvalue()).decode()
open('p.xml','w').write("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n<string name=\"flutter.parking.car\">{&quot;y&quot;:37.39,&quot;x&quot;:126.63,&quot;t&quot;:%d,&quot;m&quot;:&quot;&quot;,&quot;f&quot;:0}</string>\n<string name=\"flutter.parking.carPhoto\">%s</string>\n</map>\n"%(time.time()*1000,s))
P
D=/data/data/$PK
adb push p.xml /data/local/tmp/p.xml
adb shell "mkdir -p $D/shared_prefs && cp /data/local/tmp/p.xml $D/shared_prefs/FlutterSharedPreferences.xml && chown -R \$(stat -c %u:%g $D) $D/shared_prefs && restorecon -R $D/shared_prefs"
snap() { sleep 2; adb exec-out screencap -p > out/$1.png; }
adb logcat -c
adb shell am start -n $PK/.CarActionActivity -a $PK.CAR_VIEW; sleep 4; snap 1_open
adb shell "input tap 520 1000; input tap 520 1000"; snap 2_doubletap
adb shell input swipe 300 1200 900 700 400; snap 3_drag
adb shell "input tap 520 1000; input tap 520 1000"; snap 4_back
cat > pinch.txt <<'M'
type= raw events
count= 1
speed= 1.0
start data >>
PinchZoom(500,1000,250,700,580,1080,900,1500,20)
M
adb push pinch.txt /data/local/tmp/pinch.txt
adb shell monkey -p $PK -f /data/local/tmp/pinch.txt 1 > out/monkey.txt 2>&1; snap 5_pinch
adb shell input swipe 900 300 200 1500 300; snap 6_edge
adb shell input tap 900 2220; snap 7_close
adb shell dumpsys window | grep mCurrentFocus > out/focus.txt
adb logcat -d -b crash > out/crash.txt
exit 0
