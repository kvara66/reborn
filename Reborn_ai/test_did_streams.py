"""D-ID Streams API 테스트"""
import os
import requests
from dotenv import load_dotenv

load_dotenv()
DID_API_KEY = os.getenv("DID_API_KEY")
BASE_URL = "https://api.d-id.com"

headers = {
    "Authorization": f"Basic {DID_API_KEY}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

# 테스트용 이미지 (공개 URL)
TEST_IMAGE = "https://create-images-results.d-id.com/DefaultPresenters/Aria_f/image.jpeg"

print("=" * 50)
print("D-ID Streams API 테스트")
print("=" * 50)

# 1. 계정 정보 확인
print("\n[1] 계정 크레딧 확인...")
try:
    r = requests.get(f"{BASE_URL}/credits", headers=headers, timeout=10)
    if r.ok:
        d = r.json()
        print(f"    남은 크레딧: {d}")
    else:
        print(f"    실패: {r.status_code} {r.text}")
except Exception as e:
    print(f"    오류: {e}")

# 2. Streams API 테스트
print("\n[2] Streams API 연결 테스트...")
try:
    payload = {
        "source_url": TEST_IMAGE,
        "stream_warmup": True,
    }
    r = requests.post(f"{BASE_URL}/streams", headers=headers, json=payload, timeout=15)
    print(f"    상태코드: {r.status_code}")
    if r.ok:
        data = r.json()
        stream_id = data.get("id")
        session_id = data.get("session_id")
        has_offer = "offer" in data
        has_ice = "ice_servers" in data
        print(f"    ✅ Streams API 사용 가능!")
        print(f"    Stream ID: {stream_id}")
        print(f"    WebRTC Offer 있음: {has_offer}")
        print(f"    ICE Servers 있음: {has_ice}")

        # 스트림 정리
        if stream_id and session_id:
            requests.delete(
                f"{BASE_URL}/streams/{stream_id}",
                headers=headers,
                json={"session_id": session_id},
                timeout=10
            )
            print(f"    스트림 정리 완료")
    else:
        print(f"    ❌ Streams API 안 됨: {r.text}")
        if r.status_code == 402:
            print("    → 현재 요금제에서 지원 안 됨 (업그레이드 필요)")
        elif r.status_code == 401:
            print("    → API 키 문제")
        elif r.status_code == 403:
            print("    → 권한 없음 (요금제 업그레이드 필요)")
except Exception as e:
    print(f"    오류: {e}")

# 3. 일반 talks API 테스트 (폴백용)
print("\n[3] 일반 talks API 속도 테스트...")
import time
try:
    payload = {
        "source_url": TEST_IMAGE,
        "script": {
            "type": "text",
            "input": "안녕하세요",
            "provider": {"type": "microsoft", "voice_id": "ko-KR-SunHiNeural"},
        },
        "config": {"stitch": True},
    }
    t = time.time()
    r = requests.post(f"{BASE_URL}/talks", headers=headers, json=payload, timeout=15)
    elapsed = time.time() - t
    if r.ok:
        talk_id = r.json().get("id")
        print(f"    talks 생성 요청: {elapsed:.1f}초")
        # 완료까지 폴링
        for i in range(20):
            time.sleep(2)
            r2 = requests.get(f"{BASE_URL}/talks/{talk_id}", headers=headers, timeout=10)
            status = r2.json().get("status")
            if status == "done":
                total = time.time() - t
                print(f"    ✅ talks 완료까지: {total:.1f}초")
                break
            elif status == "error":
                print(f"    ❌ talks 오류")
                break
    else:
        print(f"    talks 요청 실패: {r.status_code} {r.text}")
except Exception as e:
    print(f"    오류: {e}")

print("\n" + "=" * 50)
print("테스트 완료")
print("=" * 50)
