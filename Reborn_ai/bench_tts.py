import sys, time
sys.path.insert(0, 'C:/Users/김승원/Desktop/REBorn/Reborn_ai')

from direct_stt import get_tts_pipeline

print('[TTS 파이프라인 로드 중...]')
t0 = time.time()
pipeline = get_tts_pipeline()
t1 = time.time()
print(f'[모델 로드] {t1-t0:.2f}s\n')

test_sentences = [
    '아이구 우리 강아지, 밥은 먹었니?',
    '시험이 걱정되는구나, 할미가 응원한단다.',
    '아이고 우리 강아지, 속상하겠구나.',
]

ref_audio = 'C:/Users/김승원/Desktop/REBorn/Reborn_ai/stt_sample.m4a'

for text in test_sentences:
    t2 = time.time()
    inputs = {
        'text': text,
        'text_lang': 'ko',
        'ref_audio_path': ref_audio,
        'prompt_text': '',
        'prompt_lang': 'ko',
        'return_fragment': False,
    }
    next(pipeline.run(inputs))
    t3 = time.time()
    print(f'[{len(text)}자] {t3-t2:.3f}s  →  "{text}"')
