"""
얼굴 인식 엔진
- 지인/가족 사진 업로드 시 → 임베딩 추출 & 저장
- 영상통화 중 카메라 프레임 → 저장된 임베딩과 매칭 → 이름/관계 반환
"""
import os
import json
import numpy as np
from pathlib import Path

os.environ["TF_ENABLE_ONEDNN_OPTS"] = "0"

_EMB_DIR = Path(__file__).parent / "face_embeddings"
_EMB_DIR.mkdir(exist_ok=True)

_MODEL = "Facenet"   # 가볍고 정확도 좋음
_THRESHOLD = 10.0    # 거리 임계값 (낮을수록 엄격)


def _emb_path(person_id: str) -> Path:
    return _EMB_DIR / f"{person_id}.json"


def register_face(person_id: str, image_path: str, name: str, relation: str) -> bool:
    """지인 사진에서 임베딩 추출 후 저장"""
    try:
        from deepface import DeepFace
        result = DeepFace.represent(
            img_path=image_path,
            model_name=_MODEL,
            enforce_detection=False,
        )
        if not result:
            return False

        embedding = result[0]["embedding"]
        data_path = _emb_path(person_id)

        # 기존 데이터 불러와서 추가
        entries = []
        if data_path.exists():
            entries = json.loads(data_path.read_text(encoding="utf-8"))

        entries.append({
            "name": name,
            "relation": relation,
            "embedding": embedding,
            "image_path": image_path,
        })
        data_path.write_text(json.dumps(entries, ensure_ascii=False), encoding="utf-8")
        print(f"[얼굴 등록] {name} ({relation}) → {person_id}")
        return True
    except Exception as e:
        print(f"[얼굴 등록 실패] {e}")
        return False


def recognize_face(person_id: str, frame_path: str) -> dict | None:
    """
    카메라 프레임에서 얼굴 인식
    Returns: {"name": "홍길동", "relation": "딸", "distance": 7.2} or None
    """
    data_path = _emb_path(person_id)
    if not data_path.exists():
        return None

    entries = json.loads(data_path.read_text(encoding="utf-8"))
    if not entries:
        return None

    try:
        from deepface import DeepFace
        result = DeepFace.represent(
            img_path=frame_path,
            model_name=_MODEL,
            enforce_detection=False,
        )
        if not result:
            return None

        frame_emb = np.array(result[0]["embedding"])

        best = None
        best_dist = float("inf")

        for entry in entries:
            stored_emb = np.array(entry["embedding"])
            dist = float(np.linalg.norm(frame_emb - stored_emb))
            if dist < best_dist:
                best_dist = dist
                best = entry

        if best and best_dist < _THRESHOLD:
            return {
                "name": best["name"],
                "relation": best["relation"],
                "distance": round(best_dist, 2),
            }
        return None

    except Exception as e:
        print(f"[얼굴 인식 실패] {e}")
        return None


def get_registered_faces(person_id: str) -> list[dict]:
    """등록된 지인 목록 반환"""
    data_path = _emb_path(person_id)
    if not data_path.exists():
        return []
    entries = json.loads(data_path.read_text(encoding="utf-8"))
    return [{"name": e["name"], "relation": e["relation"]} for e in entries]
