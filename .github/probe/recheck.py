"""전국 점검 「다시 해 보기」 (본부 방만 고침, 대표님 12-12)
빨강이 나온 지역만 얼마 뒤 다시 열어 보고, 일시적이었는지·계속 안 나오는지 가린다 (기록은 track.py).
아침 전국 점검이 끝나면 바로 한 번, 그 뒤 오후에 두 번 더 돈다 (probe-recheck.yml).
계속 안 나오는 칸(지속)은 김부장 「고칠 목록」(todo.md)에 오르고, 새로 지속이 되면 관리자 휴대폰에 알린다.

사용
  recheck.py pick  지난결과폴더 지역목록.json      — 다시 열 지역 고르기 (빨강이 있는 곳)
  recheck.py merge 지난결과폴더 조각폴더           — 다시 연 결과를 지난 결과에 끼워 넣고 기록 고치기 (지난결과폴더에 그대로 씀)
"""
import glob
import json
import os
import shutil
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("NATION", "0")
import run as probe  # noqa: E402
import track as tk  # noqa: E402

KST = timezone(timedelta(hours=9))
NOW = datetime.now(KST)
BRIDGE = "https://dongne-dari.dfmail.workers.dev/dg/1613000/BusSttnInfoInqireService/getCrdntPrxmtSttnList"


def pick(prev, out):
    res, _ = tk.load_prev(prev)
    names = []
    if not 9 <= NOW.hour < 20:
        # 12-14: 깃허브 예약이 몇 시간씩 늦게 돌아 새벽에 다시 열리던 일 — 밤엔 약국·열차 0 이 정상이라 거짓 빨강
        print(f"지금 {NOW:%H:%M} — 밤이라 재점검 건너뜀 (오전 9시~저녁 8시만)")
    elif res and res.get("at"):
        age = NOW - datetime.fromisoformat(res["at"])
        if age > timedelta(hours=20):
            print("지난 점검이 오래됨 — 아침 전국 점검이 안 돈 듯. 재점검 건너뜀")
        else:
            names = [r["name"] for r in res["rows"] if any(v[0] == "red" for v in r["cells"].values())]
    json.dump(names, open(out, "w", encoding="utf-8"), ensure_ascii=False)
    print(f"다시 열 지역 {len(names)}곳")
    gh = os.environ.get("GITHUB_OUTPUT")
    if gh:
        with open(gh, "a") as fp:
            fp.write(f"count={len(names)}\n")


def bus_diag(lat, lng):
    """버스 칸이 빨강이면 공공데이터(TAGO)에 직접 물어 무슨 답이 오는지 적어 둔다"""
    q = urllib.parse.urlencode({"_type": "json", "gpsLati": f"{lat:.6f}", "gpsLong": f"{lng:.6f}", "numOfRows": "5", "pageNo": "1", "_c": "30"})
    try:
        req = urllib.request.Request(f"{BRIDGE}?{q}", headers={"X-App": "dongne", "User-Agent": "Mozilla/5.0 (needzkok checkup)"})
        t0 = datetime.now()
        with urllib.request.urlopen(req, timeout=40) as r:
            body = r.read().decode("utf-8", "replace")
        ms = int((datetime.now() - t0).total_seconds() * 1000)
        try:
            h = json.loads(body)["response"]["header"]
            code, msg = str(h.get("resultCode")), h.get("resultMsg", "")
        except Exception:  # noqa: BLE001
            return f"공공데이터 서버 응답이 이상함 ({body[:60]})"
        if code in ("00", "0"):
            n = body.count('"nodeid"')
            return f"공공데이터는 지금 정상 ({n}곳, {ms / 1000:.1f}초) — 앱 쪽 문제 의심" if n else "공공데이터도 0곳 — 이 위치 둘레에 정류장 자료 없음"
        return f"공공데이터 서버 응답 거부: {msg} (코드 {code})"
    except urllib.error.HTTPError as e:
        # 12-12 밤: 다리(클라우드플레어)가 막히면 버스뿐 아니라 카카오·충전소까지 한꺼번에 안 나옴 — 하루 무료 사용량(10만 건) 초과 의심
        if e.code in (403, 429, 503):
            return f"중간 다리 서버가 막힘 (HTTP {e.code}) — 다리 하루 사용량 초과 의심, 정부 서버 문제 아님"
        return f"공공데이터 서버 응답 없음 (HTTP {e.code})"
    except Exception as e:  # noqa: BLE001
        return f"공공데이터 서버 응답 없음 ({str(e)[:50]})"


