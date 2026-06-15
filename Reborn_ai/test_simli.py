"""Simli API test"""
import asyncio, time, aiohttp, numpy as np

SIMLI_API_KEY = "oz820vusaly2slwo6ho8n"
# 첫 번째 테스트에서 생성된 face ID
FACE_ID = "307204c6-9247-46db-8b2d-148d56aa9b35"
IMAGE_PATH = r"C:\Users\김승원\Downloads\KakaoTalk_20260516_170341219.png"

HDR = {"api-key": SIMLI_API_KEY, "Content-Type": "application/json"}

async def test_simli():
    print("Simli API test")
    print("=" * 40)

    async with aiohttp.ClientSession() as session:

        # 1. 커스텀 face 상태 확인
        print(f"\n[1] Face 상태 확인 (id: {FACE_ID[:8]}...)")
        async with session.get(
            f"https://api.simli.ai/face/{FACE_ID}",
            headers={"api-key": SIMLI_API_KEY},
        ) as resp:
            data = await resp.json()
            print(f"    {resp.status}: {data}")

        # 2. 세션 토큰 - 커스텀 face로 시도
        print(f"\n[2] Session token (custom face)...")
        t = time.time()
        async with session.post(
            "https://api.simli.ai/startAudioToVideoSession",
            headers=HDR,
            json={"apiKey": SIMLI_API_KEY, "faceId": FACE_ID,
                  "isJPG": False, "syncAudio": True},
        ) as resp:
            data = await resp.json()
            print(f"    {resp.status}: {data}")
            token1 = data.get("session_token") or data.get("sessionToken")

        # 3. 세션 토큰 - Simli 기본 아바타로 시도 (레이턴시 측정용)
        print(f"\n[3] Session token (default Simli face - latency test)...")
        t = time.time()
        async with session.post(
            "https://api.simli.ai/startAudioToVideoSession",
            headers=HDR,
            json={"apiKey": SIMLI_API_KEY, "faceId": "tmp9i8ppvvb",
                  "isJPG": False, "syncAudio": True},
        ) as resp:
            data = await resp.json()
            print(f"    {resp.status}: {data}")
            token2 = data.get("session_token") or data.get("sessionToken")
            print(f"    took: {time.time()-t:.2f}s")

        session_token = token1 or token2
        if not session_token:
            print("\nFAIL: no session token")
            return

        # 4. WebSocket - 첫 프레임까지 시간
        print(f"\n[4] WebSocket test...")
        t_start = time.time()
        first_frame_time = None
        frame_count = 0

        ws_url = f"wss://api.simli.ai/LipsyncStream?session_token={session_token}"
        try:
            async with session.ws_connect(ws_url) as ws:
                print(f"    Connected: {time.time()-t_start:.2f}s")
                silence = np.zeros(16000 * 2, dtype=np.int16).tobytes()
                for i in range(0, len(silence), 640):
                    await ws.send_bytes(silence[i:i+640])

                async def recv():
                    nonlocal first_frame_time, frame_count
                    async for msg in ws:
                        if msg.type == aiohttp.WSMsgType.BINARY:
                            frame_count += 1
                            if first_frame_time is None:
                                first_frame_time = time.time() - t_start
                                print(f"    First frame: {first_frame_time:.2f}s !!!")
                            if time.time() - t_start > 5:
                                break
                        elif msg.type in (aiohttp.WSMsgType.ERROR, aiohttp.WSMsgType.CLOSED):
                            print(f"    WS closed")
                            break
                await asyncio.wait_for(recv(), timeout=10)
        except Exception as e:
            print(f"    WS error: {e}")

        print("\n" + "=" * 40)
        if first_frame_time:
            print(f"OK  First frame: {first_frame_time:.2f}s")
            print(f"    Frames: {frame_count}")
        else:
            print("FAIL")
        print("=" * 40)

asyncio.run(test_simli())
