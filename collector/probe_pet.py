import os, json, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
def go(url, p):
    q = dict(serviceKey=K, **p)
    try:
        t = urllib.request.urlopen(url + "?" + urllib.parse.urlencode(q), timeout=40).read().decode()
    except urllib.error.HTTPError as e:
        t = f"HTTP {e.code} " + e.read().decode()[:200]
    except Exception as e:
        t = "ERR " + str(e)
    print("PET", url.split("go.kr/")[1], "→", t[:1500].replace("\n", " "))
for svc in ["animal_funeral", "animal_funeral_services", "pet_funeral", "animal_cremation", "animal_funeral_homes", "funeral_animal"]:
    go(f"https://apis.data.go.kr/1741000/{svc}/info", dict(pageNo=1, numOfRows=2, returnType="json"))
go("https://apis.data.go.kr/1543061/abandonmentPublicService_v2/abandonmentPublic_v2", dict(pageNo=1, numOfRows=2, _type="json"))
go("https://apis.data.go.kr/1543061/lossInfoService/lossInfo", dict(pageNo=1, numOfRows=2, _type="json"))
