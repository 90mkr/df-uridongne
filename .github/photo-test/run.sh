#!/bin/bash
PK=kr.designfeel.dongne
mkdir -p out
adb root; sleep 3; adb wait-for-device
adb shell settings put global hide_error_dialogs 1; sleep 45
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS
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
adb shell getevent -lp > out/devices.txt
adb shell wm size >> out/devices.txt
python3 - <<'P'
import re
t=open('out/devices.txt').read()
devs=re.split(r'add device \d+: ',t)[1:]
best=None
for d in devs:
    m=re.search(r'ABS_MT_POSITION_X.*?max (\d+)',d); y=re.search(r'ABS_MT_POSITION_Y.*?max (\d+)',d)
    if m and y and (best is None or 'multi_touch_1"' in d): best=(d.split()[0],int(m[1]),int(y[1]))
dev,mx,my=best
W,H=map(int,re.findall(r'size: (\d+)x(\d+)',t)[-1])
def pinch(a,b,c,d,n=25):
    o=[]
    e=lambda t,k,v:o.append(f'sendevent {dev} {t} {k} {v}')
    pos=lambda p:(int(p[0]*mx/W),int(p[1]*my/H))
    for slot,p in ((0,a),(1,c)):
        x,y=pos(p); e(3,47,slot); e(3,57,slot+10); e(3,53,x); e(3,54,y); e(3,58,50)
        if slot==0: e(1,330,1)
        e(0,0,0)
    for i in range(1,n+1):
        for slot,(p,q) in ((0,(a,b)),(1,(c,d))):
            x,y=pos((p[0]+(q[0]-p[0])*i/n,p[1]+(q[1]-p[1])*i/n)); e(3,47,slot); e(3,53,x); e(3,54,y)
        e(0,0,0)
    for slot in (0,1): e(3,47,slot); e(3,57,4294967295)
    e(1,330,0); e(0,0,0)
    return '\n'.join(o)
open('in.sh','w').write(pinch((440,900),(150,300),(580,1080),(950,1650)))
open('back.sh','w').write(pinch((150,300),(440,900),(950,1650),(580,1080)))
P
adb push in.sh back.sh /data/local/tmp/
adb shell sh /data/local/tmp/in.sh; snap 5_pinch
adb shell input swipe 900 300 200 1500 300; snap 6_edge
adb shell sh /data/local/tmp/back.sh; adb shell sh /data/local/tmp/back.sh; snap 6b_pinchback
adb shell input tap 900 2220; snap 7_close
adb shell dumpsys window | grep mCurrentFocus > out/focus.txt
adb shell dumpsys input | grep -iE "Touch Input Mapper|associated|Viewport INTERNAL" | head > out/input.txt
adb logcat -d -b crash > out/crash.txt
exit 0
