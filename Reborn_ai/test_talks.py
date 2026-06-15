import os, requests
from dotenv import load_dotenv
load_dotenv('/workspace/Reborn_ai/.env')

DID_API_KEY = os.getenv("DID_API_KEY")
headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

# 크레딧 확인
r = requests.get("https://api.d-id.com/credits", headers=headers)
print(f"credits: {r.json().get('credits', [{}])[0] if r.ok else r.text}")

# Talks API 테스트 (간단하게 생성만)
S3_URL = 's3://d-id-images-prod/google-oauth2|115916261344895806965/img_EHqWZB7mLxLoisS7FGJaN/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'
AUDIO = 'https://3miwnxl6qoa2ga-8888.proxy.runpod.net/audio/silent_5s.wav'

r2 = requests.post("https://api.d-id.com/talks", headers=headers, json={
    "source_url": S3_URL,
    "script": {"type": "audio", "audio_url": AUDIO},
})
print(f"\nTalks create: {r2.status_code} {r2.text[:200]}")

# Streams 다시 시도
import time
time.sleep(3)
r3 = requests.post("https://api.d-id.com/talks/streams", headers=headers, json={
    "source_url": S3_URL,
    "stream_warmup": True,
    "config": {"stitch": True},
})
print(f"\nStreams create: {r3.status_code} {r3.text[:300]}")
