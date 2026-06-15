"""Simli SDK latency test"""
import asyncio, time, numpy as np
from simli import SimliClient, SimliConfig

API_KEY = "oz820vusaly2slwo6ho8n"
FACE_IDS = ["tmp9i8ppvvb", "tmp9i8bbq7c"]

async def test(face_id):
    print(f"\nFace: {face_id}")
    t_start = time.time()
    first_frame = None
    count = 0

    config = SimliConfig(faceId=face_id, maxSessionLength=10, maxIdleTime=5)
    client = SimliClient(api_key=API_KEY, config=config)

    try:
        await client.start()
        print(f"  Connected: {time.time()-t_start:.2f}s")

        silence = np.zeros(16000, dtype=np.int16).tobytes()
        await client.send(silence)

        async for frame in client.getVideoStreamIterator():
            count += 1
            if first_frame is None:
                first_frame = time.time() - t_start
                print(f"  First frame: {first_frame:.2f}s !!!")
            if time.time() - t_start > 5:
                break
    except Exception as e:
        print(f"  Error: {e}")
    finally:
        try: await client.stop()
        except: pass

    if first_frame:
        print(f"  RESULT: latency={first_frame:.2f}s, frames={count}")
    else:
        print(f"  RESULT: FAIL")
    return first_frame

async def main():
    print("Simli Latency Test")
    print("=" * 40)
    for fid in FACE_IDS:
        r = await test(fid)
        if r: break
    print("=" * 40)

asyncio.run(main())
