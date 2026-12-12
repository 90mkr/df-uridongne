"""전국 점검 「다시 해 보기」 기록 (본부 방만 고침, 대표님 12-12)
「빨강이 나오면 얼마 뒤 다시 해 봐서 일시적인지 보고, 계속 안 나오는 곳은 이유를 찾아 점검해야지
 불어난 것 보고 가만히 있으려고 만든 게 아니잖아」

칸(지역|기능)마다 점검할 때의 색을 쌓아 두고 상태를 정한다.
  확인 중  빨강이 처음 나옴 — 다음 재점검을 기다림
  지속     30분 넘게 떨어진 두 번 이상 연속 빨강 — 김부장 「고칠 목록」(todo.md)에 오르고 관리자 푸시
  일시적   빨강이었다가 재점검에서 나옴 — 칸은 초록/노랑으로 돌아가고 「재점검에서 정상」 표시
  고쳐짐   지속이었다가 나옴
칸 값은 [색, 글, 상태] — 관리자 점검판이 세 번째 값으로 「확인 중」과 「지속」을 나눠 그린다.
"""
import json
import os
import sys
import urllib.request
from datetime import datetime, timedelta

STUCK_GAP = timedelta(minutes=30)   # 이 이상 떨어져서 두 번 연속 빨강이면 지속
KEEP_OK = timedelta(days=2)         # 일시적·고쳐짐 기록은 이틀 보이고 지움
RAW = "https://raw.githubusercontent.com/90mkr/df-uridongne/checkup-nation/"


def load_prev(folder=None):
    """지난 result.json · track.json — 폴더(갈래를 받아 둔 곳)가 있으면 거기서, 없으면 인터넷에서"""
    def get(name):
        if folder:
            try:
                return json.load(open(f"{folder}/{name}", encoding="utf-8"))
            except Exception:  # noqa: BLE001
                return None
        try:
            with urllib.request.urlopen(RAW + name, timeout=30) as r:
                return json.loads(r.read().decode("utf-8"))
        except Exception:  # noqa: BLE001
            return None
    return get("result.json"), (get("track.json") or {})


def cause(feat, why):
    """빨강 글로 원인 갈래를 어림 (김부장이 처음 볼 곳)"""
    w = why or ""
    if "서버 응답" in w or "공공데이터" in w:
        return "공공데이터 서버"
    if "시간 초과" in w or "느림" in w:
        return "응답 지연"
    if "0곳" in w or " 0 " in w or "없음" in w or "못 받음" in w:
        return "자료 0건"
    if "오류" in w:
        return "앱 오류"
    return "기타"


def update(rows, track, now, checked=None):
    """rows 의 칸 색으로 track 을 고치고, 칸에 상태(세 번째 값)를 붙인다.
    checked: 이번에 실제로 다시 연 지역 이름들 (None 이면 전부 — 아침 전국 점검)
    돌려줌: 이번에 새로 「지속」이 된 칸 목록 [(지역, 기능, 글)]"""
    iso = now.isoformat(timespec="minutes")
    newly = []
    seen = set()
    for r in rows:
        name = r["name"]
        fresh = checked is None or name in checked
        for k, v in list(r["cells"].items()):
            if len(v) > 3:  # 지난번에 붙인 상태 글을 떼고 원래 글로
                v = r["cells"][k] = [v[0], v[3]]
            key = f"{name}|{k}"
            seen.add(key)
            t = track.get(key)
            if fresh:
                if v[0] == "red":
                    if not t or t.get("st") in ("일시적", "고쳐짐"):
                        t = {"first": iso, "hist": []}
                    t["hist"] = (t.get("hist", []) + [[iso, "red"]])[-12:]
                    t["why"] = v[1]
                    t["cause"] = cause(k, v[1])
                    reds = []
                    for at, c in reversed(t["hist"]):
                        if c != "red":
                            break
                        reds.append(datetime.fromisoformat(at))
                    stuck = len(reds) >= 2 and reds[0] - reds[-1] >= STUCK_GAP
                    if stuck and t.get("st") != "지속":
                        newly.append((name, k, v[1]))
                    t["st"] = "지속" if stuck else "확인 중"
                    track[key] = t
                elif t and t.get("st") in ("확인 중", "지속"):
                    t["hist"] = (t.get("hist", []) + [[iso, v[0]]])[-12:]
                    t["st"] = "고쳐짐" if t["st"] == "지속" else "일시적"
                    t["ok_at"] = iso
                    track[key] = t
            t = track.get(key)
            if not t:
                continue
            st = t.get("st")
            if v[0] == "red" and st in ("확인 중", "지속"):
                n = sum(1 for _, c in t["hist"] if c == "red")
                r["cells"][k] = [v[0], f'{v[1]} · {st}{f" ({n}번 연속)" if n > 1 else ""}'[:90], "stuck" if st == "지속" else "watch", v[1]]
            elif v[0] != "red" and st in ("일시적", "고쳐짐"):
                r["cells"][k] = [v[0], f'{v[1]} · {"재점검에서 정상(일시적)" if st == "일시적" else "고쳐짐"}'[:90], "ok", v[1]]
    # 오래된 정상 기록·사라진 칸 지우기
    for key in list(track):
        t = track[key]
        if key not in seen:
            del track[key]
        elif t.get("st") in ("일시적", "고쳐짐") and now - datetime.fromisoformat(t.get("ok_at", t["first"])) > KEEP_OK:
            del track[key]
    return newly


