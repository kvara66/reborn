import os
import re
import time
import requests
from pathlib import Path
from dotenv import load_dotenv


def _patch_offer_fmtp(sdp: str) -> str:
    """D-ID offer의 H264 rtpmap 뒤에 fmtp 없으면 삽입.
    flutter_webrtc/aiortc가 profile-level-id 없으면 H264 codec 매칭 실패함.
    """
    lines = sdp.split('\r\n') if '\r\n' in sdp else sdp.split('\n')
    sep = '\r\n' if '\r\n' in sdp else '\n'

    h264_pt = None
    has_fmtp = False
    in_video = False
    for line in lines:
        if line.startswith('m=video'):
            in_video = True
        elif line.startswith('m=') and in_video:
            break
        if in_video:
            m = re.match(r'a=rtpmap:(\d+) [Hh]264/', line)
            if m:
                h264_pt = m.group(1)
            if h264_pt and line.startswith(f'a=fmtp:{h264_pt}'):
                has_fmtp = True

    if not h264_pt or has_fmtp:
        return sdp

    result = []
    for line in lines:
        result.append(line)
        if re.match(rf'a=rtpmap:{h264_pt} [Hh]264/', line):
            result.append(f'a=fmtp:{h264_pt} level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f')
            print(f'[D-ID Streams] offer patched: added fmtp for H264 PT={h264_pt}')
    return sep.join(result)

load_dotenv()

DID_API_KEY = os.getenv("DID_API_KEY")
DID_BASE_URL = "https://api.d-id.com"

_image_url_cache: dict[str, str] = {}
_stream_sessions: dict[str, requests.Session] = {}
_offer_sdps: dict[str, str] = {}


def _headers(content_type="application/json"):
    return {
        "Authorization": f"Basic {DID_API_KEY}",
        "Content-Type": content_type,
        "accept": "application/json",
    }


def upload_image(image_path: str) -> str:
    key = str(Path(image_path).resolve())
    if key in _image_url_cache:
        return _image_url_cache[key]

    with open(image_path, "rb") as f:
        ext = Path(image_path).suffix.lower()
        mime = "image/png" if ext == ".png" else "image/jpeg"
        files = {"image": (Path(image_path).name, f, mime)}
        headers = {
            "Authorization": f"Basic {DID_API_KEY}",
            "accept": "application/json",
        }
        resp = requests.post(f"{DID_BASE_URL}/images", headers=headers, files=files)

    resp.raise_for_status()
    url = resp.json()["url"]
    _image_url_cache[key] = url
    print(f"[D-ID] 이미지 업로드 완료: {url}")
    return url


def create_talk(image_url: str, audio_url: str) -> str:
    payload = {
        "source_url": image_url,
        "script": {
            "type": "audio",
            "audio_url": audio_url,
        },
        "config": {
            "fluent": True,
            "pad_audio": 0.0,
            "stitch": True,
        },
    }
    resp = requests.post(f"{DID_BASE_URL}/talks", headers=_headers(), json=payload)
    if not resp.ok:
        print(f"[D-ID] 오류 응답: {resp.status_code} {resp.text}")
    resp.raise_for_status()
    talk_id = resp.json()["id"]
    print(f"[D-ID] 영상 생성 시작: {talk_id}")
    return talk_id


def wait_for_talk(talk_id: str, timeout: int = 120) -> str:
    deadline = time.time() + timeout
    while time.time() < deadline:
        resp = requests.get(f"{DID_BASE_URL}/talks/{talk_id}", headers=_headers())
        resp.raise_for_status()
        data = resp.json()
        status = data.get("status")
        print(f"[D-ID] 상태: {status}")
        if status == "done":
            return data["result_url"]
        elif status == "error":
            raise RuntimeError(f"D-ID 오류: {data.get('error')}")
        time.sleep(2)
    raise TimeoutError("D-ID 영상 생성 시간 초과")


