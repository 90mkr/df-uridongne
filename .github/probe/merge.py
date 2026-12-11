"""전국 249곳 점검 합치기 + 알림 (본부 방만 고침, 대표님 12-11)
「광주·포항에서 0건이면 그게 진짜 불타는 건데, 인천에 앉아서 어떻게 아나」
- parts/*/result.json (조각마다 run.py 결과) 을 하나로 합쳐 out/ 에 점검표·result.json 을 만든다.
- 지난번 결과(checkup-nation 갈래)와 견줘 「새로 빨강이 된 칸」을 찾는다.
- 새 빨강이 있으면 관리자 휴대폰(주제 dn_admin)으로 푸시. 요약은 out/summary.md (아침 김부장 점검이 읽음).
사용: merge.py parts폴더 out폴더
"""
import glob
import json
import os
import shutil
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("NATION", "0")  # html() 만 빌려 씀 — 동네 목록은 안 받음
import run as probe  # noqa: E402

PARTS, OUT = sys.argv[1], sys.argv[2]
os.makedirs(f"{OUT}/img", exist_ok=True)
PREV_URL = "https://raw.githubusercontent.com/90mkr/df-uridongne/checkup-nation/result.json"


def load_rows():
    rows = []
    for f in sorted(glob.glob(f"{PARTS}/*/result.json")):
        d = os.path.dirname(f)
        rows += json.load(open(f, encoding="utf-8"))["rows"]
        for img in glob.glob(f"{d}/img/*.jpg"):
            shutil.copy(img, f"{OUT}/img/")
    order = {}
    try:  # 시도 순서대로 (조각을 섞어 돌았으므로)
        with urllib.request.urlopen("https://raw.githubusercontent.com/90mkr/df-uridongne/store/regions.json", timeout=60) as r:
            reg = json.loads(r.read().decode("utf-8"))
        for sd in reg["sido"]:
            for a in sd["areas"]:
                order[f'{sd["name"]} {a["name"]}'] = len(order)
    except Exception as e:  # noqa: BLE001
        print("동네 순서 못 받음:", e)
    rows.sort(key=lambda r: order.get(r["name"], 9999))
    return rows


def prev_cells():
    try:
        with urllib.request.urlopen(PREV_URL, timeout=30) as r:
            j = json.loads(r.read().decode("utf-8"))
        return {(r["name"], k): v[0] for r in j["rows"] for k, v in r["cells"].items()}, j.get("at", "")
    except Exception as e:  # noqa: BLE001
        print("지난번 결과 없음 (첫 점검):", e)
        return None, ""


def fname(rows):
    m = {}
    for r in rows:
        for fid, v in ((r.get("r") or {}).get("f") or {}).items():
            m[fid] = v.get("name", fid)
    return m


def push(title, body):
    sa = os.environ.get("FIREBASE_SA", "").strip()
    if not sa:
        print("FIREBASE_SA 없음 — 푸시 건너뜀")
        return
    sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "collector"))
    import push_send as ps
    j = json.loads(sa)
    ok = ps.send(j["project_id"], ps.token(j), "dn_admin", title, body, {"open": "checkup"})
    print("관리자 푸시", "보냄" if ok else "실패")


def main():
    rows = load_rows()
    if not rows:
        print("조각 결과가 하나도 없음")
        push("[니즈콕 전국 점검] 점검 실패", "오늘 전국 점검이 결과를 못 냈어요. 김부장이 아침에 확인합니다.")
        return 1
    names = fname(rows)
    prev, prev_at = prev_cells()
    red = [(r["name"], k, v[1]) for r in rows for k, v in r["cells"].items() if v[0] == "red"]
    yel = [(r["name"], k, v[1]) for r in rows for k, v in r["cells"].items() if v[0] == "yellow"]
    new = [x for x in red if prev is not None and prev.get((x[0], x[1])) != "red"]
    fixed = [] if prev is None else [k for k, c in prev.items() if c == "red" and not any(r["name"] == k[0] and r["cells"].get(k[1], ["", ""])[0] == "red" for r in rows)]
    nores = [r["name"] for r in rows if r.get("r") is None]

    with open(f"{OUT}/index.html", "w", encoding="utf-8") as fp:
        fp.write(probe.html(rows).replace("니즈콕 <em>전국 점검표</em>", "니즈콕 <em>전국 249곳 점검표</em>"))
    with open(f"{OUT}/result.json", "w", encoding="utf-8") as fp:
        json.dump({"at": probe.NOW.isoformat(), "rows": rows}, fp, ensure_ascii=False)

    # 기능별로 빨강이 몇 곳인지 (한 기능이 전국에서 무너졌는지 한눈에)
    by_feat = {}
    for n, k, _ in red:
        by_feat.setdefault(names.get(k, k), []).append(n)
    lines = [f"# 니즈콕 전국 점검 {probe.NOW:%Y-%m-%d %H:%M}", "",
             f"- 점검 {len(rows)}곳 · 빨강 {len(red)}칸 · 노랑 {len(yel)}칸 · 결과 못 냄 {len(nores)}곳",
             f"- 지난번({prev_at[:16]}) 대비 새 빨강 {len(new)}칸 · 고쳐진 칸 {len(fixed)}칸" if prev is not None else "- 첫 전국 점검 (지난번 결과 없음)",
             "", "## 기능별 빨강 (많은 순)"]
    for f, ns in sorted(by_feat.items(), key=lambda x: -len(x[1])):
        lines.append(f"- {f}: {len(ns)}곳 — {', '.join(ns[:12])}{' …' if len(ns) > 12 else ''}")
    lines += ["", "## 새로 빨강이 된 칸"] + [f"- {n} · {names.get(k, k)} · {why}" for n, k, why in new[:200]]
    if nores:
        lines += ["", "## 앱이 결과를 못 낸 곳"] + [f"- {n}" for n in nores]
    lines += ["", "## 빨강 전체"] + [f"- {n} · {names.get(k, k)} · {why}" for n, k, why in red]
    with open(f"{OUT}/summary.md", "w", encoding="utf-8") as fp:
        fp.write("\n".join(lines) + "\n")
    print("\n".join(lines[:40]))

    if prev is None:
        if red:
            top = ", ".join(f"{f} {len(ns)}곳" for f, ns in sorted(by_feat.items(), key=lambda x: -len(x[1]))[:3])
            push("[니즈콕 전국 점검] 첫 점검 결과", f"249곳 중 빨강 {len(red)}칸 — {top}")
    elif new:
        top = " · ".join(f"{n} {names.get(k, k)}" for n, k, _ in new[:3])
        push(f"[니즈콕 전국 점검] 새 고장 {len(new)}칸", f"{top}{' 외' if len(new) > 3 else ''} — 김부장이 확인 중")
    return 0


if __name__ == "__main__":
    sys.exit(main())
