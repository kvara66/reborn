"""D-ID talks API 실제 속도 측정"""
import os, time, requests
from dotenv import load_dotenv

load_dotenv()
DID_API_KEY = os.getenv("DID_API_KEY")
BASE_URL = "https://api.d-id.com"
headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

# reference_face.png 사용 (이미 서버에 있는 파일)
import base64
from pathlib import Path

img_path = Path(__file__).parent / "reference_face.png"
if not img_path.exists():
    print("reference_face.png 없음 — 공개 URL 사용")
    # D-ID 공개 presenter 사용
    source = "https://d-id-public-bucket.s3.us-east-1.amazonaws.com/alice.jpg"
else:
    # 로컬 파일 업로드
    print("로컬 이미지 업로드 중...")
    with open(img_path, "rb") as f:
        r = requests.post(
            f"{BASE_URL}/images",
            headers={"Authorization": f"Basic {DID_API_KEY}", "accept": "application/json"},
            files={"image": ("face.png", f, "image/png")}
        )
    if r.ok:
        source = r.json()["url"]
        print(f"이미지 업로드 완료: {source}")
    else:
        print(f"업로드 실패: {r.text}")
        source = "https://d-id-public-bucket.s3.us-east-1.amazonaws.com/alice.jpg"

print(f"\n이미지 URL: {source[:60]}...")
print("\n[talks API 속도 측정 시작]")

t_start = time.time()
payload = {
    "source_url": source,
    "script": {
        "type": "text",
        "input": "안녕하세요. 보고 싶었어요.",
        "provider": {"type": "microsoft", "voice_id": "ko-KR-SunHiNeural"},
    },
    "config": {"stitch": True, "fluent": True},
}

r = requests.post(f"{BASE_URL}/talks", headers=headers, json=payload, timeout=20)
t_created = time.time() - t_start

if not r.ok:
    print(f"생성 실패: {r.status_code} {r.text}")
    exit()

talk_id = r.json()["id"]
print(f"요청 완료: {t_created:.1f}초")
print(f"Talk ID: {talk_id}")
print("영상 생성 대기 중...")

for i in range(30):
    time.sleep(2)
    r2 = requests.get(f"{BASE_URL}/talks/{talk_id}", headers=headers, timeout=10)
    status = r2.json().get("status")
    elapsed = time.time() - t_start
    print(f"  {elapsed:.1f}초 경과... 상태: {status}")
    if status == "done":
        print(f"\n총 소요시간: {elapsed:.1f}초")
        print(f"결과 URL: {r2.json().get('result_url', '')[:80]}")
        break
    elif status == "error":
        print(f"오류: {r2.json()}")
        break