def create_idle_video(image_url: str, silent_audio_url: str, duration: float = 5.0) -> str:
    payload = {
        "source_url": image_url,
        "script": {
            "type": "audio",
            "audio_url": silent_audio_url,
        },
        "config": {
            "fluent": False,
            "pad_audio": 0.0,
            "stitch": True,
            "result_format": "mp4",
            "expression_scale": 0.5,
        },
    }
    resp = requests.post(f"{DID_BASE_URL}/talks", headers=_headers(), json=payload)
    if not resp.ok:
        print(f"[D-ID] 아이들 영상 생성 실패: {resp.status_code} {resp.text}")
        resp.raise_for_status()
    talk_id = resp.json()["id"]
    print(f"[D-ID] 아이들 영상 생성 시작: {talk_id}")
    return wait_for_talk(talk_id)


def generate_lipsync_video(image_path: str, audio_url: str) -> str:
    image_url = upload_image(image_path)
    talk_id = create_talk(image_url, audio_url)
    return wait_for_talk(talk_id)


# ── D-ID Streams API (실시간 WebRTC) ─────────────────────────────────────────

def stream_create(image_url: str) -> dict:
    # s3:// URL은 D-ID가 내부적으로 접근 가능 — HTTPS로 변환하면 403 발생하므로 그대로 사용
    if image_url.startswith("https://d-id-images-prod.s3.amazonaws.com/"):
        image_url = image_url.replace("https://d-id-images-prod.s3.amazonaws.com/", "s3://d-id-images-prod/")
    payload = {
        "source_url": image_url,
        "stream_warmup": True,
        "config": {"stitch": True},
    }
    session = requests.Session()
    session.headers.update(_headers())
    resp = session.post(f"{DID_BASE_URL}/talks/streams", json=payload)
    if not resp.ok:
        print(f"[D-ID Streams] create failed: {resp.status_code} {resp.text}")
    resp.raise_for_status()
    data = resp.json()
    stream_id = data.get("id")
    session_id_val = data.get("session_id", "")

    if session_id_val:
        for part in session_id_val.split("; "):
            if "=" in part:
                name, val = part.split("=", 1)
                session.cookies.set(name.strip(), val.strip().strip('"'), domain="api.d-id.com")
    if stream_id:
        _stream_sessions[stream_id] = session

    offer = data.get("offer", {})
    if isinstance(offer, dict):
        offer_sdp = offer.get("sdp", "")
        if offer_sdp and stream_id:
            patched_sdp = _patch_offer_fmtp(offer_sdp)
            _offer_sdps[stream_id] = patched_sdp
            data["offer"]["sdp"] = patched_sdp  # Flutter에도 패치된 offer 전달
            print(f"[D-ID Streams] offer SDP saved ({len(patched_sdp)} chars)")

    print(f"[D-ID Streams] created: {stream_id}, session_id: {repr(str(data.get('session_id', 'MISSING'))[:60])}")
    return data


