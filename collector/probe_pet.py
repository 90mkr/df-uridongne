import os, urllib.request, urllib.parse
K = os.environ.get("DATA_GO_KR_KEY", "").strip()
for svc in ["animal_cemeteries", "animal_crematoriums", "animal_funerals", "pet_funerals", "animal_burial", "animal_funeral_halls",
            "animal_funeral_business", "animal_mortuaries", "pet_funeral_services", "animal_funeral_service", "animal_pharmacies", "animal_funeral_facilities"]:
    q = urllib.parse.urlencode(dict(serviceKey=K, pageNo=1, numOfRows=1, returnType="json"))
    try:
        t = urllib.request.urlopen(f"https://apis.data.go.kr/1741000/{svc}/info?{q}", timeout=40).read().decode()
    except urllib.error.HTTPError as e:
        t = f"HTTP {e.code} " + e.read().decode()[:120]
    except Exception as e:
        t = "ERR " + str(e)
    print("PET", svc, "→", t[:700].replace("\n", " "))
