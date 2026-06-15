import asyncio
import json
import os
import threading
import urllib.parse
import uuid
from contextlib import asynccontextmanager
from pathlib import Path

from dotenv import load_dotenv
from fastapi import FastAPI, UploadFile, File, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

load_dotenv()

OUTPUT_DIR = Path("output")
FACES_DIR = Path("faces")
OUTPUT_DIR.mkdir(exist_ok=True)
FACES_DIR.mkdir(exist_ok=True)

SERVER_URL = os.getenv("SERVER_URL", "http://localhost:8000")

# Firebase Storage 버킷 이름 (service account에서 읽기)
def _get_storage_bucket():
    return "samsoong-db1.firebasestorage.app"

STORAGE_BUCKET = _get_storage_bucket()


def _upload_to_firebase_storage(content: bytes, dest_path: str, content_type: str) -> str:
    """Firebase Storage에 파일 업로드 후 영구 다운로드 URL 반환"""
    try:
        import firebase_admin
        from firebase_admin import credentials, storage as fb_storage
        if not firebase_admin._apps:
            cred = credentials.Certificate("firebase_service_account.json")
            firebase_admin.initialize_app(cred, {'storageBucket': STORAGE_BUCKET})
        bucket = fb_storage.bucket()
        blob = bucket.blob(dest_path)
        blob.upload_from_string(content, content_type=content_type)
        token = str(uuid.uuid4())
        blob.metadata = {'firebaseStorageDownloadTokens': token}
        blob.patch()
        encoded = urllib.parse.quote(dest_path, safe='')
        return f"https://firebasestorage.googleapis.com/v0/b/{bucket.name}/o/{encoded}?alt=media&token={token}"
    except Exception as e:
        print(f"[Storage] 업로드 실패: {e}")
        return ""


def _ensure_silent_audio():
    """5초 무음 WAV 파일 생성 (없으면)"""
    silent_path = OUTPUT_DIR / "silent_5s.wav"
    if not silent_path.exists():
        import numpy as np
        import soundfile as sf
        silence = np.zeros(int(16000 * 6), dtype=np.float32)
        sf.write(str(silent_path), silence, 16000)
        print("[서버] 무음 WAV 생성 완료")
    return silent_path


def _create_idle_video_for_person(uid: str, person_id: str, image_url: str):
    """고인 이미지로 아이들 영상 생성 → 서버 로컬 저장 후 Firestore URL 업데이트"""
    try:
        from did_engine import create_idle_video
        import requests as req

        # 무음 오디오는 서버 로컬 URL 직접 사용 (Firebase Storage 불필요)
        _ensure_silent_audio()
        silent_url = f"{SERVER_URL}/audio/silent_5s.wav"

        print(f"[서버] 아이들 영상 생성 시작: {person_id}")
        did_video_url = create_idle_video(image_url, silent_url)

        # D-ID 영상 다운로드
        video_resp = req.get(did_video_url, timeout=60)
        if not video_resp.ok:
            print(f"[서버] D-ID 영상 다운로드 실패: {video_resp.status_code}")
            return

        # 서버 로컬 저장 (공개 URL로 서빙)
        local_filename = f"idle_{person_id}.mp4"
        local_path = OUTPUT_DIR / local_filename
        local_path.write_bytes(video_resp.content)
        server_video_url = f"{SERVER_URL}/audio/{local_filename}"

        import firebase_admin
        from firebase_admin import credentials, firestore as fs
        if not firebase_admin._apps:
            cred = credentials.Certificate("firebase_service_account.json")
            firebase_admin.initialize_app(cred, {'storageBucket': STORAGE_BUCKET})
        db = fs.client()
        db.collection("users").document(uid)\
          .collection("deceased").document(person_id)\
          .update({"idleVideoUrl": server_video_url, "voiceReady": True})
        print(f"[서버] 아이들 영상 저장 완료: {server_video_url}")
    except Exception as e:
        print(f"[서버] 아이들 영상 생성 실패: {e}")


_tts_ready = False

def _warmup_tts():
    global _tts_ready
    print("[서버] TTS 워밍업 중 (더미 추론 포함)...")
    try:
        from direct_stt import synthesize_grandma_voice
        import tempfile, os
        tmp = tempfile.mktemp(suffix=".mp3")
        synthesize_grandma_voice("안녕하세요.", output_filename=os.path.basename(tmp))
        # 더미 파일 삭제
        out = Path("output") / os.path.basename(tmp)
        out.unlink(missing_ok=True)
        _tts_ready = True
        print("[서버] TTS 워밍업 완료 (CUDA 커널 컴파일 완료)")
    except Exception as e:
        print(f"[서버] TTS 워밍업 실패: {e}")