def _fix_answer_sdp(answer_sdp: str, offer_sdp: str = "") -> str:
    sep = '\r\n' if '\r\n' in answer_sdp else '\n'
    answer_lines = answer_sdp.split(sep)

    if not offer_sdp:
        for i, line in enumerate(answer_lines):
            if line.startswith('m=video') and line.split(' ')[1] == '0':
                parts = line.split(' ')
                parts[1] = '9'
                answer_lines[i] = ' '.join(parts)
                print('[SDP FIX] fallback: video port 0->9')
        return sep.join(answer_lines)

    offer_sep = '\r\n' if '\r\n' in offer_sdp else '\n'
    offer_lines = offer_sdp.split(offer_sep)

    # Extract video section from offer (for H264 codec info)
    in_video = False
    offer_video_lines = []
    for line in offer_lines:
        if line.startswith('m=video'):
            in_video = True
        elif line.startswith('m=') and in_video:
            break
        if in_video:
            offer_video_lines.append(line)

    if not offer_video_lines:
        print('[SDP FIX] no video section in offer, fallback')
        return answer_sdp

    # Extract H264 payload types from offer
    h264_pts = []
    for line in offer_video_lines:
        m = re.match(r'a=rtpmap:(\d+) [Hh]264/', line)
        if m:
            h264_pts.append(m.group(1))

    print(f'[SDP FIX] offer H264 PTs: {h264_pts}')

    if not h264_pts:
        print('[SDP FIX] no H264 in offer, fallback')
        return answer_sdp

    # Extract codec lines and extmap from offer video section
    codec_lines = []
    extmap_lines = []
    for line in offer_video_lines:
        if line.startswith('a=extmap:'):
            extmap_lines.append(line)
            continue
        for pt in h264_pts:
            if re.match(rf'a=(rtpmap|fmtp|rtcp-fb):{pt}[ /]', line):
                codec_lines.append(line)
                break

    # Extract ICE/DTLS credentials from answer audio section
    in_audio = False
    ice_dtls_lines = []
    for line in answer_lines:
        if line.startswith('m=audio'):
            in_audio = True
            continue
        elif line.startswith('m=') and in_audio:
            break
        if in_audio and any(line.startswith(p) for p in
                            ['a=ice-ufrag:', 'a=ice-pwd:', 'a=fingerprint:',
                             'a=setup:', 'a=ice-options:']):
            ice_dtls_lines.append(line)

    print(f'[SDP FIX] ICE/DTLS lines from audio: {[l[:50] for l in ice_dtls_lines]}')

    # Preserve candidate lines from the original answer's video section.
    # flutter_webrtc may inline candidates; without them D-ID can't find
    # the BUNDLE transport (mid=0) and ICE never connects.
    in_video_for_cands = False
    video_candidate_lines = []
    for line in answer_lines:
        if line.startswith('m=video'):
            in_video_for_cands = True
            continue
        elif line.startswith('m=') and in_video_for_cands:
            break
        if in_video_for_cands and (line.startswith('a=candidate:') or line == 'a=end-of-candidates'):
            video_candidate_lines.append(line)

    # Fall back to audio candidates if video section had none (BUNDLE shares transport)
    if not video_candidate_lines:
        in_audio_for_cands = False
        for line in answer_lines:
            if line.startswith('m=audio'):
                in_audio_for_cands = True
                continue
            elif line.startswith('m=') and in_audio_for_cands:
                break
            if in_audio_for_cands and (line.startswith('a=candidate:') or line == 'a=end-of-candidates'):
                video_candidate_lines.append(line)

    if video_candidate_lines:
        print(f'[SDP FIX] preserving {len(video_candidate_lines)} candidate lines in video section')

    # Find video mid from answer
    in_video_ans = False
    video_mid = None
    for line in answer_lines:
        if line.startswith('m=video'):
            in_video_ans = True
            continue
        elif line.startswith('m=') and in_video_ans:
            break
        if in_video_ans and line.startswith('a=mid:'):
            video_mid = line[6:]
            break

    print(f'[SDP FIX] video mid: {video_mid}')

    # Build new video section: H264 from offer + ICE from audio + candidates preserved
    new_video = [
        f'm=video 9 UDP/TLS/RTP/SAVPF {" ".join(h264_pts)}',
        'c=IN IP4 0.0.0.0',
        'a=rtcp:9 IN IP4 0.0.0.0',
    ]
    new_video.extend(ice_dtls_lines)
    new_video.extend(video_candidate_lines)
    if video_mid is not None:
        new_video.append(f'a=mid:{video_mid}')
    new_video.extend(extmap_lines)
    new_video.append('a=recvonly')
    new_video.append('a=rtcp-mux')
    new_video.extend(codec_lines)

    # Replace video section in answer
    result_lines = []
    in_video_ans = False
    for line in answer_lines:
        if line.startswith('m=video'):
            in_video_ans = True
            result_lines.extend(new_video)
        elif line.startswith('m=') and in_video_ans:
            in_video_ans = False
            result_lines.append(line)
        elif not in_video_ans:
            result_lines.append(line)

    # Fix BUNDLE group
    all_mids = []
    in_sec = False
    for line in result_lines:
        if line.startswith('m='):
            in_sec = True
        elif in_sec and line.startswith('a=mid:'):
            all_mids.append(line[6:])

    for i, line in enumerate(result_lines):
        if line.startswith('a=group:BUNDLE'):
            result_lines[i] = 'a=group:BUNDLE ' + ' '.join(all_mids)
            print(f'[SDP FIX] BUNDLE fixed: {result_lines[i]}')
            break

    print(f'[SDP FIX] done. new video m= line: {new_video[0]}')
    return sep.join(result_lines)


