"""역 정보 페이지용 자료 시험 (12-14) — XFER_PROBE 가 켜졌을 때만 돈다. 받은 그대로 찍기만 함."""
import json, os, urllib.parse, urllib.request
if not os.environ.get("XFER_PROBE"):
    raise SystemExit(0)
K = (os.environ.get("KRIC_XFER_KEY") or os.environ.get("KRIC_KEY") or "").strip()
D = os.environ.get("DATA_GO_KR_KEY", "").strip()
def get(u):
    try:
        r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=25)
        return r.read().decode("utf-8", "replace")
    except Exception as e:
        return "ERR " + repr(e)[:150]
base = "https://openapi.kric.go.kr/openapi/"
ops = ["convenientInfo/stationToilet", "convenientInfo/stationDisabledToilet", "convenientInfo/stationDairyRoom",
       "convenientInfo/stationLocker", "convenientInfo/stationElevator", "convenientInfo/stationExit",
       "convenientInfo/stationGateInfo", "convenientInfo/stationCnvFacl", "convenientInfo/stationInfo",
       "vulnerableUserInfo/stationWheelchairLiftLocation", "vulnerableUserInfo/stationElevator",
       "vulnerableUserInfo/stationElevatorLocation", "vulnerableUserInfo/stationEscalator",
       "vulnerableUserInfo/stationDisabledToilet", "trainUseInfo/subwayFare", "stationInfo/stationExitInfo"]
for op in ops:
    q = urllib.parse.urlencode({"serviceKey": K, "format": "json", "railOprIsttCd": "S1", "lnCd": "2", "stinCd": "222"})
    print("== KRIC", op, get(base + op + "?" + q)[:700].replace("\n", " "))
for path in ["B553766/inout/getFstExit", "B553766/inout", "B553766/facility/getFcElvtr", "B553766/facility/getFcRstrm", "B553766/facility"]:
    q = urllib.parse.urlencode({"serviceKey": D, "dataType": "JSON", "pageNo": 1, "numOfRows": 3, "stnNm": "강남"})
    print("== 서울", path, get("https://apis.data.go.kr/" + path + "?" + q)[:700].replace("\n", " "))
