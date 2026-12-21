"""Long-term memory for the agent with Mem0, stored in HorizonDB (pgvector).

Mem0 uses the chat deployment to extract facts from each conversation turn and the
embedding deployment to store and search them. The memories live in the same
HorizonDB database as the case law, in the collection contoso_counsel_memory.

Adapted from Notebook 2, Part 3.7 of github.com/microsoft/ignite26-LAB692 (MIT license).
"""
import socket
import time
from urllib.parse import quote

from mem0 import Memory

from lab_config import (
    AZURE_EMBED_DEPLOYMENT, AZURE_OPENAI_DEPLOYMENT, AZURE_OPENAI_ENDPOINT,
    AZURE_OPENAI_KEY, DB_CONFIG, EMBED_DIMS,
)

# Mem0 builds a connection URL, so a password with '@' or ':' must be URL-encoded.
# The resolved IP is pinned to avoid DNS issues in Mem0's pool threads.
_pg_ip = socket.gethostbyname(DB_CONFIG["host"])
_openai_v1 = AZURE_OPENAI_ENDPOINT.rstrip("/") + "/openai/v1/"

MEM0_CONFIG = {
    "vector_store": {
        "provider": "pgvector",
        "config": {
            "host": _pg_ip,
            "port": int(DB_CONFIG["port"]),
            "user": DB_CONFIG["user"],
            "password": quote(DB_CONFIG["password"], safe=""),
            "dbname": DB_CONFIG["dbname"],
            "collection_name": "contoso_counsel_memory",
            "embedding_model_dims": EMBED_DIMS,
        },
    },
    "llm": {
        "provider": "openai",
        "config": {
            "model": AZURE_OPENAI_DEPLOYMENT,
            "api_key": AZURE_OPENAI_KEY,
            "openai_base_url": _openai_v1,
        },
    },
    "embedder": {
        "provider": "openai",
        "config": {
            "model": AZURE_EMBED_DEPLOYMENT,
            "api_key": AZURE_OPENAI_KEY,
            "openai_base_url": _openai_v1,
            "embedding_dims": EMBED_DIMS,
        },
    },
}


def create_memory() -> Memory:
    memory = Memory.from_config(MEM0_CONFIG)
    # Create both collections up front, before searches start worker threads
    memory.vector_store.create_col()
    memory.entity_store.create_col()
    return memory


def search_memories(memory: Memory, query: str, user_id: str, limit: int = 5) -> list[str]:
    """memory.search with a short retry loop, so a HorizonDB failover doesn't break a turn.

    Mem0 keeps a long-lived connection pool; during a failover those connections drop
    for a few seconds. The research tools don't need this because they connect per call.
    """
    for attempt in range(1, 6):
        try:
            hits = memory.search(query=query, filters={"user_id": user_id}, limit=limit)
            return [h["memory"] for h in hits.get("results", [])]
        except Exception as exc:
            print(f"Mem0: search attempt {attempt}/5 failed ({exc}). Retrying...")
            time.sleep(1)
    print("Mem0: search unavailable after 5 attempts, continuing without memories.")
    return []


def save_turn(memory: Memory, user_message: str, answer: str, user_id: str) -> list[str]:
    """Let Mem0 extract durable facts from this turn and store them."""
    added = memory.add(
        [{"role": "user", "content": user_message}, {"role": "assistant", "content": answer}],
        user_id=user_id,
    )
    return [m["memory"] for m in added.get("results", [])]


def format_memories(items: list[str]) -> str:
    return "\n".join(f"- {m}" for m in items) if items else "(no memories yet)"
