from pathlib import Path
import chromadb
from sentence_transformers import SentenceTransformer

_DB_PATH = Path(__file__).parent / "rag_db"
_EMBED_MODEL = "paraphrase-multilingual-MiniLM-L12-v2"

_client = None
_collection = None
_embedder = None


def _get_embedder():
    global _embedder
    if _embedder is None:
        print(f"[RAG 임베딩 모델 로드] {_EMBED_MODEL}")
        _embedder = SentenceTransformer(_EMBED_MODEL)
    return _embedder


def _get_collection():
    global _client, _collection
    if _collection is None:
        _client = chromadb.PersistentClient(path=str(_DB_PATH))
        _collection = _client.get_or_create_collection("memories")
    return _collection


def add_memory(text: str, person_id: str = "default", metadata: dict = None):
    """고인의 기억/사실을 벡터 DB에 저장 (고인별 분리)"""
    if not text.strip():
        return
    collection = _get_collection()
    embedder = _get_embedder()
    embedding = embedder.encode(text).tolist()
    doc_id = str(abs(hash(f"{person_id}:{text}")))

    meta = {"person_id": person_id, "source": "manual"}
    if metadata:
        meta.update(metadata)

    collection.upsert(
        ids=[doc_id],
        embeddings=[embedding],
        documents=[text],
        metadatas=[meta],
    )
    print(f"[RAG 저장] [{person_id}] {text[:40]}...")


def retrieve(query: str, person_id: str = None, n_results: int = 3) -> list[str]:
    """사용자 발화와 관련된 기억 검색 (고인 필터 적용)"""
    collection = _get_collection()
    if collection.count() == 0:
        return []

    embedder = _get_embedder()
    embedding = embedder.encode(query).tolist()

    where = {"person_id": person_id} if person_id else None

    try:
        results = collection.query(
            query_embeddings=[embedding],
            n_results=min(n_results, collection.count()),
            where=where,
        )
        return results["documents"][0]
    except Exception:
        # person_id 필터 결과 없으면 전체 검색
        results = collection.query(
            query_embeddings=[embedding],
            n_results=min(n_results, collection.count()),
        )
        return results["documents"][0]


def list_memories(person_id: str = None) -> list[str]:
    collection = _get_collection()
    if collection.count() == 0:
        return []
    if person_id:
        result = collection.get(where={"person_id": person_id})
    else:
        result = collection.get()
    return result["documents"]
