#!/usr/bin/env python3
"""아이폰 네이버 지도 부품 버전 고정 (flutter pub get 뒤에 실행, 12-31)
3.24.3 부터 최소 iOS 15 를 요구하는데 flutter_naver_map 은 12 로 적혀 있어 제작이 깨짐 → 잘 되던 3.24.1 로 고정.
flutter_naver_map 이 iOS 15 로 올라오면 이 파일과 부르는 줄을 지우면 됨.
"""
import json, pathlib, re, sys
from urllib.parse import unquote, urlparse

cfg = json.loads(pathlib.Path(".dart_tool/package_config.json").read_text(encoding="utf-8"))
uri = next(p["rootUri"] for p in cfg["packages"] if p["name"] == "flutter_naver_map")
f = pathlib.Path(unquote(urlparse(uri).path)) / "ios" / "flutter_naver_map" / "Package.swift"
s = f.read_text(encoding="utf-8")
t, n = re.subn(r'(SPM-NMapsMap(?:\.git)?",\s*)[^\n]*?\)(,?)[ \t]*\n', r'\1exact: "3.24.1")\2\n', s, count=1)
if n != 1:
    sys.exit("네이버 지도 버전 줄을 못 찾음: " + str(f))
f.write_text(t, encoding="utf-8")
print("네이버 지도 아이폰 부품 3.24.1 고정")
