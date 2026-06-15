"""서버 WebSocket으로 실제 파이프라인 전체 테스트"""
import asyncio, json, sys, time, os
sys.path.insert(0, '/workspace/Reborn_ai')
os.chdir('/workspace/Reborn_ai')
from dotenv import load_dotenv
load_dotenv()

async def main():
    import websockets

    UID = '520sq7ez09URBDbdx9p8YNgjmxg2'
    PID = 'Vze1lmh1W8eu6YPaRp7l'
    SERVER = os.getenv("SERVER_URL", "https://3miwnxl6qoa2ga-8888.proxy.runpod.net")
    import glob
    faces = sorted(glob.glob('/workspace/Reborn_ai/faces/*'))
    face_url = f"{SERVER}/faces/{os.path.basename(faces[0])}" if faces else ""
    URL = f'ws://127.0.0.1:8888/ws/chat?uid={UID}&person_id={PID}&image_url={face_url}'

    print(f"WebSocket 연결: {URL[:60]}...")
    t_start = time.time()

    async with websockets.connect(URL, ping_interval=None, open_timeout=15) as ws:
        print(f"[{time.time()-t_start:.1f}s] 연결됨")

        # webrtc_offer 수신 대기 (D-ID stream_create + fallback 포함)
        offer_received = False
        async def wait_for_offer():
            nonlocal offer_received
            try:
                msg = await asyncio.wait_for(ws.recv(), timeout=60)
                data = json.loads(msg)
                if data.get("type") == "webrtc_offer":
                    offer_received = True
                    print(f"[{time.time()-t_start:.1f}s] webrtc_offer 수신 ✅ (stream_id={data.get('stream_id', '')[:20]})")
                else:
                    print(f"[{time.time()-t_start:.1f}s] 기타 메시지: {data.get('type')}")
            except asyncio.TimeoutError:
                print(f"[{time.time()-t_start:.1f}s] webrtc_offer 타임아웃 (D-ID 실패)")

        await wait_for_offer()

        # 음성 데이터 전송 (reference_voice.wav)
        print(f"\n[{time.time()-t_start:.1f}s] 음성 데이터 전송 중...")
        with open('/workspace/Reborn_ai/reference_voice.wav', 'rb') as f:
            audio_bytes = f.read()
        await ws.send(audio_bytes)
        print(f"[{time.time()-t_start:.1f}s] {len(audio_bytes)} bytes 전송 완료")

        # 응답 수신 (stt → sentence → done)
        received = {'stt': False, 'sentence': 0, 'done': False}
        deadline = time.time() + 180  # 3분 타임아웃

        while time.time() < deadline:
            try:
                msg = await asyncio.wait_for(ws.recv(), timeout=10)
                data = json.loads(msg)
                t = data.get("type")
                elapsed = time.time() - t_start

                if t == 'stt':
                    received['stt'] = True
                    print(f"[{elapsed:.1f}s] STT ✅: '{data.get('text', '')}'")
                elif t == 'sentence':
                    received['sentence'] += 1
                    print(f"[{elapsed:.1f}s] 문장 #{received['sentence']}: '{data.get('text', '')[:50]}' audio={data.get('audio_url','')}")
                elif t == 'done':
                    received['done'] = True
                    print(f"[{elapsed:.1f}s] done ✅")
                    break
                elif t == 'error':
                    print(f"[{elapsed:.1f}s] 에러: {data.get('message')}")
                    break
                else:
                    print(f"[{elapsed:.1f}s] {t}: {str(data)[:100]}")
            except asyncio.TimeoutError:
                print(f"[{time.time()-t_start:.1f}s] 수신 대기 중...")
                continue

        print(f"\n=== 결과 ===")
        print(f"webrtc_offer: {'✅' if offer_received else '❌'}")
        print(f"STT: {'✅' if received['stt'] else '❌'}")
        print(f"문장 수: {received['sentence']}")
        print(f"done: {'✅' if received['done'] else '❌'}")
        total = time.time() - t_start
        print(f"총 소요: {total:.1f}s")

asyncio.run(main())
