import sys, os, time
sys.path.insert(0, '/workspace/Reborn_ai')
os.chdir('/workspace/Reborn_ai')

PERSON_ID = 'Vze1lmh1W8eu6YPaRp7l'
REF_WAV = '/workspace/Reborn_ai/reference_voice.wav'

print("=== 1. STT 테스트 ===")
t0 = time.time()
from STT import get_stt_model
model = get_stt_model()
segments, _ = model.transcribe(REF_WAV, language='ko', beam_size=1)
user_text = ''.join(s.text for s in segments).strip()
print(f"[STT OK] {time.time()-t0:.1f}s → '{user_text}'")

if not user_text:
    user_text = "안녕하세요"
    print(f"[STT fallback] 무음 감지, '{user_text}' 사용")

print("\n=== 2. LLM 테스트 ===")
t0 = time.time()
from llm_engine import get_grandmother_response_stream
config = {}
sentences = []
for s in get_grandmother_response_stream(user_text, config, PERSON_ID):
    sentences.append(s)
    print(f"[LLM 문장] '{s}'")
    if len(sentences) >= 2:
        break
print(f"[LLM OK] {time.time()-t0:.1f}s → {len(sentences)}문장")

print("\n=== 3. TTS 테스트 ===")
t0 = time.time()
from direct_stt import synthesize_grandma_voice
if sentences:
    out_file = 'test_out.mp3'
    synthesize_grandma_voice(sentences[0], output_filename=out_file)
    path = f'/workspace/Reborn_ai/output/{out_file}'
    size = os.path.getsize(path) if os.path.exists(path) else 0
    print(f"[TTS OK] {time.time()-t0:.1f}s → {size} bytes")
    if size == 0:
        print("[TTS FAIL] 파일 비어있음")
        sys.exit(1)
else:
    print("[TTS SKIP] LLM 결과 없음")
    sys.exit(1)

print("\n=== 4. D-ID Streams 오디오 전송 테스트 ===")
t0 = time.time()
from did_engine import stream_create, stream_send_audio, stream_destroy
import os as _os

DID_IMAGE = 'https://d-id-images-prod.s3.amazonaws.com/google-oauth2|115916261344895806965/img_EHqWZB7mLxLoisS7FGJaN/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'
SERVER_URL = _os.getenv('SERVER_URL', 'https://3miwnxl6qoa2ga-8888.proxy.runpod.net')

try:
    data = stream_create(DID_IMAGE)
    sid = data.get('id')
    sess = data.get('session_id')
    print(f"[D-ID stream_create OK] id={sid}")

    audio_url = f"{SERVER_URL}/audio/{out_file}"
    import time as _t; _t.sleep(3)
    stream_send_audio(sid, audio_url, sess)
    print(f"[D-ID stream_send_audio OK] {time.time()-t0:.1f}s")

    stream_destroy(sid, sess)
    print("[D-ID stream_destroy OK]")
except Exception as e:
    print(f"[D-ID FAIL] {e}")

print("\n=== 전체 파이프라인 완료 ===")
