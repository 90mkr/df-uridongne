"""니즈콕 소식 올리기 (12-17) — collector/news/*.json 을 「니즈콕」(운영자) 이름으로 니즈콕 소식(nk_news)에 올림.
문서 이름(id)을 정해 두어 같은 글은 두 번 올라가지 않음. 사진은 관리 페이지와 같이 base64 한 장.
    FIREBASE_SA  파이어베이스 서비스 계정 JSON (깃허브 비밀)
"""
import base64, glob, json, os, sys, urllib.error, urllib.request
from datetime import datetime, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import helper_post as hp

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "news")


def main():
    sa = json.loads(os.environ["FIREBASE_SA"])
    project = sa["project_id"]
    tok = hp.token(sa)
    uid = hp.admin_uid(project, tok)
    for f in sorted(glob.glob(os.path.join(HERE, "*.json"))):
        n = json.load(open(f, encoding="utf-8"))
        ph = []
        if n.get("photo"):
            ph = [base64.b64encode(open(os.path.join(HERE, n["photo"]), "rb").read()).decode()]
        fields = {"cid": "nk_news", "area": "", "cat": "news", "t": n["t"][:60], "b": n["b"][:1000],
                  "uid": uid, "name": hp.NAME, "at": datetime.now(timezone.utc), "n": 0, "done": False,
                  "ph": ph, "th": [], "av": -1, "dong": "", "v": 0}
        url = f"https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents/dn_posts?documentId={n['id']}"
        req = urllib.request.Request(url, data=json.dumps({"fields": {k: hp.fs_val(v) for k, v in fields.items()}}).encode(),
                                     method="POST", headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=30):
                print("  올림:", n["t"])
        except urllib.error.HTTPError as e:
            if e.code == 409:
                print("  이미 올라가 있음:", n["id"])
            else:
                raise


if __name__ == "__main__":
    main()