def stream_sdp_answer(stream_id: str, answer_sdp: str, session_id: str):
    print(f"[SDP DEBUG] session_id={repr(session_id[:80])}")
    print(f"[SDP FULL]\n{answer_sdp}")
    session = _stream_sessions.get(stream_id)

    # Flutter가 이미 H264를 포함하면 SDP fix 불필요 (fix가 SDP 망가뜨릴 수 있음)
    has_h264 = 'H264' in answer_sdp or 'h264' in answer_sdp
    video_port_ok = True
    for line in answer_sdp.split('\n'):
        if line.startswith('m=video') and line.split(' ')[1] == '0':
            video_port_ok = False
            break

    if has_h264 and video_port_ok:
        print('[SDP] Flutter answer already has H264 and valid video port → skipping fix')
        fixed_sdp = answer_sdp
    else:
        print(f'[SDP] Applying fix (has_h264={has_h264}, video_port_ok={video_port_ok})')
        fixed_sdp = _fix_answer_sdp(answer_sdp, _offer_sdps.get(stream_id, ""))
    print(f"[SDP FIXED]\n{fixed_sdp}")
    payload = {
        "answer": {"type": "answer", "sdp": fixed_sdp},
        "session_id": session_id,
    }
    if session:
        resp = session.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/sdp", json=payload)
    else:
        resp = requests.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/sdp", headers=_headers(), json=payload)
    print(f"[D-ID Streams] SDP response: {resp.status_code} {resp.json() if resp.ok else resp.text}")
    resp.raise_for_status()
    print(f"[D-ID Streams] SDP answer sent OK")


def stream_ice(stream_id: str, candidate: dict, session_id: str):
    payload = {**candidate, "session_id": session_id}
    session = _stream_sessions.get(stream_id)
    if session:
        resp = session.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/ice", json=payload)
    else:
        resp = requests.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/ice", headers=_headers(), json=payload)
    if not resp.ok:
        print(f"[D-ID Streams] ICE failed (ignored): {resp.status_code} {resp.text[:100]}")
    else:
        print(f"[D-ID Streams] ICE OK: {candidate.get('sdpMid')}/{candidate.get('sdpMLineIndex')}")


def stream_send_audio(stream_id: str, audio_url: str, session_id: str):
    payload = {
        "script": {
            "type": "audio",
            "audio_url": audio_url,
            "reduce_noise": False,
        },
        "config": {"stitch": True},
        "session_id": session_id,
    }
    session = _stream_sessions.get(stream_id)
    if session:
        resp = session.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/clips", json=payload)
    else:
        resp = requests.post(f"{DID_BASE_URL}/talks/streams/{stream_id}/clips", headers=_headers(), json=payload)
    if not resp.ok:
        print(f"[D-ID Streams] audio send failed: {resp.status_code} {resp.text}")
    resp.raise_for_status()


def stream_destroy(stream_id: str, session_id: str):
    try:
        session = _stream_sessions.pop(stream_id, None)
        _offer_sdps.pop(stream_id, None)
        if session:
            session.delete(
                f"{DID_BASE_URL}/talks/streams/{stream_id}",
                json={"session_id": session_id}
            )
        else:
            requests.delete(
                f"{DID_BASE_URL}/talks/streams/{stream_id}",
                headers=_headers(),
                json={"session_id": session_id}
            )
        print(f"[D-ID Streams] destroyed: {stream_id}")
    except Exception:
        pass
