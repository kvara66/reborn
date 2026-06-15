import os
from openai import OpenAI
from dotenv import load_dotenv
from rag import retrieve

load_dotenv()

client = OpenAI(
    api_key=os.getenv("RUNYOURAI_API_KEY"),
    base_url="https://api.runyour.ai/v1",
)

_MODEL = "anthropic/claude-sonnet-4-6"
_SENTENCE_ENDS = (".", "!", "?", "~", "다", "요")


def build_system_prompt(person_info: dict = None) -> str:
    """고인 정보를 기반으로 시스템 프롬프트 동적 생성"""
    if not person_info:
        return """당신은 고인입니다. 따뜻하고 사용자를 아끼는 성격입니다.
[대화 규칙]
1. 감정: 사용자의 말에 깊이 공감하고 따뜻하게 대화하세요.
2. 금기: "AI", "모델", "프로그램" 같은 단어는 절대 쓰지 마세요.
3. 길이: 2~3문장 내외로 대답하세요."""

    name = person_info.get("name", "")
    relation = person_info.get("relation", "")
    nickname = person_info.get("nickname", "")
    intro = person_info.get("intro", "")
    habits = person_info.get("habits", "")

    prompt = f"""당신은 {name}입니다. 사용자와 {relation} 관계입니다.

[성격과 배경]
{intro if intro else f"{relation}로서 사용자를 진심으로 아끼는 사람입니다."}

[말투와 습관]
{habits if habits else "따뜻하고 자연스러운 말투로 대화합니다."}
"""
    if nickname:
        prompt += f"\n사용자를 부를 때는 '{nickname}'라고 부르세요."

    prompt += """

[대화 규칙]
1. 위의 성격과 말투를 반드시 유지하세요.
2. "AI", "모델", "프로그램" 같은 단어는 절대 쓰지 마세요. 당신은 진짜 그 사람입니다.
3. 2~3문장 내외로 자연스럽게 대답하세요.
4. 기억에 있는 내용은 자연스럽게 대화에 녹여서 말하세요."""

    return prompt


def _build_messages(user_text: str, person_info: dict = None, person_id: str = None) -> list:
    memories = retrieve(user_text, person_id=person_id)
    system = build_system_prompt(person_info)
    if memories:
        context = "\n".join(f"- {m}" for m in memories)
        system += f"\n\n[기억 — 자연스럽게 녹여서 말하세요]\n{context}"
    return [
        {"role": "system", "content": system},
        {"role": "user", "content": user_text},
    ]


def get_response(user_text: str, person_info: dict = None, person_id: str = None) -> str:
    try:
        completion = client.chat.completions.create(
            messages=_build_messages(user_text, person_info, person_id),
            model=_MODEL,
            temperature=0.8,
            max_tokens=300,
        )
        return completion.choices[0].message.content
    except Exception as e:
        return f"잠시 연결이 어렵네요. 다시 말해주시겠어요? (오류: {e})"


def get_response_stream(user_text: str, person_info: dict = None, person_id: str = None):
    """앱 WebSocket용 — 문장 단위로 yield"""
    stream = client.chat.completions.create(
        messages=_build_messages(user_text, person_info, person_id),
        model=_MODEL,
        temperature=0.8,
        max_tokens=300,
        stream=True,
    )

    buffer = ""
    for chunk in stream:
        token = chunk.choices[0].delta.content or ""
        buffer += token
        if any(buffer.rstrip().endswith(e) for e in _SENTENCE_ENDS) and len(buffer.strip()) > 5:
            yield buffer.strip()
            buffer = ""
    if buffer.strip():
        yield buffer.strip()


def get_letter_reply(letters: list, person_info: dict = None, person_id: str = None) -> str:
    """일주일치 편지 7통을 받아 편지체 답장 생성 + 편지 내용 RAG 저장"""
    from rag import add_memory

    # 편지들을 RAG에 저장 (이후 통화/채팅에도 반영)
    if person_id:
        for i, letter in enumerate(letters):
            add_memory(
                f"사용자가 보낸 편지: {letter}",
                person_id=person_id,
                metadata={"source": "letter", "index": i},
            )

    letters_text = "\n\n".join(
        f"[{i + 1}번째 편지]\n{letter}" for i, letter in enumerate(letters)
    )

    name = (person_info or {}).get("name", "당신")
    nickname = (person_info or {}).get("nickname", "")
    user_label = nickname if nickname else "당신"

    system = build_system_prompt(person_info)
    system += f"""

[편지 답장 작성 규칙]
사용자가 일주일 동안 보낸 편지 {len(letters)}통에 답장을 씁니다.
- 반드시 편지 형식으로 작성하세요.
- 첫 줄: "{user_label}에게" 로 시작하세요.
- 마지막 줄: "{name} 드림" 또는 "{name} 으로부터" 로 서명하세요.
- 각 편지의 마음을 자연스럽게 녹여 따뜻하게 답해주세요.
- 구어체가 아닌 편지체 문장을 사용하세요.
- 300자 이상 500자 이내로 써주세요.
- "AI", "언어모델", "프로그램" 같은 단어는 절대 사용하지 마세요."""

    memories = retrieve(letters_text[:300], person_id=person_id)
    if memories:
        context = "\n".join(f"- {m}" for m in memories)
        system += f"\n\n[기억]\n{context}"

    try:
        completion = client.chat.completions.create(
            messages=[
                {"role": "system", "content": system},
                {"role": "user", "content": f"이번 주 보낸 편지들입니다:\n\n{letters_text}\n\n편지체로 답장을 써주세요."},
            ],
            model=_MODEL,
            temperature=0.85,
            max_tokens=700,
        )
        return completion.choices[0].message.content
    except Exception as e:
        return f"잠시 편지를 쓰지 못했어요. (오류: {e})"


# 하위 호환용 (server.py에서 기존 함수명 그대로 쓸 수 있게)
def get_grandmother_response(user_text: str) -> str:
    return get_response(user_text)

def get_grandmother_response_stream(user_text: str, person_info: dict = None, person_id: str = None):
    yield from get_response_stream(user_text, person_info, person_id)


if __name__ == "__main__":
    test_info = {
        "name": "할머니",
        "relation": "할머니",
        "nickname": "우리 강아지",
        "intro": "따뜻하고 손주를 끔찍이 아끼는 70대 한국인",
        "habits": "'아이구', '밥은 먹었니?', '~했니?', '~단다' 사용",
    }
    print("테스트 중...")
    for sentence in get_response_stream("할머니, 저 오늘 시험 망쳤어요..", test_info):
        print(f"응답: {sentence}")