def _warmup_stt():
    from STT import get_stt_model
    print("[서버] STT 워밍업 중...")
    get_stt_model()
    print("[서버] STT 워밍업 완료")


def _sync_firestore_to_rag():
    """서버 시작 시 Firestore 데이터를 RAG에 동기화 (누락 방지)"""
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore as fs
        if not firebase_admin._apps:
            cred = credentials.Certificate("firebase_service_account.json")
            firebase_admin.initialize_app(cred)
        db = fs.client()
        from rag import add_memory, list_memories

        users = db.collection("users").stream()
        count = 0
        for user_doc in users:
            uid = user_doc.id
            deceased_list = db.collection("users").document(uid)\
                             .collection("deceased").stream()
            for dec_doc in deceased_list:
                pid = dec_doc.id
                d = dec_doc.to_dict()
                existing = list_memories(person_id=pid)

                memories = []
                if d.get("name"):
                    memories.append(f"이름은 {d['name']}이고 사용자와 {d.get('relation','')} 관계입니다.")
                if d.get("birth"):
                    memories.append(f"생년월일은 {d['birth']}입니다.")
                if d.get("nickname"):
                    memories.append(f"사용자를 '{d['nickname']}'라고 부릅니다.")
                if d.get("intro"):
                    memories.append(f"소개: {d['intro']}")
                if d.get("habits"):
                    memories.append(f"말버릇과 입버릇: {d['habits']}")

                # 이미 있는 내용은 중복 저장 안 함
                for mem in memories:
                    if mem not in existing:
                        add_memory(mem, person_id=pid, metadata={"source": "firestore_sync"})
                        count += 1

                # Q&A 답변도 동기화
                qa_docs = db.collection("users").document(uid)\
                            .collection("deceased").document(pid)\
                            .collection("question_answers")\
                            .order_by("savedAt", direction=fs.Query.DESCENDING)\
                            .limit(1).stream()
                for qa in qa_docs:
                    qa_data = qa.to_dict().get("answers", {})
                    for key, val in qa_data.items():
                        if val and val not in existing:
                            add_memory(f"Q&A 답변: {val}", person_id=pid,
                                       metadata={"source": "firestore_sync"})
                            count += 1

        print(f"[RAG 동기화] 완료 — {count}개 항목 추가")
    except Exception as e:
        print(f"[RAG 동기화] 실패 (무시): {e}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    _ensure_silent_audio()
    threading.Thread(target=_warmup_tts, daemon=True).start()
    threading.Thread(target=_warmup_stt, daemon=True).start()
    threading.Thread(target=_sync_firestore_to_rag, daemon=True).start()
    yield


app = FastAPI(lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/audio", StaticFiles(directory=str(OUTPUT_DIR)), name="audio")
app.mount("/faces", StaticFiles(directory=str(FACES_DIR)), name="faces")


@app.get("/health")
def health():
    return {"status": "ok", "tts_ready": _tts_ready}


class TestStreamSdpRequest(BaseModel):
    stream_id: str
    session_id: str
    sdp: str

class TestStreamIceRequest(BaseModel):
    stream_id: str
    session_id: str
    candidate: str
    sdp_mid: str
    sdp_mline_index: int

class TestClipRequest(BaseModel):
    stream_id: str
    text: str = "안녕하세요! 저는 AI 아바타입니다. 만나서 반갑습니다."

# clips/streams 테스트용 세션 저장소 (talks/streams와 별개)
_test_clip_sessions: dict = {}
_test_clip_session_ids: dict = {}

@app.post("/test/stream_create")
async def test_stream_create():
    from did_engine import stream_create
    # talks/streams API — 커스텀 사진 지원
    image_url = "https://d-id-public-bucket.s3.amazonaws.com/alice.jpg"
    data = stream_create(image_url)
    stream_id = data.get("id")
    if stream_id:
        _test_clip_session_ids[stream_id] = data.get("session_id", "")
    return data


@app.post("/test/stream_sdp")
async def test_stream_sdp(req: TestStreamSdpRequest):
    import requests as _req
    did_key = os.getenv("DID_API_KEY", "")
    session = _test_clip_sessions.get(req.stream_id)
    payload = {"answer": {"type": "answer", "sdp": req.sdp}, "session_id": req.session_id}
    if session:
        resp = session.post(f"https://api.d-id.com/talks/streams/{req.stream_id}/sdp", json=payload, timeout=15)
    else:
        resp = _req.post(f"https://api.d-id.com/talks/streams/{req.stream_id}/sdp", headers={"Authorization": f"Basic {did_key}", "Content-Type": "application/json"}, json=payload, timeout=15)
    print(f"[test/stream_sdp] {resp.status_code} {resp.text[:200]}")
    return {"ok": resp.ok, "status": resp.status_code}


@app.post("/test/stream_ice")
async def test_stream_ice(req: TestStreamIceRequest):
    import requests as _req
    did_key = os.getenv("DID_API_KEY", "")
    session = _test_clip_sessions.get(req.stream_id)
    payload = {"candidate": req.candidate, "sdpMid": req.sdp_mid, "sdpMLineIndex": req.sdp_mline_index, "session_id": req.session_id}
    if session:
        resp = session.post(f"https://api.d-id.com/talks/streams/{req.stream_id}/ice", json=payload, timeout=10)
    else:
        resp = _req.post(f"https://api.d-id.com/talks/streams/{req.stream_id}/ice", headers={"Authorization": f"Basic {did_key}", "Content-Type": "application/json"}, json=payload, timeout=10)
    return {"ok": resp.ok}


@app.post("/test/clip")
async def test_clip(req: TestClipRequest):
    import base64 as _b64
    from did_engine import _stream_sessions
    session = _stream_sessions.get(req.stream_id)
    print(f"[test/clip] session_found={session is not None}, stream_id={req.stream_id}, known_ids={list(_stream_sessions.keys())}")
    did_key = os.getenv("DID_API_KEY", "")
    encoded_key = _b64.b64encode(did_key.encode()).decode()
    payload = {
        "script": {"type": "text", "input": req.text},
        "config": {"stitch": True},
        "session_id": _test_clip_session_ids.get(req.stream_id, ""),
    }
    if session:
        resp = session.post(
            f"https://api.d-id.com/talks/streams/{req.stream_id}/clips",
            headers={"Authorization": f"Basic {encoded_key}"},
            json=payload,
            timeout=15,
        )
    else:
        import requests as _req
        resp = _req.post(
            f"https://api.d-id.com/talks/streams/{req.stream_id}/clips",
            headers={"Authorization": f"Basic {encoded_key}", "Content-Type": "application/json"},
            json=payload,
            timeout=15,
        )
    print(f"[test/clip] {resp.status_code} {resp.text[:200]}")
    return {"status": resp.status_code, "body": resp.json() if resp.content else {}}


class SimliTTSRequest(BaseModel):
    text: str


@app.post("/test/simli_tts")
async def test_simli_tts(req: SimliTTSRequest):
    import base64 as _b64, uuid, wave, struct
    from direct_stt import synthesize_grandma_voice
    filename = f"simli_tts_{uuid.uuid4()}.wav"
    wav_path = synthesize_grandma_voice(req.text, output_filename=filename)
    with wave.open(wav_path, "rb") as wf:
        n_channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        framerate = wf.getframerate()
        frames = wf.readframes(wf.getnframes())
    # Convert to mono PCM16 16kHz if needed
    import numpy as np
    pcm = np.frombuffer(frames, dtype=np.int16)
    if n_channels == 2:
        pcm = pcm[::2]
    if framerate != 16000:
        import scipy.signal as sps
        pcm = sps.resample(pcm, int(len(pcm) * 16000 / framerate)).astype(np.int16)
    audio_b64 = _b64.b64encode(pcm.tobytes()).decode()
    Path(wav_path).unlink(missing_ok=True)
    print(f"[simli_tts] generated {len(pcm)} samples ({len(pcm)/16000:.2f}s)")
    return {"audio_b64": audio_b64, "sample_rate": 16000, "samples": len(pcm)}


class ChatRequest(BaseModel):
    text: str
    person_id: str = ""
    person_info: dict = {}


class MemoryRequest(BaseModel):
    memories: list[str]
    person_id: str = "default"
    source: str = "question_form"


class LetterReplyRequest(BaseModel):
    letters: list[str]
    person_id: str = ""
    person_info: dict = {}


@app.post("/voice_chat")
async def voice_chat(
    file: UploadFile = File(...),
    person_id: str = "",
    uid: str = "",
):
    """음성 파일 → STT → LLM → TTS → 오디오 URL 반환 (HTTP 방식 영통)"""
    loop = asyncio.get_event_loop()
    audio_bytes = await file.read()

    # STT
    tmp_path = OUTPUT_DIR / f"input_{uuid.uuid4()}.wav"
    tmp_path.write_bytes(audio_bytes)
    user_text = ""
    try:
        def run_stt():
            from STT import get_stt_model
            model = get_stt_model()
            segments, _ = model.transcribe(str(tmp_path), language="ko", beam_size=5)
            return "".join(s.text for s in segments).strip()
        user_text = await loop.run_in_executor(None, run_stt)
    except Exception as e:
        print(f"[STT] 오류: {e}")
    finally:
        tmp_path.unlink(missing_ok=True)

    if not user_text.strip():
        return {"error": "음성 인식 실패", "stt_text": ""}

    print(f"[voice_chat] STT: {user_text}")

    config = {}
    if uid and person_id:
        config = await loop.run_in_executor(None, _get_person_config, uid, person_id)

    voice_checkpoint = config.get("voiceCheckpoint", "")
    voice_model = config.get("voiceModel", "")

    # LLM
    from llm_engine import get_response
    response = await loop.run_in_executor(None, get_response, user_text, config, person_id or None)
    print(f"[voice_chat] LLM: {response}")

    # TTS
    audio_id = str(uuid.uuid4())
    try:
        from direct_stt import synthesize_grandma_voice
        def run_tts():
            synthesize_grandma_voice(
                response,
                output_filename=f"{audio_id}.mp3",
                checkpoint=voice_checkpoint or None,
                model=voice_model or None,
            )
        await loop.run_in_executor(None, run_tts)
    except Exception as e:
        print(f"[TTS] 합성 실패: {e}")
        return {"error": f"TTS 실패: {e}", "stt_text": user_text, "response_text": response}

    return {
        "stt_text": user_text,
        "response_text": response,
        "audio_url": f"/audio/{audio_id}.mp3",
    }


@app.post("/chat")
async def chat(req: ChatRequest):
    """문자 채팅용 — 텍스트 입력 → LLM 응답 반환"""
    loop = asyncio.get_event_loop()
    from llm_engine import get_response
    person_info = req.person_info or None
    person_id = req.person_id or None
    response = await loop.run_in_executor(
        None, get_response, req.text, person_info, person_id
    )
    return {"response": response}


@app.post("/letter_reply")
async def letter_reply(req: LetterReplyRequest):
    """일주일치 편지 7통 → 편지체 답장 생성 + RAG 저장"""
    loop = asyncio.get_event_loop()
    from llm_engine import get_letter_reply
    response = await loop.run_in_executor(
        None, get_letter_reply, req.letters, req.person_info or None, req.person_id or None
    )
    return {"response": response}


@app.post("/memories")
async def add_memories(req: MemoryRequest):
    """기억을 RAG DB에 저장 (고인별 분리)"""
    loop = asyncio.get_event_loop()
    from rag import add_memory

    def _save():
        for text in req.memories:
            if text.strip():
                add_memory(text.strip(), person_id=req.person_id,
                           metadata={"source": req.source})

    await loop.run_in_executor(None, _save)
    return {"saved": len([m for m in req.memories if m.strip()])}


@app.post("/face")
async def upload_face(
    file: UploadFile = File(...),
    uid: str = "",
    person_id: str = "",
):
    """고인 사진 업로드 → D-ID 등록 + Firebase Storage 영구 저장 → Firestore 저장"""
    ext = Path(file.filename).suffix or ".jpg"
    face_id = str(uuid.uuid4())
    face_content = await file.read()
    face_path = FACES_DIR / f"{face_id}{ext}"
    face_path.write_bytes(face_content)

    loop = asyncio.get_event_loop()

    # 서버 로컬 URL (공개 HTTP — D-ID가 접근 가능)
    server_face_url = f"{SERVER_URL}/faces/{face_id}{ext}"
    # 파일은 삭제하지 않고 /faces/ 에 영구 보존

    # D-ID에 업로드 (didImageUrl 저장용, 내부 캐시 목적)
    from did_engine import upload_image
    image_url = await loop.run_in_executor(None, upload_image, str(face_path))

    # Firestore 저장 + 아이들 영상 백그라운드 생성
    if uid and person_id:
        try:
            import firebase_admin
            from firebase_admin import credentials, firestore as fs
            if not firebase_admin._apps:
                cred = credentials.Certificate("firebase_service_account.json")
                firebase_admin.initialize_app(cred, {'storageBucket': STORAGE_BUCKET})
            db = fs.client()
            # s3:// URL 그대로 저장 (D-ID API에서 내부 접근 가능, HTTPS 변환하면 403)
            update_data = {
                "serverFaceUrl": server_face_url,
                "didImageUrl": image_url or "",
            }
            db.collection("users").document(uid)\
              .collection("deceased").document(person_id)\
              .update(update_data)

            # 아이들 영상 생성엔 serverFaceUrl 사용 (공개 HTTP URL)
            loop.run_in_executor(
                None, _create_idle_video_for_person, uid, person_id, server_face_url
            )
        except Exception as e:
            print(f"[Firestore] 저장 실패: {e}")

    return {"face_id": face_id, "image_url": server_face_url}


class RegenerateIdleRequest(BaseModel):
    uid: str
    person_id: str

@app.post("/regenerate_idle")
async def regenerate_idle(req: RegenerateIdleRequest):
    """idleVideoUrl 없는 고인 → 아이들 영상 백그라운드 재생성"""
    loop = asyncio.get_event_loop()
    config = await loop.run_in_executor(None, _get_person_config, req.uid, req.person_id)
    idle_url = config.get("idleVideoUrl", "")
    if idle_url:
        return {"status": "already_exists"}
    image_src = config.get("serverFaceUrl") or config.get("faceStorageUrl") or config.get("didImageUrl", "")
    if not image_src:
        return {"status": "no_image"}
    loop.run_in_executor(None, _create_idle_video_for_person, req.uid, req.person_id, image_src)
    return {"status": "generating"}


def _get_person_config(uid: str, person_id: str) -> dict:
    """Firestore에서 고인 설정(음성 가중치, D-ID 이미지) 읽기"""
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore as fs
        if not firebase_admin._apps:
            cred = credentials.Certificate("firebase_service_account.json")
            firebase_admin.initialize_app(cred)
        db = fs.client()
        doc = db.collection("users").document(uid)\
                .collection("deceased").document(person_id).get()
        if doc.exists:
            return doc.to_dict()
    except Exception as e:
        print(f"[Firestore] 고인 설정 읽기 실패: {e}")
    return {}


class RegisterFaceRequest(BaseModel):
    person_id: str
    name: str
    relation: str
    image_url: str  # Firebase Storage URL


@app.post("/register_face")
async def register_face_endpoint(req: RegisterFaceRequest):
    """지인 사진 URL → 임베딩 추출 & 저장"""
    import httpx, tempfile
    from pathlib import Path as P
    try:
        # Firebase Storage에서 이미지 다운로드
        async with httpx.AsyncClient() as client:
            resp = await client.get(req.image_url, timeout=15)
        tmp = tempfile.NamedTemporaryFile(suffix=".jpg", delete=False)
        tmp.write(resp.content)
        tmp.close()

        loop = asyncio.get_event_loop()
        from face_engine import register_face
        ok = await loop.run_in_executor(
            None, register_face, req.person_id, tmp.name, req.name, req.relation
        )
        P(tmp.name).unlink(missing_ok=True)
        return {"success": ok}
    except Exception as e:
        return {"success": False, "error": str(e)}


@app.post("/register_face_file")
async def register_face_file_endpoint(
    file: UploadFile = File(...),
    person_id: str = "",
    name: str = "",
    relation: str = "",
):
    """지인 사진 직접 업로드 → 임베딩 추출 & 저장 (Storage 불필요)"""
    import tempfile
    from pathlib import Path as P
    tmp = tempfile.NamedTemporaryFile(suffix=".jpg", delete=False)
    tmp.write(await file.read())
    tmp.close()

    loop = asyncio.get_event_loop()
    from face_engine import register_face
    ok = await loop.run_in_executor(None, register_face, person_id, tmp.name, name, relation)
    P(tmp.name).unlink(missing_ok=True)
    return {"success": ok}


@app.post("/recognize_face/{person_id}")
async def recognize_face_endpoint(person_id: str, file: UploadFile = File(...)):
    """영상통화 중 카메라 프레임 → 얼굴 인식"""
    import tempfile
    from pathlib import Path as P
    tmp = tempfile.NamedTemporaryFile(suffix=".jpg", delete=False)
    tmp.write(await file.read())
    tmp.close()

    loop = asyncio.get_event_loop()
    from face_engine import recognize_face
    result = await loop.run_in_executor(None, recognize_face, person_id, tmp.name)
    P(tmp.name).unlink(missing_ok=True)

    return result or {"name": None, "relation": None}


@app.get("/registered_faces/{person_id}")
async def get_registered_faces(person_id: str):
    """등록된 지인 목록"""
    from face_engine import get_registered_faces
    return {"faces": get_registered_faces(person_id)}


@app.post("/notify/{uid}/{person_id}")
async def notify_user(uid: str, person_id: str):
    """관리자가 voiceReady 설정 후 호출 → 사용자에게 FCM 푸시 알림"""
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore as fs, messaging as fcm_msg
        if not firebase_admin._apps:
            cred = credentials.Certificate("firebase_service_account.json")
            firebase_admin.initialize_app(cred)

        db = fs.client()

        # 고인 이름 + 사용자 FCM 토큰 가져오기
        person_doc = db.collection("users").document(uid)\
                       .collection("deceased").document(person_id).get()
        user_doc   = db.collection("users").document(uid).get()

        if not person_doc.exists or not user_doc.exists:
            return {"error": "문서를 찾을 수 없습니다"}

        person_name = person_doc.to_dict().get("name", "고인")
        fcm_token   = user_doc.to_dict().get("fcmToken", "")

        if not fcm_token:
            return {"error": "FCM 토큰이 없습니다"}

        # FCM 발송
        message = fcm_msg.Message(
            notification=fcm_msg.Notification(
                title="소환이 완료되었어요 ✨",
                body=f"{person_name}님이 하늘에서 내려오셨어요. 지금 바로 만나보세요.",
            ),
            data={"person_id": person_id, "type": "voice_ready"},
            token=fcm_token,
        )
        fcm_msg.send(message)
        return {"success": True, "person": person_name}

    except Exception as e:
        return {"error": str(e)}


@app.websocket("/ws/chat")
async def chat_ws(ws: WebSocket, image_url: str = "", uid: str = "", person_id: str = ""):
    """
    Flutter ↔ 서버 WebSocket 메시지 포맷:

    받기 (Flutter → 서버):
      bytes: 사용자 음성 (WAV)

    보내기 (서버 → Flutter):
      {"type": "stt",      "text": "..."}
      {"type": "sentence", "text": "...", "audio_url": "/audio/xxx.wav"}
      {"type": "video",    "audio_id": "xxx", "video_url": "https://..."}
      {"type": "done"}
      {"type": "error",    "message": "..."}
    """
    await ws.accept()
    loop = asyncio.get_event_loop()

    # Firestore에서 고인 설정 읽기
    config = {}
    if uid and person_id:
        config = await loop.run_in_executor(None, _get_person_config, uid, person_id)

    voice_checkpoint = config.get("voiceCheckpoint", "")
    voice_model = config.get("voiceModel", "")

    # D-ID Streams용 이미지 URL: 로컬 face 파일을 D-ID에 재업로드해서 신규 s3:// URL 사용
    # (HTTPS S3 URL은 만료/접근불가, serverFaceUrl은 D-ID가 접근불가 → 재업로드 필수)
    face_local = ""
    for candidate_url in [config.get("serverFaceUrl", ""), image_url or ""]:
        if candidate_url and "/faces/" in candidate_url:
            fname = candidate_url.split("/faces/")[-1].split("?")[0]
            cpath = str(FACES_DIR / fname)
            if Path(cpath).exists():
                face_local = cpath
                break

    if face_local:
        from did_engine import upload_image as _upload_img
        image_url = await loop.run_in_executor(None, _upload_img, face_local)
        print(f"[WS] 이미지 업로드 완료: {image_url[:60]}", flush=True)
    else:
        image_url = config.get("didImageUrl") or config.get("faceStorageUrl") or image_url
        print(f"[WS] 로컬 face 없음, 저장된 URL 사용: {image_url[:60] if image_url else '없음'}", flush=True)

    print(f"[WS] 연결됨 | image_url={image_url[:60] if image_url else '없음'} | checkpoint={voice_checkpoint or '기본'}")

    # D-ID Streams 초기화
    did_stream_id = None
    did_session_id = None
    if image_url:
        try:
            from did_engine import stream_create
            stream_data = await loop.run_in_executor(None, stream_create, image_url)
            did_stream_id = stream_data.get("id")
            did_session_id = stream_data.get("session_id")
            ice_servers = stream_data.get("ice_servers", [])
            offer = stream_data.get("offer", {})
            print(f"[D-ID ICE servers] {json.dumps(ice_servers)}")
            print(f"[D-ID offer SDP]\n{offer.get('sdp', '')[:500]}")
            await ws.send_json({
                "type": "webrtc_offer",
                "offer": offer,
                "ice_servers": ice_servers,
                "stream_id": did_stream_id,
                "session_id": did_session_id,
                "ice_transport_policy": "all",
            })
            print(f"[D-ID Streams] WebRTC offer 전달 완료 (icePolicy=all)")
        except Exception as e:
            print(f"[D-ID Streams] 초기화 실패 (폴백): {e}")

    face_context: dict = {}   # {"name": "홍길동", "relation": "딸"}
    did_send_lock = asyncio.Lock()  # D-ID 오디오 순서 보장
    stream_ready_received = False   # D-ID stream/ready DataChannel 이벤트 수신 여부

    try:
        while True:
            msg = await ws.receive()

            # 텍스트 메시지 처리
            if msg.get("text"):
                try:
                    data = json.loads(msg["text"])
                    msg_type = data.get("type")

                    if msg_type == "face":
                        face_context = {"name": data.get("name", ""), "relation": data.get("relation", "")}
                        print(f"[WS] 얼굴 컨텍스트: {face_context}")

                    elif msg_type == "stream_ready":
                        stream_ready_received = True
                        print("[D-ID Streams] stream/ready 수신! WebRTC P2P 연결 완료")

                    elif msg_type == "ice_state":
                        print(f"[Flutter ICE] 상태: {data.get('state')}")

                    elif msg_type == "sdp_answer" and did_stream_id:
                        from did_engine import stream_sdp_answer
                        await loop.run_in_executor(
                            None, stream_sdp_answer,
                            did_stream_id, data["sdp"], did_session_id
                        )

                    elif msg_type == "ice" and did_stream_id:
                        from did_engine import stream_ice
                        cand = dict(data.get("candidate", {}))
                        # D-ID BUNDLE primary section is mid=0 (video); force it
                        cand["sdpMid"] = "0"
                        cand["sdpMLineIndex"] = 0
                        print(f"[ICE] → D-ID: {cand.get('candidate','')[:80]}")
                        await loop.run_in_executor(
                            None, stream_ice,
                            did_stream_id, cand, did_session_id
                        )
                except Exception as e:
                    print(f"[WS] 텍스트 메시지 처리 오류: {e}")
                continue

            # 바이트 메시지 (음성)
            audio_bytes = msg.get("bytes") or b""
            if not audio_bytes:
                continue

            # ── STT ── try/finally로 임시 파일 반드시 정리
            tmp_path = OUTPUT_DIR / f"input_{uuid.uuid4()}.wav"
            tmp_path.write_bytes(audio_bytes)
            user_text = ""
            try:
                def run_stt():
                    from STT import get_stt_model
                    model = get_stt_model()
                    segments, _ = model.transcribe(str(tmp_path), language="ko", beam_size=5)
                    return "".join(s.text for s in segments).strip()
                user_text = await loop.run_in_executor(None, run_stt)
            except Exception as e:
                print(f"[STT] 오류: {e}")
            finally:
                tmp_path.unlink(missing_ok=True)

            if not user_text:
                await ws.send_json({"type": "error", "message": "음성 인식 실패"})
                continue

            # 얼굴 인식된 경우 LLM 입력에 추가
            llm_text = user_text
            if face_context.get("name"):
                name = face_context["name"]
                relation = face_context.get("relation", "")
                llm_text = f"{name}({relation}): {user_text}" if relation else f"{name}: {user_text}"
                face_context = {}

            await ws.send_json({"type": "stt", "text": user_text})
            print(f"[STT] {user_text}")

            # ── LLM + TTS (문장 단위, 백그라운드 스레드) ──────
            sentence_queue: asyncio.Queue = asyncio.Queue()

            def llm_tts_worker():
                from llm_engine import get_grandmother_response_stream
                from direct_stt import synthesize_grandma_voice
                try:
                    for sentence in get_grandmother_response_stream(llm_text, config, person_id):
                        audio_id = str(uuid.uuid4())
                        try:
                            synthesize_grandma_voice(
                                sentence,
                                output_filename=f"{audio_id}.mp3",
                                checkpoint=voice_checkpoint or None,
                                model=voice_model or None,
                            )
                            audio_path = OUTPUT_DIR / f"{audio_id}.mp3"
                            public_audio_url = f"{SERVER_URL}/audio/{audio_id}.mp3"
                            loop.call_soon_threadsafe(
                                sentence_queue.put_nowait, (sentence, audio_id, public_audio_url)
                            )
                        except Exception as e:
                            print(f"[TTS] 합성 실패, 건너뜀: {e}")
                except Exception as e:
                    print(f"[LLM] 스트림 오류: {e}")
                finally:
                    loop.call_soon_threadsafe(sentence_queue.put_nowait, None)

            thread = threading.Thread(target=llm_tts_worker, daemon=True)
            thread.start()

            # ── 문장 완성될 때마다 Flutter로 전송 ────────────
            while True:
                try:
                    item = await asyncio.wait_for(sentence_queue.get(), timeout=300.0)
                except asyncio.TimeoutError:
                    print("[WS] LLM/TTS 처리 타임아웃")
                    break
                if item is None:
                    break
                sentence, audio_id, public_audio_url = item
                print(f"[TTS] {sentence}")

                simli_b64 = ""
                try:
                    pcm_path = OUTPUT_DIR / f"{audio_id}.pcm"
                    if pcm_path.exists():
                        import base64 as _b64
                        simli_b64 = _b64.b64encode(pcm_path.read_bytes()).decode()
                        pcm_path.unlink(missing_ok=True)
                except Exception:
                    pass

                await ws.send_json({
                    "type": "sentence",
                    "text": sentence,
                    "audio_url": f"/audio/{audio_id}.mp3",
                    "simli_pcm_b64": simli_b64,
                })

                # D-ID: stream_ready 수신 시 Streams(WebRTC), 미수신 시 Talks(폴백)
                if did_stream_id and stream_ready_received:
                    asyncio.create_task(
                        _stream_audio_to_did_serial(
                            audio_id, did_stream_id, did_session_id, loop, did_send_lock,
                            public_audio_url
                        )
                    )
                elif image_url:
                    asyncio.create_task(
                        _generate_video(ws, audio_id, image_url, loop, public_audio_url)
                    )

            await ws.send_json({"type": "done"})

    except WebSocketDisconnect:
        print("[WS] 연결 종료")
    except Exception as e:
        print(f"[WS] 오류: {e}")
        try:
            await ws.send_json({"type": "error", "message": str(e)})
        except Exception:
            pass
    finally:
        # D-ID 스트림 정리
        if did_stream_id:
            try:
                from did_engine import stream_destroy
                await loop.run_in_executor(None, stream_destroy, did_stream_id, did_session_id)
                print(f"[D-ID] 스트림 정리 완료: {did_stream_id}")
            except Exception as e:
                print(f"[D-ID] 스트림 정리 실패: {e}")


async def _stream_audio_to_did(
    audio_id: str, stream_id: str, session_id: str,
    loop: asyncio.AbstractEventLoop, audio_url: str = ""
):
    """(deprecated - use _stream_audio_to_did_serial directly)"""
    pass


async def _stream_audio_to_did_serial(
    audio_id: str, stream_id: str, session_id: str,
    loop: asyncio.AbstractEventLoop, lock: asyncio.Lock,
    audio_url: str = ""
):
    """Lock으로 D-ID 오디오 순서 보장. 파일 삭제는 lock 밖에서 지연 실행."""
    url = audio_url or f"{SERVER_URL}/audio/{audio_id}.wav"
    async with lock:
        try:
            from did_engine import stream_send_audio
            await loop.run_in_executor(None, stream_send_audio, stream_id, url, session_id)
            print(f"[D-ID Streams] 오디오 전송 완료: {audio_id}")
        except Exception as e:
            print(f"[D-ID Streams] 오디오 전송 실패: {e}")
    # D-ID가 비동기로 오디오 URL 가져오므로 lock 밖에서 30초 후 삭제
    await asyncio.sleep(30)
    (OUTPUT_DIR / f"{audio_id}.mp3").unlink(missing_ok=True)


async def _generate_video(
    ws: WebSocket, audio_id: str, image_url: str,
    loop: asyncio.AbstractEventLoop, audio_url: str = ""
):
    """TTS 오디오 → D-ID 영상 생성 → Flutter로 video URL 전송"""
    url = audio_url or f"{SERVER_URL}/audio/{audio_id}.wav"
    try:
        from did_engine import create_talk, wait_for_talk

        def _did_job():
            talk_id = create_talk(image_url, url)
            return wait_for_talk(talk_id)

        video_url = await loop.run_in_executor(None, _did_job)
        await ws.send_json({"type": "video", "audio_id": audio_id, "video_url": video_url})
        print(f"[D-ID] 영상 완성: {audio_id}")
    except Exception as e:
        print(f"[D-ID] 오류: {e}")
    finally:
        # 로컬 TTS 파일 정리
        local_path = OUTPUT_DIR / f"{audio_id}.mp3"
        local_path.unlink(missing_ok=True)


if __name__ == "__main__":
    import uvicorn
    uvicorn.run("server:app", host="0.0.0.0", port=8000, reload=False)
