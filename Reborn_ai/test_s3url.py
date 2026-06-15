import os, sys, time
sys.path.insert(0, '/workspace/Reborn_ai')
os.chdir('/workspace/Reborn_ai')

# s3:// URL 형식으로 직접 stream_create 테스트
S3_URL = 's3://d-id-images-prod/google-oauth2|115916261344895806965/img_EHqWZB7mLxLoisS7FGJaN/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'

import requests
from dotenv import load_dotenv
load_dotenv()

DID_API_KEY = os.getenv("DID_API_KEY")
headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

print(f"s3:// URL로 stream_create 테스트...")
payload = {
    "source_url": S3_URL,
    "stream_warmup": True,
    "config": {"stitch": True},
}
resp = requests.post("https://api.d-id.com/talks/streams", headers=headers, json=payload)
print(f"status: {resp.status_code}")
print(f"response: {resp.text[:300]}")

if resp.ok:
    data = resp.json()
    sid = data.get("id")
    sess = data.get("session_id", "")
    print(f"\nstream_create OK: {sid}")
    # 생성된 스트림 삭제
    time.sleep(1)
    del_resp = requests.delete(
        f"https://api.d-id.com/talks/streams/{sid}",
        headers=headers,
        json={"session_id": sess}
    )
    print(f"stream_destroy: {del_resp.status_code}")
