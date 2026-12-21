"""Shared settings for the Contoso Legal HorizonDB lab.

Every script in this folder imports this module. It reads src/.env, builds the
psycopg connection settings, and defines the object names that the scripts share.
"""
import os
from pathlib import Path

from dotenv import load_dotenv

SRC_DIR = Path(__file__).resolve().parent
LAB_ROOT = SRC_DIR.parent
ENV_PATH = SRC_DIR / ".env"
CSV_PATH = LAB_ROOT / "data" / "cases.csv"

if not ENV_PATH.exists():
    raise FileNotFoundError(
        f"Could not find {ENV_PATH}. Run infra/write-env.ps1, or copy src/.env.sample "
        "to src/.env and fill in your values."
    )
load_dotenv(dotenv_path=ENV_PATH, override=True)

# Azure OpenAI deployments in Microsoft Foundry
AZURE_OPENAI_ENDPOINT = os.environ["AZURE_OPENAI_ENDPOINT"]
AZURE_OPENAI_KEY = os.environ["AZURE_OPENAI_KEY"]
AZURE_OPENAI_DEPLOYMENT = os.environ["AZURE_OPENAI_DEPLOYMENT"]
AZURE_EMBED_DEPLOYMENT = os.environ["AZURE_EMBED_DEPLOYMENT"]
AZURE_API_VERSION = os.environ.get("AZURE_API_VERSION", "")

# Azure HorizonDB connection. HorizonDB accepts TLS connections only.
DB_CONFIG = {
    "host": os.environ["AZURE_PG_HOST"],
    "dbname": os.environ.get("AZURE_PG_NAME", "postgres"),
    "user": os.environ["AZURE_PG_USER"],
    "password": os.environ["AZURE_PG_PASSWORD"],
    "port": os.environ.get("AZURE_PG_PORT", "5432"),
    "sslmode": os.environ.get("AZURE_PG_SSLMODE", "require"),
}

# Object names shared by every script
SOURCE_TABLE = "public.cases"                 # metadata, full opinions, BM25, graph, extract
CHUNK_TABLE = "public.case_opinion_chunks"    # AI pipeline sink: one row per opinion chunk
PIPELINE_NAME = "case_opinion_embedding_pipeline"
GRAPH_NAME = "case_graph"
GRAPH_PIPELINE_NAME = "case_graph_load"
BM25_INDEX = "idx_cases_bm25"
DISKANN_INDEX = "idx_case_opinion_chunks_diskann"
CHAT_MODEL = "lab-chat"                       # alias in the azure_ai model registry
EMBED_MODEL = "lab-embedding"                 # alias in the azure_ai model registry
EMBED_DIMS = 1536                             # text-embedding-3-small output size


def require_api_version() -> str:
    """The application-side clients (Agent Framework, Mem0) need a real API version."""
    if AZURE_API_VERSION.strip().upper() in {"", "NULL", "NONE", "YOUR_SUPPORTED_API_VERSION"}:
        raise ValueError("Set AZURE_API_VERSION in src/.env to a version your Foundry resource supports.")
    return AZURE_API_VERSION


def banner(title: str) -> None:
    print("\n" + "=" * 70)
    print(title)
    print("=" * 70)
