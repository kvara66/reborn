import asyncio
import json
import websockets

# 아까 D-ID에 올린 이미지 URL (서버 재시작해도 유효)
IMAGE_URL = "s3://d-id-images-prod/google-oauth2|115916261344895806965/img_FgpTad59_-l9xeRKcCiBh/reference_face.png"

# 테스트용 오디오 (기존 stt_sample.m4a 대신 WAV 파일 사용)
AUDIO_FILE = "stt_sample.m4a"


async def test():
    uri = f"ws://localhost:8000/ws/chat?image_url={IMAGE_URL}"
    print(f"연결 중: {uri}\n")

    async with websockets.connect(uri) as ws:
        # 오디오 파일 읽어서 전송
        with open(AUDIO_FILE, "rb") as f:
            audio_bytes = f.read()

        print(f"오디오 전송 ({len(audio_bytes)//1024}KB)...")
        await ws.send(audio_bytes)

        # 메시지 수신 루프
        while True:
            msg = await asyncio.wait_for(ws.recv(), timeout=120)
            data = json.loads(msg)
            t = data["type"]

            if t == "stt":
                print(f"\n[STT] {data['text']}")
            elif t == "sentence":
                print(f"[LLM+TTS] {data['text']}")
                print(f"          오디오: http://localhost:8000{data['audio_url']}")
            elif t == "video":
                print(f"[D-ID] 영상 완성! audio_id={data['audio_id']}")
                print(f"       {data['video_url'][:80]}...")
            elif t == "done":
                print("\n[완료]")
                break
            elif t == "error":
                print(f"[오류] {data['message']}")
                break


asyncio.run(test())
