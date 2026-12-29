"""임시(작업 가지 전용): KRIC 시각표 원본을 통째로 받아 둠 — 행선지 고치기 시험용 (12-29)"""
import collections
import gzip
import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import subway_metro as M  # noqa: E402
import subway_sw as S  # noqa: E402

rows = next(iter(S.sheets(S.get(S.CODE_URL, 60)).values()))
ix = {h: i for i, h in enumerate(rows[0])}
print(rows[0])
st = []
for r in rows[1:]:
    try:
        st.append([r[ix[k]] for k in ("RAIL_OPR_ISTT_CD", "LN_CD", "STIN_CD", "STIN_NM")])
    except (IndexError, KeyError):
        pass
out, bad = {}, []
os.makedirs("web/data/_raw", exist_ok=True)


def one(a):
    (op, ln, c, n), day = a
    if time.time() - S.T0 > 1500:
        return
    x = S.rows_of(op, ln, c, day)
    if not x:
        bad.append([op, ln, c, n, day])
        return
    out["|".join((op, ln, c, day))] = [[str(r.get("trnNo", "")), r.get("arvTm"), r.get("dptTm"), r.get("orgStinCd"), r.get("tmnStinCd")] for r in x if isinstance(r, dict)]


todo = [(s, d) for d in ("8", "9", "7") for s in st if s[0] not in ("BS", "GJ") and not (d == "7" and s[0] in ("S1",))]
print("부를 것", len(todo))
with ThreadPoolExecutor(8) as ex:
    list(ex.map(one, todo))
ends = {}
for c in (310, 407):
    it = M.busan_items(str(c), "1", "0")
    ends[c] = [it[0] if it else None, dict(collections.Counter(f"{x.get('updown')}:{x.get('endcode')}" for x in it))]
with gzip.open("web/data/_raw/raw.json.gz", "wt", encoding="utf-8") as f:
    json.dump({"codes": st, "tt": out, "bad": bad, "busan": ends}, f, ensure_ascii=False, separators=(",", ":"))
print("받음", len(out), "빔", len(bad), "초", int(time.time() - S.T0), ends)

import subprocess  # noqa: E402
sh = lambda *a: subprocess.run(a, check=True, capture_output=True, text=True, env={**os.environ, "GIT_AUTHOR_NAME": "df", "GIT_AUTHOR_EMAIL": "dfmail@naver.com", "GIT_COMMITTER_NAME": "df", "GIT_COMMITTER_EMAIL": "dfmail@naver.com"}).stdout.strip()
b = sh("git", "hash-object", "-w", "web/data/_raw/raw.json.gz")
t = subprocess.run(["git", "mktree"], input=f"100644 blob {b}\traw.json.gz\n", check=True, capture_output=True, text=True).stdout.strip()
c = sh("git", "commit-tree", t, "-m", "지하철 시각표 원본 (시험용, 지워도 됨)")
sh("git", "push", "-f", "origin", f"{c}:refs/heads/subway-raw-1229")
os.remove("web/data/_raw/raw.json.gz")
print("원본 가지에 올림")
