import os, requests, time
from dotenv import load_dotenv

load_dotenv("/workspace/.env")
DID_API_KEY = os.getenv("DID_API_KEY")
SERVER_URL = os.getenv("SERVER_URL", "https://antibody-abrasive-moonlight.ngrok-free.dev")
h = {"Authorization": f"Basic {DID_API_KEY}", "Content-Type": "application/json", "accept": "application/json"}

print("1. D-ID 이미지 업로드...")
with open("/workspace/faces/target_face.png", "rb") as f:
    r = requests.post("https://api.d-id.com/images",
        headers={"Authorization": f"Basic {DID_API_KEY}", "accept": "application/json"},
        files={"image": ("face.png", f, "image/png")}, timeout=30)
if not r.ok:
    print(f"실패: {r.status_code} {r.text[:200]}"); exit(1)
img_url = r.json()["url"]
print(f"완료: {img_url[:60]}")

print("\n2. 아이들 영상 생성...")
r = requests.post("https://api.d-id.com/talks", headers=h, timeout=15, json={
    "source_url": img_url,
    "script": {"type": "audio", "audio_url": f"{SERVER_URL}/audio/silent_5s.wav"},
    "config": {"stitch": True, "pad_audio": 0.0},
})
if not r.ok:
    print(f"실패: {r.status_code} {r.text[:200]}"); exit(1)
talk_id = r.json()["id"]
print(f"talk_id: {talk_id}")

did_url = None
for _ in range(30):
    time.sleep(3)
    r2 = requests.get(f"https://api.d-id.com/talks/{talk_id}", headers=h)
    s = r2.json().get("status")
    print(f"  {s}")
    if s == "done":
        did_url = r2.json()["result_url"]; break
    elif s == "error":
        print(f"오류: {r2.json()}"); exit(1)

if not did_url:
    print("타임아웃"); exit(1)

print("\n3. 영상 다운로드 저장...")
os.makedirs("/workspace/output", exist_ok=True)
with open("/workspace/output/idle_gg.mp4", "wb") as f:
    f.write(requests.get(did_url, timeout=60).content)
print("저장 완료!")

print("\n4. Firestore 업데이트...")
import firebase_admin
from firebase_admin import credentials, firestore
firebase_admin.initialize_app(credentials.Certificate("/workspace/firebase_service_account.json"))
db = firestore.client()
final_url = f"{SERVER_URL}/audio/idle_gg.mp4"
db.collection("users").document("520sq7ez09URBDbdx9p8YNgjmxg2").collection("deceased").document("6bdxZyLyGetwvEAExJKy").update({"idleVideoUrl": final_url, "didImageUrl": img_url})
print(f"완료! URL: {final_url}")
