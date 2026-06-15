import os, requests
from dotenv import load_dotenv
load_dotenv('/workspace/Reborn_ai/.env')

DID_API_KEY = os.getenv("DID_API_KEY")
headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "accept": "application/json",
}

# 현재 활성 스트림 목록 조회
resp = requests.get("https://api.d-id.com/talks/streams", headers=headers)
print(f"GET /talks/streams: {resp.status_code}")
if resp.ok:
    data = resp.json()
    streams = data if isinstance(data, list) else data.get("streams", data.get("talks", []))
    print(f"활성 스트림 수: {len(streams)}")
    for s in streams:
        sid = s.get("id", "?")
        status = s.get("status", "?")
        created = s.get("created_at", "?")
        print(f"  stream_id={sid}, status={status}, created={created}")
        # 활성 스트림 삭제
        del_resp = requests.delete(
            f"https://api.d-id.com/talks/streams/{sid}",
            headers=headers,
            json={"session_id": s.get("session_id", "")}
        )
        print(f"  DELETE {sid}: {del_resp.status_code} {del_resp.text[:100]}")
else:
    print(f"에러: {resp.text[:200]}")

# 삭제 후 stream_create 테스트
import sys, time
time.sleep(2)
sys.path.insert(0, '/workspace/Reborn_ai')
os.chdir('/workspace/Reborn_ai')
from did_engine import stream_create, stream_destroy

DID_IMAGE = 'https://d-id-images-prod.s3.amazonaws.com/google-oauth2|115916261344895806965/img_EHqWZB7mLxLoisS7FGJaN/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'
try:
    data = stream_create(DID_IMAGE)
    sid = data.get('id')
    sess = data.get('session_id')
    print(f"\n[stream_create OK] id={sid}")
    time.sleep(2)
    stream_destroy(sid, sess)
    print(f"[stream_destroy OK]")
except Exception as e:
    print(f"\n[stream_create FAIL] {e}")
