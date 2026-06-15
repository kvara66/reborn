import os, requests, time
from dotenv import load_dotenv
load_dotenv('/workspace/Reborn_ai/.env')

DID_API_KEY = os.getenv("DID_API_KEY")
SERVER_URL = os.getenv("SERVER_URL", "https://3miwnxl6qoa2ga-8888.proxy.runpod.net")

headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

# serverFaceUrl 형식으로 테스트
import glob
faces = sorted(glob.glob('/workspace/Reborn_ai/faces/*'))
if not faces:
    print("face 파일 없음")
    exit(1)

face_name = os.path.basename(faces[0])
server_face_url = f"{SERVER_URL}/faces/{face_name}"
print(f"serverFaceUrl: {server_face_url}")

# 이 URL로 stream_create
resp = requests.post("https://api.d-id.com/talks/streams", headers=headers, json={
    "source_url": server_face_url,
    "stream_warmup": True,
    "config": {"stitch": True},
})
print(f"stream_create: {resp.status_code}")
print(f"response: {resp.text[:300]}")

if resp.ok:
    data = resp.json()
    sid = data.get("id")
    sess = data.get("session_id", "")
    print(f"[OK] stream_id={sid[:20]}")
    time.sleep(1)
    requests.delete(f"https://api.d-id.com/talks/streams/{sid}", headers=headers, json={"session_id": sess})
    print("stream destroyed OK")
