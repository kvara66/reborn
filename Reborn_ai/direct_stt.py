import os
import re
import sys
from pathlib import Path

import soundfile as sf
import torch

# 1. 경로 설정 (프로젝트 구조에 맞게 자동 지정)
HERE = Path(__file__).resolve().parent
GPT_SOVITS_REPO_ROOT = HERE / "GPT_SoVITS"

if GPT_SOVITS_REPO_ROOT.is_dir():
    sys.path.insert(0, str(GPT_SOVITS_REPO_ROOT))
    sys.path.insert(0, str(GPT_SOVITS_REPO_ROOT / "GPT_SoVITS"))

from GPT_SoVITS.TTS_infer_pack.TTS import TTS, TTS_Config  # type: ignore[reportMissingImports]

# 2. 가중치 및 기본 경로
GPT_PATH = HERE / "seungwon-e15.ckpt"
SOVITS_PATH = HERE / "seungwon_e12_s108.pth"
REF_AUDIO_PATH = HERE / "reference_voice.wav"
OUTPUT_DIR = HERE / "output"
OUTPUT_DIR.mkdir(exist_ok=True)

_tts_pipeline = None
_ref_text_cache: dict[str, str] = {}


def _transcribe_ref(ref_audio: Path) -> str:
    """참조 음성 파일을 STT로 변환 (결과 캐시)"""
    key = str(ref_audio)
    if key not in _ref_text_cache:
        from STT import get_stt_model
        model = get_stt_model()
        segments, _ = model.transcribe(str(ref_audio), language="ko", beam_size=5)
        _ref_text_cache[key] = "".join([seg.text for seg in segments]).strip()
        print(f"[참조 음성 텍스트] {_ref_text_cache[key]}")
    return _ref_text_cache[key]


def _build_tts_pipeline():
    tts_infer_yaml = GPT_SOVITS_REPO_ROOT / "GPT_SoVITS" / "configs" / "tts_infer.yaml"
    tts_config = TTS_Config(str(tts_infer_yaml))

    tts_config.t2s_weights_path = str(GPT_PATH)
    tts_config.vits_weights_path = str(SOVITS_PATH)
    tts_config.bert_base_path = str(
        GPT_SOVITS_REPO_ROOT / "GPT_SoVITS" / "pretrained_models" / "chinese-roberta-wwm-ext-large"
    )
    tts_config.cnhuhbert_base_path = str(
        GPT_SOVITS_REPO_ROOT / "GPT_SoVITS" / "pretrained_models" / "chinese-hubert-base"
    )
    tts_config.device = "cuda" if torch.cuda.is_available() else "cpu"
    tts_config.is_half = tts_config.device == "cuda"

    print(f"모델 로드 중...\nGPT: {GPT_PATH}\nSoVITS: {SOVITS_PATH}")
    return TTS(tts_config)


def get_tts_pipeline():
    global _tts_pipeline
    if _tts_pipeline is None:
        _tts_pipeline = _build_tts_pipeline()
    return _tts_pipeline


def _clean_tts_text(text: str) -> str:
    """GPT-SoVITS에서 처리 불가한 문자 제거"""
    # 이모지 제거 (BMP 범위 초과 유니코드)
    text = re.sub(r'[\U00010000-\U0010FFFF]', '', text)
    # 단독 자음/모음(ㅋ,ㅎ,ㅠ 등) → 공백 (발음 불가)
    text = re.sub(r'[ㄱ-ㆎ]+', ' ', text)
    # 다중 공백 정리
    text = re.sub(r'  +', ' ', text).strip()
    return text


def synthesize_grandma_voice(text, output_filename="grandma_voice.wav",
                             ref_audio_path=None, checkpoint=None, model=None):
    text = _clean_tts_text(text)
    if not text or not text.strip() or len(text.strip()) < 2:
        raise ValueError(f"TTS 텍스트 너무 짧음: {repr(text)}")

    ref_audio = Path(ref_audio_path) if ref_audio_path else REF_AUDIO_PATH
    if not ref_audio.exists():
        raise FileNotFoundError(f"참조 음성 파일이 필요해요: {ref_audio}")

    # 사용자별 가중치 경로 동적 적용
    global _tts_pipeline
    if checkpoint and model:
        ckpt_path = HERE / checkpoint
        model_path = HERE / model
        if ckpt_path.exists() and model_path.exists():
            # 다른 가중치면 파이프라인 재로드
            if (_tts_pipeline is None or
                str(ckpt_path) != _tts_pipeline.configs.t2s_weights_path or
                str(model_path) != _tts_pipeline.configs.vits_weights_path):
                _tts_pipeline = None  # 재로드
                global GPT_PATH, SOVITS_PATH
                GPT_PATH = ckpt_path
                SOVITS_PATH = model_path

    pipeline = get_tts_pipeline()
    print(f"목소리 생성 중: '{text}'")

    inputs = {
        "text": text.strip(),
        "text_lang": "ko",
        "ref_audio_path": str(ref_audio),
        "prompt_text": _transcribe_ref(ref_audio),
        "prompt_lang": "ko",
        "return_fragment": False,
    }
    sampling_rate, audio_data = next(pipeline.run(inputs))

    output_path = OUTPUT_DIR / output_filename
    sf.write(str(output_path), audio_data, sampling_rate)

    # Simli용 PCM16 16kHz 파일 저장
    try:
        import numpy as np
        import scipy.signal as sps
        pcm = audio_data if audio_data.ndim == 1 else audio_data.mean(axis=1)
        if pcm.dtype != np.float32:
            pcm = pcm.astype(np.float32) / (32768.0 if pcm.dtype == np.int16 else 1.0)
        if sampling_rate != 16000:
            pcm = sps.resample(pcm, int(len(pcm) * 16000 / sampling_rate)).astype(np.float32)
        pcm16 = (np.clip(pcm, -1.0, 1.0) * 32767).astype(np.int16)
        output_path.with_suffix('.pcm').write_bytes(pcm16.tobytes())
    except Exception:
        pass

    return str(output_path)


if __name__ == "__main__":
    sample_text = "안녕하세요. 오늘도 밥 잘 챙겨 먹어야 한단다."
    saved_path = synthesize_grandma_voice(sample_text)
    print(f"\n생성 완료: {saved_path}")
