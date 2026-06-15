from pathlib import Path

from direct_stt import synthesize_grandma_voice
from STT import ensure_ffmpeg, transcribe_local
from llm_engine import get_grandmother_response


def run_voice_chat():
    audio_file = Path(__file__).with_name("stt_sample.m4a")

    if not ensure_ffmpeg():
        print("ffmpeg를 찾을 수 없어요. ffmpeg 설치 후 터미널을 다시 열어주세요.")
        return

    if not audio_file.exists():
        print(f"테스트할 오디오 파일이 없어요: {audio_file}")
        return

    user_text = transcribe_local(str(audio_file)).strip()
    if not user_text:
        print("음성 인식 결과가 비어 있어요.")
        return

    answer = get_grandmother_response(user_text)
    print(f"\n[손주 말] {user_text}")
    print(f"[할머니 답변] {answer}")

    try:
        voice_path = synthesize_grandma_voice(answer, output_filename="grandma_voice.wav")
        print(f"[할머니 음성 저장] {voice_path}")
    except Exception as e:
        print(f"[TTS 오류] 음성 생성에 실패했어요: {e}")


if __name__ == "__main__":
    run_voice_chat()
