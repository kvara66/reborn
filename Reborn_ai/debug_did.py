import os, requests, json
from dotenv import load_dotenv
load_dotenv('/workspace/Reborn_ai/.env')

DID_API_KEY = os.getenv("DID_API_KEY")
print(f"API key set: {'YES' if DID_API_KEY else 'NO'}")

headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

# 1. 계정 상태 확인
resp = requests.get("https://api.d-id.com/credits", headers=headers)
print(f"\n[credits] {resp.status_code}: {resp.text[:300]}")

# 2. 이미지 URL 접근 확인
DID_IMAGE = 'https://d-id-images-prod.s3.amazonaws.com/google-oauth2|115916261344895806965/img_EHqWZB7mLxLoisS7FGJaN/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'
img_resp = requests.head(DID_IMAGE, timeout=10)
print(f"\n[image URL] {img_resp.status_code}")

# 3. stream_create 상세 에러
payload = {
    "source_url": DID_IMAGE,
    "stream_warmup": True,
    "config": {"stitch": True},
}
resp = requests.post("https://api.d-id.com/talks/streams", headers=headers, json=payload)
print(f"\n[stream_create] {resp.status_code}")
print(f"response: {resp.text[:500]}")
