"""전국 동네 목록 읽기 (본부) — 「전국 자료」가 만든 store/regions.json (동네 id = k<시군구코드>[_번호], 연수구는 songdo).
기능별 수집기가 전국 249곳을 돌 때 쓴다. 못 받으면 web/data/regions.json(예전 인천·서울 몇 곳)으로.
"""
import json
import os
import urllib.request

URL = "https://raw.githubusercontent.com/90mkr/df-uridongne/store/regions.json"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load():
    try:
        with urllib.request.urlopen(URL, timeout=30) as r:
            j = json.loads(r.read().decode("utf-8"))
            if isinstance(j, dict) and j.get("sido"):
                return j
    except Exception as e:  # noqa: BLE001
        print("  전국 동네 목록 못 받음:", e)
    return json.load(open(os.path.join(ROOT, "web", "data", "regions.json"), encoding="utf-8"))


def local_ready():
    """예전 방식(카카오로 미리 모으는) 동네 id — 송도 등. 카카오 자료를 전국으로 쌓지 않으려고 이곳만 카카오 수집."""
    try:
        reg = json.load(open(os.path.join(ROOT, "web", "data", "regions.json"), encoding="utf-8"))
        return {a["id"] for s in reg.get("sido", []) for a in s.get("areas", []) if a.get("ready")}
    except Exception:  # noqa: BLE001
        return set()
