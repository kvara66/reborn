import os
import struct
import wave
import requests
import time
from dotenv import load_dotenv

load_dotenv()
key = os.getenv("DID_API_KEY")
did_headers = {
    "Authorization": f"Basic {key}",
    "Content-Type": "application/json",
    "accept": "application/json",
}

IMAGE_URL = "s3://d-id-images-prod/google-oauth2|115916261344895806965/img_FgpTad59_-l9xeRKcCiBh/reference_face.png"

# 1) 5초 무음 WAV 생성
SILENT_WAV = "output/silent_5s.wav"
sample_rate = 24000
duration = 5
num_samples = sample_rate * duration

with wave.open(SILENT_WAV, "w") as wf:
    wf.setnchannels(1)
    wf.setsampwidth(2)
    wf.setframerate(sample_rate)
    wf.writeframes(struct.pack("<" + "h" * num_samples, *([0] * num_samples)))

print(f"무음 WAV 생성: {SILENT_WAV} ({os.path.getsize(SILENT_WAV)//1024}KB)")

# 2) tmpfiles.org에 업로드해서 공개 URL 획득
print("공개 URL 업로드 중...")
with open(SILENT_WAV, "rb") as f:
    resp = requests.post("https://tmpfiles.org/api/v1/upload", files={"file": f})

data = resp.json()
print("응답:", data)
# tmpfiles.org는 url을 https://tmpfiles.org/XXXX/filename.wav 형태로 줌
# 직접 다운로드 URL은 /dl/ 경로
raw_url = data["data"]["url"]
audio_url = raw_url.replace("tmpfiles.org/", "tmpfiles.org/dl/")
print(f"오디오 URL: {audio_url}")

# 3) D-ID에 type=audio로 요청
payload = {
    "source_url": IMAGE_URL,
    "script": {
        "type": "audio",
        "audio_url": audio_url,
    },
    "config": {"stitch": True, "fluent": True},
}

r = requests.post("https://api.d-id.com/talks", headers=did_headers, json=payload)
print("D-ID 요청:", r.status_code, r.json())
talk_id = r.json().get("id")
if not talk_id:
    exit()

for i in range(30):
    time.sleep(3)
    r = requests.get(f"https://api.d-id.com/talks/{talk_id}", headers=did_headers)
    data = r.json()
    status = data.get("status")
    print(f"[{i+1}] {status}")
    if status == "done":
        url = data["result_url"]
        fname = "output/sample_idle.mp4"
        print("다운로드 중...")
        with requests.get(url, stream=True) as resp:
            resp.raise_for_status()
            with open(fname, "wb") as f:
                for chunk in resp.iter_content(8192):
                    f.write(chunk)
        size = os.path.getsize(fname)
        print(f"저장 완료: {fname} ({size // 1024}KB)")
        import subprocess
        subprocess.Popen(["start", "", fname], shell=True)
        break
    elif status == "error":
        print("오류:", data)
        break
