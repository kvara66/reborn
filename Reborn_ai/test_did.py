import os
import requests
import time
from dotenv import load_dotenv

load_dotenv()
key = os.getenv("DID_API_KEY")
headers = {
    "Authorization": f"Basic {key}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

IMAGE_URL = "s3://d-id-images-prod/google-oauth2|115916261344895806965/img_FgpTad59_-l9xeRKcCiBh/reference_face.png"

payload_talk = {
    "source_url": IMAGE_URL,
    "script": {
        "type": "text",
        "input": "아이구 우리 강아지, 밥은 먹었니? 할미가 보고싶었단다.",
        "provider": {"type": "microsoft", "voice_id": "ko-KR-SunHiNeural"},
    },
    "config": {"stitch": True, "fluent": True},
}

payload_idle = {
    "source_url": IMAGE_URL,
    "script": {
        "type": "text",
        "input": "<speak><break time=\"5000ms\"/></speak>",
        "provider": {"type": "microsoft", "voice_id": "ko-KR-SunHiNeural"},
        "ssml": True,
    },
    "config": {"stitch": True, "fluent": True},
}

r1 = requests.post("https://api.d-id.com/talks", headers=headers, json=payload_talk)
r2 = requests.post("https://api.d-id.com/talks", headers=headers, json=payload_idle)
print("대화:", r1.status_code, r1.json())
print("아이들:", r2.status_code, r2.json())

id1 = r1.json().get("id")
id2 = r2.json().get("id")

done = {}
for i in range(40):
    time.sleep(3)
    for tid, label in [(id1, "talk"), (id2, "idle")]:
        if tid in done:
            continue
        r = requests.get(f"https://api.d-id.com/talks/{tid}", headers=headers)
        data = r.json()
        status = data.get("status")
        if status == "done":
            done[tid] = data["result_url"]
            print(f"[{label}] 완성")
        elif status == "error":
            print(f"[{label}] 오류: {data}")
            done[tid] = None
    if len(done) == 2:
        break

print()
os.makedirs("output", exist_ok=True)
for tid, label in [(id1, "talk"), (id2, "idle")]:
    url = done.get(tid)
    if not url:
        print(f"{label}: 실패")
        continue
    fname = f"output/sample_{label}.mp4"
    print(f"{label} 다운로드 중...")
    with requests.get(url, stream=True) as r:
        r.raise_for_status()
        with open(fname, "wb") as f:
            for chunk in r.iter_content(8192):
                f.write(chunk)
    size = os.path.getsize(fname)
    print(f"  저장: {fname} ({size // 1024}KB)")