def todo_md(track, names, now):
    """김부장 「고칠 목록」 — 지속만, 원인 갈래별로"""
    stuck = [(k, t) for k, t in track.items() if t.get("st") == "지속"]
    by = {}
    for k, t in stuck:
        by.setdefault(t.get("cause", "기타"), []).append((k, t))
    lines = [f"# 니즈콕 고칠 목록 (지속 빨강) {now:%Y-%m-%d %H:%M}", "",
             "재점검을 거쳐도 계속 안 나오는 칸만 모았습니다. 일시적이었던 칸은 빠집니다.", "",
             f"- 지속 {len(stuck)}칸 · 확인 중 {sum(1 for t in track.values() if t.get('st') == '확인 중')}칸"
             f" · 재점검에서 나온 칸(일시적) {sum(1 for t in track.values() if t.get('st') == '일시적')}칸"
             f" · 고쳐짐 {sum(1 for t in track.values() if t.get('st') == '고쳐짐')}칸", ""]
    # 한 기능이 여러 곳에서 한꺼번에 무너졌으면 맨 위에
    by_feat = {}
    for k, _ in stuck:
        by_feat.setdefault(k.split("|", 1)[1], []).append(k.split("|", 1)[0])
    wide = [(f, ns) for f, ns in by_feat.items() if len(ns) >= 10]
    if wide:
        lines += ["## 먼저 — 여러 지역에서 한 기능이 함께 안 나옴 (지역 문제가 아니라 기능·자료 문제)"]
        lines += [f"- {names.get(f, f)}: {len(ns)}곳" for f, ns in sorted(wide, key=lambda x: -len(x[1]))]
        lines.append("")
    for c, items in sorted(by.items(), key=lambda x: -len(x[1])):
        lines.append(f"## {c} ({len(items)}칸)")
        for k, t in sorted(items):
            n, f = k.split("|", 1)
            d = f" · 진단: {t['diag']}" if t.get("diag") else ""
            lines.append(f"- {n} · {names.get(f, f)} · {t.get('why', '')} · 처음 {t['first'][5:16].replace('T', ' ')}{d}")
        lines.append("")
    return "\n".join(lines) + "\n"


def push(title, body):
    sa = os.environ.get("FIREBASE_SA", "").strip()
    if not sa:
        print("FIREBASE_SA 없음 — 푸시 건너뜀")
        return
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "collector"))
    import push_send as ps
    j = json.loads(sa)
    ok = ps.send(j["project_id"], ps.token(j), "dn_admin", title, body, {"open": "checkup"})
    print("관리자 푸시", "보냄" if ok else "실패")


