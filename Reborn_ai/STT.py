import os
import io
import shutil
import numpy as np
import soundfile as sf
import torch
from pathlib import Path
from faster_whisper import WhisperModel

_stt_model = None


def ensure_ffmpeg():
    if shutil.which("ffmpeg"):
        return True

    local_appdata = os.environ.get("LOCALAPPDATA", "")
    if not local_appdata:
        return False

    winget_root = Path(local_appdata) / "Microsoft" / "WinGet" / "Packages"
    if not winget_root.exists():
        return False

    ffmpeg_candidates = list(winget_root.glob("Gyan.FFmpeg*/*/bin/ffmpeg.exe"))
    if not ffmpeg_candidates:
        return False

    ffmpeg_bin_dir = str(ffmpeg_candidates[0].parent)
    os.environ["PATH"] = ffmpeg_bin_dir + os.pathsep + os.environ.get("PATH", "")
    return shutil.which("ffmpeg") is not None


def get_stt_model(model_name="large-v3-turbo"):
    global _stt_model
    if _stt_model is None:
        device = "cuda" if torch.cuda.is_available() else "cpu"
        compute_type = "float16" if device == "cuda" else "int8"
        print(f"[STT 모델 로드] {model_name} ({device}, {compute_type})")
        _stt_model = WhisperModel(model_name, device=device, compute_type=compute_type)
    return _stt_model


def transcribe_local(file_path):
    print(f"[로컬 STT] '{file_path}' 분석을 시작합니다...")
    model = get_stt_model()
    segments, _ = model.transcribe(file_path, language="ko", beam_size=5)
    text = "".join([seg.text for seg in segments])
    print(f"[인식 완료]: {text}")
    return text


# 앱에서 WebSocket으로 오디오 bytes 받을 때 사용
def transcribe_bytes(audio_bytes: bytes) -> str:
    model = get_stt_model()
    audio_array, _ = sf.read(io.BytesIO(audio_bytes))
    if audio_array.ndim > 1:
        audio_array = audio_array.mean(axis=1)
    segments, _ = model.transcribe(audio_array.astype(np.float32), language="ko", beam_size=5)
    return "".join([seg.text for seg in segments])


if __name__ == "__main__":
    audio_file = Path(__file__).with_name("stt_sample.m4a")

    if not ensure_ffmpeg():
        print("ffmpeg를 찾을 수 없어요. ffmpeg 설치 후 터미널을 다시 열어주세요.")
    elif audio_file.exists():
        transcribe_local(str(audio_file))
    else:
        print(f"테스트할 오디오 파일이 없어요: {audio_file}")