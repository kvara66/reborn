import os, requests, sys, time
sys.path.insert(0, '/workspace/Reborn_ai')
os.chdir('/workspace/Reborn_ai')
from dotenv import load_dotenv
load_dotenv()

DID_API_KEY = os.getenv("DID_API_KEY")
headers_base = {"Authorization": f"Basic {DID_API_KEY}", "accept": "application/json"}

# 서버에 있는 face 파일 찾기
import glob
faces = sorted(glob.glob('/workspace/Reborn_ai/faces/*'))
print(f"face 파일들: {faces}")

if not faces:
    print("face 파일 없음 - 종료")
    sys.exit(1)

face_file = faces[0]
print(f"사용할 face: {face_file}")

# D-ID에 이미지 재업로드
with open(face_file, 'rb') as f:
    ext = os.path.splitext(face_file)[1].lower()
    mime = 'image/png' if ext == '.png' else 'image/jpeg'
    r = requests.post(
        "https://api.d-id.com/images",
        headers=headers_base,
        files={"image": (os.path.basename(face_file), f, mime)}
    )
print(f"이미지 업로드: {r.status_code} {r.text[:200]}")

if not r.ok:
    sys.exit(1)

new_url = r.json().get("url", "")
print(f"새 이미지 URL: {new_url}")

# 새 URL로 stream_create
time.sleep(2)
headers_json = {**headers_base, "Content-Type": "application/json"}
r2 = requests.post("https://api.d-id.com/talks/streams", headers=headers_json, json={
    "source_url": new_url,
    "stream_warmup": True,
    "config": {"stitch": True},
})
print(f"\nstream_create: {r2.status_code} {r2.text[:300]}")

if r2.ok:
    data = r2.json()
    sid = data.get("id")
    sess = data.get("session_id", "")
    print(f"[OK] stream_id={sid}")
    time.sleep(1)
    requests.delete(f"https://api.d-id.com/talks/streams/{sid}", headers=headers_json, json={"session_id": sess})
    print("stream destroyed")
