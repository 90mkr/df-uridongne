"""자동 제작 때 앱 아이콘·첫 화면 색을 넣는다 (flutter create 다음에 실행). 사용: brand.py [web] [android] [ios]
그림 원본: brand/ (대표님 12-02: 글자 없는 노란 핀+손가락 「콕」, 녹색 바탕 입체 아이콘)"""
import os
import re
import shutil
import sys

what = set(sys.argv[1:]) or {"web", "android"}
APP = "니즈콕"  # 앱 이름 (대표님 11-30 우동콕 → 니즈콕 「필요한 걸 콕」)
BLUE = "#027A4E"  # 아이콘·첫 화면 바탕 — 12-01 대표님: 파랑 → 첫 화면 그림과 같은 녹색 (이름은 그대로)
BAR = "#027A4E"  # 웹 설치판 위·아래 띠(theme_color) — 12-01 대표님: 첫 화면(인트로) 녹색과 같게, 파란 띠 없이

if "web" in what and os.path.isdir("web"):
    os.makedirs("web/icons", exist_ok=True)
    for n in ("Icon-192", "Icon-512", "Icon-maskable-192", "Icon-maskable-512"):
        shutil.copy(f"brand/{n}.png", f"web/icons/{n}.png")
    shutil.copy("brand/favicon.png", "web/favicon.png")
    p = "web/index.html"
    if os.path.exists(p):
        s = open(p, encoding="utf-8").read()
        s = re.sub(r"<title>[^<]*</title>", f"<title>{APP}</title>", s)
        s = re.sub(r'(apple-mobile-web-app-title" content=")[^"]*', lambda m: m.group(1) + APP, s)
        s = re.sub(r'(<meta name="theme-color" content=")[^"]*', lambda m: m.group(1) + BAR, s)
        if 'name="theme-color"' not in s:
            s = s.replace("</head>", f'  <meta name="theme-color" content="{BAR}">\n</head>', 1)
        if "dongne-boot" not in s:
            s = s.replace("</head>", f'  <style id="dongne-boot">html,body{{background:{BLUE};}}</style>\n</head>', 1)
        open(p, "w", encoding="utf-8").write(s)
    p = "web/manifest.json"
    if os.path.exists(p):
        s = open(p, encoding="utf-8").read()
        s = re.sub(r'"name":\s*"[^"]*"', f'"name": "{APP}"', s)
        s = re.sub(r'"short_name":\s*"[^"]*"', f'"short_name": "{APP}"', s)
        s = re.sub(r'"background_color":\s*"[^"]*"', f'"background_color": "{BLUE}"', s)
        s = re.sub(r'"theme_color":\s*"[^"]*"', f'"theme_color": "{BAR}"', s)
        open(p, "w", encoding="utf-8").write(s)

if "android" in what and os.path.isdir("android"):
    res = "android/app/src/main/res"
    for d in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
        os.makedirs(f"{res}/mipmap-{d}", exist_ok=True)
        shutil.copy(f"brand/ic_launcher_{d}.png", f"{res}/mipmap-{d}/ic_launcher.png")
    for d in ("drawable", "drawable-v21"):
        p = f"{res}/{d}/launch_background.xml"
        if os.path.exists(p):
            s = open(p, encoding="utf-8").read()
            s = re.sub(r'<item android:drawable="[^"]*"\s*/>', f'<item><color android:color="{BLUE}"/></item>', s, count=1)
            open(p, "w", encoding="utf-8").write(s)
if "ios" in what and os.path.isdir("ios"):
    # 아이폰 아이콘 (12-06): 원본 brand/icon.png(1254, 바탕 꽉 참) → 아이콘 칸의 그림마다 같은 크기로 줄여 덮어씀
    import subprocess
    d = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if not f.endswith(".png"):
            continue
        out = os.path.join(d, f)
        w = int(subprocess.run(["sips", "-g", "pixelWidth", out], capture_output=True, text=True).stdout.split()[-1])
        subprocess.run(["sips", "-s", "format", "png", "-z", str(w), str(w), "brand/icon.png", "--out", out], check=True, capture_output=True)
    print("아이폰 아이콘 넣음")

print("brand ok", what)
