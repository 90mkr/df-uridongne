"""전국 버스 정류장 한 벌 — 한 달에 한 번 (본부 방만 고침, 대표님 12-12)
「정류장이 이동하는 것도 아닌데 매일 받아야 되나? 아파트도 일주일 만에 짓는 게 아니잖아 — 수집 기간을 유도리 있게」

국토교통부 TAGO 「버스정류소정보」의 도시별 정류장 목록(getSttnNoList)으로 전국 정류장을 받아
0.1도 칸(가로세로 약 10km)으로 나눠 store 가지 bus/grid/<위도>_<경도>.json 에 둔다.
앱(단지 앞 버스)은 정류장을 찾을 때 이 칸을 먼저 보고, 없을 때만 나라 서버에 묻는다
→ 정류장 찾기에 실시간 한도를 쓰지 않고, 나라 서버가 거부해도(12-12 보령·서산) 정류장은 늘 나온다.
서울은 TAGO 에 없어 따로(앱이 서울시 버스정보로 바로 부름).

    DATA_GO_KR_KEY   공공데이터포털 인증키 (깃허브 비밀)
    OUT              store 폴더 (기본 /tmp/store)
"""
import json
import math
import os
import time
import urllib.parse
import urllib.request
from collections import defaultdict
from datetime import datetime, timedelta, timezone

KEY = os.environ.get("DATA_GO_KR_KEY", "").strip()
OUT = os.environ.get("OUT") or "/tmp/store"
BASE = "https://apis.data.go.kr/1613000/BusSttnInfoInqireService/"
KST = timezone(timedelta(hours=9))
CELL = 0.1


def call(op, params, tries=4):
    key = KEY if "%" in KEY else urllib.parse.quote(KEY, safe="")
    q = f"serviceKey={key}&_type=json&" + urllib.parse.urlencode(params)
    for n in range(tries):
        try:
            with urllib.request.urlopen(f"{BASE}{op}?{q}", timeout=60) as r:
                text = r.read().decode("utf-8", "replace").strip()
            if not text.startswith("{"):
                raise ValueError(text[:120])
            j = json.loads(text)
            resp = j.get("response") or {}
            code = str((resp.get("header") or {}).get("resultCode", ""))
            if code not in ("", "00", "0"):
                raise ValueError(f"결과 코드 {code} {(resp.get('header') or {}).get('resultMsg')}")
            body = resp.get("body") or {}
            items = body.get("items")
            it = items.get("item") if isinstance(items, dict) else None
            lst = [it] if isinstance(it, dict) else (it if isinstance(it, list) else [])
            return lst, int(body.get("totalCount") or len(lst))
        except Exception as e:  # noqa: BLE001
            if n == tries - 1:
                print(f"  ! {op} 실패: {e}")
                return None, 0
            time.sleep(3 * (n + 1))
    return None, 0


def cell(v):
    return f"{math.floor(v / CELL) * CELL:.1f}"


def main():
    if not KEY:
        print("DATA_GO_KR_KEY 가 없어 건너뜁니다")
        return 0
    cities, _ = call("getCtyCodeList", {})
    if not cities:
        print("도시 목록을 못 받음 — 지난 자료 그대로")
        return 1
    grid = defaultdict(list)
    total, failed = 0, []
    for c in cities:
        code, name = c.get("citycode"), c.get("cityname", "")
        got, page = 0, 1
        while True:
            items, cnt = call("getSttnNoList", {"cityCode": code, "numOfRows": 1000, "pageNo": page})
            if items is None:
                failed.append(f"{name}({code})")
                break
            for x in items:
                try:
                    y, xx = float(x.get("gpslati")), float(x.get("gpslong"))
                except (TypeError, ValueError):
                    continue
                nid = str(x.get("nodeid") or "").strip()
                if not nid or not (33 < y < 39 and 124 < xx < 132):
                    continue
                grid[(cell(y), cell(xx))].append({"i": nid, "n": str(x.get("nodenm") or "").strip(), "no": str(x.get("nodeno") or "").strip(),
                                                  "c": int(code), "y": round(y, 6), "x": round(xx, 6)})
                got += 1
            if page * 1000 >= cnt or not items:
                break
            page += 1
            time.sleep(0.1)
        total += got
        print(f"  {name}({code}) {got:,}곳")
    if total < 50000:
        print(f"정류장이 너무 적음({total:,}) — 나라 서버 문제로 보고 지난 자료를 덮지 않음")
        return 1
    d = os.path.join(OUT, "bus", "grid")
    os.makedirs(d, exist_ok=True)
    for f in os.listdir(d):
        os.remove(os.path.join(d, f))
    now = datetime.now(KST).strftime("%Y-%m-%d %H:%M")
    for (la, lo), lst in grid.items():
        with open(os.path.join(d, f"{la}_{lo}.json"), "w", encoding="utf-8") as fp:
            json.dump({"updated": now, "stops": lst}, fp, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(OUT, "bus", "grid_meta.json"), "w", encoding="utf-8") as fp:
        json.dump({"updated": now, "cell": CELL, "stops": total, "cells": len(grid), "failed": failed}, fp, ensure_ascii=False)
    print(f"전국 정류장 {total:,}곳 · 칸 {len(grid)}개 · 못 받은 도시 {len(failed)}곳 {failed[:10]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