def merge(prev, parts):
    res, track = tk.load_prev(prev)
    if not res:
        print("지난 결과 없음")
        return 1
    new = {}
    for f in sorted(glob.glob(f"{parts}/*/result.json")):
        d = os.path.dirname(f)
        for r in json.load(open(f, encoding="utf-8"))["rows"]:
            new[r["name"]] = r
        for img in glob.glob(f"{d}/img/*.jpg"):
            shutil.copy(img, f"{prev}/img/")
    if not new:
        print("다시 연 결과가 없음")
        return 0
    rows = [new.get(r["name"], r) for r in res["rows"]]
    names = {}
    for r in rows:
        for fid, v in ((r.get("r") or {}).get("f") or {}).items():
            names[fid] = v.get("name", fid)
    # 버스 빨강은 공공데이터에 직접 물어 원인을 적는다
    pos = {}
    try:
        with urllib.request.urlopen("https://raw.githubusercontent.com/90mkr/df-uridongne/store/regions.json", timeout=60) as rr:
            reg = json.loads(rr.read().decode("utf-8"))
        pos = {f'{sd["name"]} {a["name"]}': (a["lat"], a["lng"]) for sd in reg["sido"] for a in sd["areas"] if a.get("lat")}
    except Exception as e:  # noqa: BLE001
        print("동네 위치 못 받음:", e)
    newly = tk.update(rows, track, NOW, checked=set(new))
    for r in rows:
        if r["name"] not in new or r["name"] not in pos:
            continue
        for k in ("bus", "버스"):
            t = track.get(f'{r["name"]}|{k}')
            if t and t.get("st") in ("확인 중", "지속"):
                t["diag"] = bus_diag(*pos[r["name"]])
                if t["diag"].startswith("공공데이터 서버"):
                    t["cause"] = "공공데이터 서버"
                elif t["diag"].startswith("중간 다리"):
                    t["cause"] = "중간 다리 서버"
                break
    with open(f"{prev}/result.json", "w", encoding="utf-8") as fp:
        json.dump({"at": res["at"], "rechecked": NOW.isoformat(), "rows": rows}, fp, ensure_ascii=False)
    with open(f"{prev}/track.json", "w", encoding="utf-8") as fp:
        json.dump(track, fp, ensure_ascii=False, indent=0)
    with open(f"{prev}/todo.md", "w", encoding="utf-8") as fp:
        fp.write(tk.todo_md(track, names, NOW))
    with open(f"{prev}/index.html", "w", encoding="utf-8") as fp:
        fp.write(probe.html(rows).replace("니즈콕 <em>전국 점검표</em>", "니즈콕 <em>전국 249곳 점검표</em>"))
    st = {}
    for t in track.values():
        st[t.get("st")] = st.get(t.get("st"), 0) + 1
    print(f"다시 연 곳 {len(new)} · 지속 {st.get('지속', 0)} · 확인 중 {st.get('확인 중', 0)} · 일시적 {st.get('일시적', 0)} · 고쳐짐 {st.get('고쳐짐', 0)} · 새 지속 {len(newly)}")
    if newly:
        top = " · ".join(f"{n} {names.get(k, k)}" for n, k, _ in newly[:3])
        tk.push(f"[니즈콕 점검] 계속 안 나오는 곳 {len(newly)}칸", f"{top}{' 외' if len(newly) > 3 else ''} — 다시 해 봐도 안 나와 고칠 목록에 올림")
    return 0


if __name__ == "__main__":
    if sys.argv[1] == "pick":
        pick(sys.argv[2], sys.argv[3])
    else:
        sys.exit(merge(sys.argv[2], sys.argv[3]))
