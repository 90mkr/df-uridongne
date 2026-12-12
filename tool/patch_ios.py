#!/usr/bin/env python3
"""아이폰 기본 파일 손보기 (flutter create 뒤에 실행, 12-05 애플 개발자 가입)
- 앱 이름 「니즈콕」, 묶음 이름 kr.designfeel.dongne
- 위치·카메라·사진 사용 안내 문구 (없으면 앱스토어 심사에서 반려)
- 최소 iOS 15 (파이어베이스 요구)
"""
import pathlib, re, sys

name = sys.argv[1] if len(sys.argv) > 1 else "니즈콕"
root = pathlib.Path("ios")
plist = root / "Runner" / "Info.plist"
s = plist.read_text(encoding="utf-8")

def put(key, val, kind="string"):
    global s
    v = f"<{kind}>{val}</{kind}>" if kind == "string" else f"<{kind}/>"
    if f"<key>{key}</key>" in s:
        s = re.sub(rf"(<key>{key}</key>\s*)<[^>]+>[^<]*(</[^>]+>)?", rf"\g<1>{v}", s, count=1)
    else:
        s = s.replace("<dict>", f"<dict>\n\t<key>{key}</key>\n\t{v}", 1)

put("CFBundleDisplayName", name)
put("CFBundleName", name)
put("NSLocationWhenInUseUsageDescription", "내 주변 약국·화장실·주유소 등 가까운 곳을 보여 드리려고 현재 위치를 사용해요.")
# 위치 라이브러리가 「항상 허용」 기능도 품고 있어서 문구가 없으면 애플이 경고함 (12-06 ITMS-90683) — 앱은 사용 중에만 씀
put("NSLocationAlwaysAndWhenInUseUsageDescription", "내 주변 약국·화장실·주유소 등 가까운 곳을 보여 드리려고 위치를 사용해요. 앱을 쓰는 동안에만 사용해요.")
put("NSCameraUsageDescription", "주차 위치 사진을 찍고 바코드·QR을 읽으려고 카메라를 사용해요.")
put("NSPhotoLibraryUsageDescription", "게시글에 사진을 올리려고 사진 보관함을 사용해요.")
put("NSPhotoLibraryAddUsageDescription", "찍은 주차 사진을 사진 보관함에 저장해요.")
put("NSMicrophoneUsageDescription", "소음 측정기에서 주변 소리 크기를 재려고 마이크를 사용해요. 녹음하거나 저장하지 않아요.")
put("NSMotionUsageDescription", "수평계에서 휴대폰 기울기를 재려고 동작 센서를 사용해요.")
put("ITSAppUsesNonExemptEncryption", "", "false")
put("LSApplicationQueriesSchemes", "", "array")  # 아래에서 채움
s = s.replace("<key>LSApplicationQueriesSchemes</key>\n\t<array/>",
              "<key>LSApplicationQueriesSchemes</key>\n\t<array>\n\t\t<string>tel</string>\n\t\t<string>kakaomap</string>\n\t\t<string>nmap</string>\n\t\t<string>tmap</string>\n\t</array>")
# 구글·카카오·애플 로그인(파이어베이스 웹 로그인 창)이 앱으로 돌아오는 주소 — 파이어베이스 아이폰 앱 ID를 바꾼 꼴
if "CFBundleURLTypes" not in s:
    s = s.replace("<dict>", "<dict>\n\t<key>CFBundleURLTypes</key>\n\t<array>\n\t\t<dict>\n\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n\t\t\t\t<string>app-1-233879188710-ios-545ef5e2da4ce81385f727</string>\n\t\t\t</array>\n\t\t</dict>\n\t</array>", 1)
plist.write_text(s, encoding="utf-8")

# 묶음 이름 + 최소 버전
pbx = root / "Runner.xcodeproj" / "project.pbxproj"
p = pbx.read_text(encoding="utf-8")
p = re.sub(r"PRODUCT_BUNDLE_IDENTIFIER = kr\.designfeel\.dongne(?!\.RunnerTests)[^;]*;", "PRODUCT_BUNDLE_IDENTIFIER = kr.designfeel.dongne;", p)
p = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;", "IPHONEOS_DEPLOYMENT_TARGET = 15.0;", p)
# 아이폰 전용 (아이패드까지 켜 두면 아이패드 스크린샷도 내야 함, 12-06)
p = re.sub(r'TARGETED_DEVICE_FAMILY = "?[0-9,]+"?;', 'TARGETED_DEVICE_FAMILY = 1;', p)
# 애플 팀(개인 가입 Won O Park, 12-05) + 배포 서명(tool/ios_sign.py 가 만드는 프로필) — Runner 에만
team = "A3M6NQ79RS"
if "DEVELOPMENT_TEAM" not in p:
    p = p.replace("PRODUCT_BUNDLE_IDENTIFIER = kr.designfeel.dongne;",
        "PRODUCT_BUNDLE_IDENTIFIER = kr.designfeel.dongne;\n\t\t\t\tDEVELOPMENT_TEAM = " + team + ";"
        "\n\t\t\t\tCODE_SIGN_STYLE = Manual;\n\t\t\t\t\"CODE_SIGN_IDENTITY[sdk=iphoneos*]\" = \"Apple Distribution\";"
        "\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = \"dongne appstore ci\";"
        "\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;")
pbx.write_text(p, encoding="utf-8")

# 애플 로그인 + 푸시 알림 권한 (App ID 에서 켜 둔 것과 같게)
(root / "Runner" / "Runner.entitlements").write_text("""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.applesignin</key>
	<array><string>Default</string></array>
	<key>aps-environment</key>
	<string>production</string>
</dict>
</plist>
""", encoding="utf-8")

pod = root / "Podfile"
if pod.exists():
    t = pod.read_text(encoding="utf-8")
    t = re.sub(r"^#?\s*platform :ios, '[0-9.]+'", "platform :ios, '15.0'", t, flags=re.M)
    pod.write_text(t, encoding="utf-8")
print("아이폰 파일 손봄:", name)
