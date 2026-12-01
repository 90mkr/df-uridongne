"""KRIC 역 코드 파일·노선정보 확인 (12-01)"""
import os, json, urllib.request, urllib.parse, io, subprocess, sys
subprocess.run([sys.executable, "-m", "pip", "install", "-q", "openpyxl"], check=False)
import openpyxl
K = os.environ.get("KRIC_KEY", "").strip()
u = "https://data.kric.go.kr/rips/download.file?type=L&id=18&answerId=18&fileId=1"
b = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=60).read()
print("파일", len(b), b[:4])
wb = openpyxl.load_workbook(io.BytesIO(b), read_only=True)
for ws in wb.worksheets:
    rows = list(ws.iter_rows(values_only=True))
    print("시트", ws.title, len(rows))
    for r in rows[:6]:
        print("  ", r)
    sub = [r for r in rows if r and any(isinstance(c, str) and "부산" in c for c in r)][:3]
    print("  부산 예", sub)
def get(q):
    u = "https://openapi.kric.go.kr/openapi/trainUseInfo/subwayRouteInfo?" + urllib.parse.urlencode(dict(serviceKey=K, format="json", **q))
    return urllib.request.urlopen(u, timeout=30).read().decode()
for w, ln in [("01", "1"), ("01", "2"), ("02", "1"), ("03", "1"), ("01", "A1"), ("01", "I2")]:
    print("노선", w, ln, get({"mreaWideCd": w, "lnCd": ln})[:400])
