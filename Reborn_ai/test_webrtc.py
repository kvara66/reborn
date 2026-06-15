"""D-ID WebRTC 연결 테스트 (서버 측 aiortc 사용)"""
import asyncio
import re
import os
import sys
sys.path.insert(0, '/workspace/Reborn_ai')
from dotenv import load_dotenv
load_dotenv('/workspace/Reborn_ai/.env')

from aiortc import RTCPeerConnection, RTCSessionDescription, RTCConfiguration, RTCIceServer

IMAGE_URL = 's3://d-id-images-prod/google-oauth2|115916261344895806965/img_u7eEJcVN1SLvIfO4x3PtM/de841a2c-4706-4d26-8eee-d1fbd16bb7c6.png'


def _patch_offer_for_aiortc(sdp: str) -> str:
    """D-ID offer에 a=fmtp가 없으면 추가 (aiortc H264 profile-level-id matching 필요)
    direction은 그대로 유지 (addTransceiver recvonly로 encoder 설정 회피)
    """
    lines = sdp.split('\r\n') if '\r\n' in sdp else sdp.split('\n')
    sep = '\r\n' if '\r\n' in sdp else '\n'

    # video 섹션에서 H264 PT 찾기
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

    if not h264_pt:
        print('  [patch] H264 PT not found, no patch')
        return sdp

    if has_fmtp:
        print(f'  [patch] H264 PT={h264_pt} already has fmtp, no patch')
        return sdp

    # rtpmap 줄 바로 뒤에 fmtp 삽입
    result = []
    for line in lines:
        result.append(line)
        if re.match(rf'a=rtpmap:{h264_pt} [Hh]264/', line):
            fmtp = f'a=fmtp:{h264_pt} level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f'
            result.append(fmtp)
            print(f'  [patch] inserted fmtp for H264 PT={h264_pt}: {fmtp}')

    return sep.join(result)


async def test_did_webrtc():
    from did_engine import stream_create, stream_sdp_answer, stream_ice, stream_destroy

    print("▶ D-ID 스트림 생성 중...")
    data = stream_create(IMAGE_URL)
    stream_id = data['id']
    session_id = data['session_id']
    offer_sdp = data['offer']['sdp']
    ice_servers_raw = data['ice_servers']

    print(f"  stream_id: {stream_id}")
    print(f"  TURN 서버: {ice_servers_raw[0]['urls'][0] if ice_servers_raw else 'NONE'}")

    # aiortc ICE 서버 설정
    ice_servers = []
    for srv in ice_servers_raw:
        for url in srv['urls']:
            ice_servers.append(RTCIceServer(
                urls=url,
                username=srv.get('username'),
                credential=srv.get('credential'),
            ))

    pc = RTCPeerConnection(configuration=RTCConfiguration(iceServers=ice_servers))
    candidates = []
    ice_done = asyncio.Event()
    stream_ready = asyncio.Event()
    ice_states = []

    @pc.on('icecandidate')
    def on_ice(candidate):
        if candidate:
            candidates.append({
                'candidate': candidate.candidate,
                'sdpMid': candidate.sdpMid,
                'sdpMLineIndex': candidate.sdpMLineIndex,
            })
            print(f"  ICE 후보: {candidate.candidate[:100]}")
        else:
            print(f"  ICE 수집 완료 (총 {len(candidates)}개)")
            ice_done.set()

    @pc.on('datachannel')
    def on_dc(channel):
        print(f"  ✅ DataChannel 열림: {channel.label}")
        @channel.on('message')
        def on_msg(msg):
            print(f"  DataChannel 메시지: {msg}")
            if 'stream/ready' in str(msg):
                stream_ready.set()

    @pc.on('track')
    def on_track(track):
        print(f"  ✅ 트랙 수신: {track.kind}")

    @pc.on('iceconnectionstatechange')
    async def on_ice_state():
        s = pc.iceConnectionState
        ice_states.append(s)
        print(f"  ICE 상태: {s}")
        if s in ('connected', 'completed'):
            ice_done.set()

    @pc.on('connectionstatechange')
    async def on_conn():
        print(f"  연결 상태: {pc.connectionState}")

    # fmtp 패치 (H264 profile-level-id 추가)
    patched_sdp = _patch_offer_for_aiortc(offer_sdp)

    # video recvonly transceiver 먼저 등록 → aiortc가 encoder 설정 안 함
    pc.addTransceiver("video", direction="recvonly")
    print("  [setup] video recvonly transceiver 등록")

    # SDP 교환
    print("▶ Remote description 설정...")
    try:
        await pc.setRemoteDescription(RTCSessionDescription(sdp=patched_sdp, type='offer'))
        print("  setRemoteDescription OK")
    except Exception as e:
        print(f"  ❌ setRemoteDescription 실패: {e}")
        await pc.close()
        stream_destroy(stream_id, session_id)
        return

    print("▶ Answer 생성...")
    answer = await pc.createAnswer()
    await pc.setLocalDescription(answer)

    answer_sdp = pc.localDescription.sdp
    has_h264 = 'H264' in answer_sdp or 'h264' in answer_sdp
    print(f"  Answer에 H264 있음: {has_h264}")
    print(f"  Answer SDP:\n{answer_sdp}")

    print("▶ D-ID에 SDP Answer 전송...")
    stream_sdp_answer(stream_id, answer_sdp, session_id)

    print("▶ ICE 연결 대기 (30초)...")
    try:
        await asyncio.wait_for(ice_done.wait(), timeout=30)
        print(f"  ICE done event (state={pc.iceConnectionState})")
    except asyncio.TimeoutError:
        print(f"  ICE 대기 타임아웃 (후보 수: {len(candidates)}, 상태: {pc.iceConnectionState})")

    if candidates:
        print(f"▶ ICE 후보 {len(candidates)}개 D-ID에 전송...")
        for cand in candidates:
            print(f"  전송: mid={cand['sdpMid']} {cand['candidate'][:80]}")
            stream_ice(stream_id, cand, session_id)

    print("▶ stream/ready 대기 (30초)...")
    try:
        await asyncio.wait_for(stream_ready.wait(), timeout=30)
        print("\n✅✅✅ stream/ready 수신! WebRTC 완전 연결됨! ✅✅✅")
    except asyncio.TimeoutError:
        print(f"\n❌ 30초 내 stream/ready 미수신")
        print(f"  최종 ICE 상태: {pc.iceConnectionState}")
        print(f"  ICE 상태 변화: {' → '.join(ice_states)}")
        print(f"  최종 연결 상태: {pc.connectionState}")

    await pc.close()
    stream_destroy(stream_id, session_id)
    print("▶ 테스트 완료")


if __name__ == '__main__':
    asyncio.run(test_did_webrtc())
