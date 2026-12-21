"""Exercise 2, Task 4: check the extensions and register the Foundry models in HorizonDB.

1. Reads azure.extensions and shared_preload_libraries from the parameter group.
2. Creates the extensions the lab needs (skips any that are already installed).
3. Registers the chat and embedding deployments in the azure_ai model registry
   as the aliases lab-chat and lab-embedding.
4. Tests both aliases from SQL.
"""
import json

import psycopg

from lab_config import (
    AZURE_EMBED_DEPLOYMENT, AZURE_OPENAI_DEPLOYMENT, AZURE_OPENAI_ENDPOINT,
    AZURE_OPENAI_KEY, CHAT_MODEL, DB_CONFIG, EMBED_MODEL, banner,
)

REQUIRED_EXTENSIONS = [
    ("azure_ai", "AI functions in SQL and the ai.* AI pipeline API"),
    ("vector", "the vector data type and similarity operators"),
    ("age", "Apache AGE property graph"),
    ("pg_diskann", "DiskANN vector index with filtering"),
    ("pg_textsearch", "BM25 full-text index"),
]
OPTIONAL_EXTENSIONS = [("pg_durable", "durable AI pipeline run history")]
REQUIRED_PRELOADS = {"age", "pg_textsearch"}


def parse_setting(value):
    return {item.strip() for item in (value or "").split(",") if item.strip()}


banner("Step 1 - Check the parameter group and create the extensions")
with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    cur.execute("SELECT extname FROM pg_extension;")
    installed = {row[0] for row in cur.fetchall()}
    cur.execute("SELECT name FROM pg_available_extensions;")
    available = {row[0] for row in cur.fetchall()}
    cur.execute(
        "SELECT current_setting('azure.extensions', true), "
        "current_setting('shared_preload_libraries', true);"
    )
    allowed_value, preloaded_value = cur.fetchone()
    allowed, preloaded = parse_setting(allowed_value), parse_setting(preloaded_value)
    print(f"azure.extensions         : {allowed_value or '(empty)'}")
    print(f"shared_preload_libraries : {preloaded_value or '(empty)'}\n")

    missing = [e for e, _ in REQUIRED_EXTENSIONS if e not in installed and e not in available]
    if missing:
        raise RuntimeError("This HorizonDB cluster doesn't offer: " + ", ".join(missing))
    missing_preloads = sorted(REQUIRED_PRELOADS - preloaded)
    if missing_preloads:
        raise RuntimeError(
            "Add " + ", ".join(missing_preloads) + " to shared_preload_libraries in the "
            "parameter group, wait for the pool to show In sync, then run this script again."
        )
    not_allowed = [e for e, _ in REQUIRED_EXTENSIONS if e not in installed and e not in allowed]
    if not_allowed:
        raise RuntimeError(
            "Add " + ", ".join(not_allowed) + " to azure.extensions in the parameter group, "
            "then run this script again."
        )

    # HorizonDB can run the allow-list check even for CREATE EXTENSION IF NOT EXISTS,
    # so only create the extensions that aren't installed yet.
    for ext, why in REQUIRED_EXTENSIONS:
        if ext not in installed:
            cur.execute(f"CREATE EXTENSION {ext} CASCADE;")
            installed.add(ext)
            print(f"[OK] {ext:<14} created now   - {why}")
        else:
            print(f"[OK] {ext:<14} already there - {why}")
    for ext, why in OPTIONAL_EXTENSIONS:
        if ext in installed:
            print(f"[OK] {ext:<14} already there - {why}")
        elif ext in allowed and ext in preloaded:
            cur.execute(f"CREATE EXTENSION {ext} CASCADE;")
            print(f"[OK] {ext:<14} created now   - {why}")
        else:
            print(f"[--] {ext:<14} skipped       - not in the parameter group (optional)")

banner("Step 2 - Register the Foundry deployments in the azure_ai model registry")
with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    for alias in (CHAT_MODEL, EMBED_MODEL):
        try:  # makes the script safe to run again
            cur.execute("SELECT model_registry.model_remove(%s);", (alias,))
        except Exception:
            pass
    # Arguments: alias, endpoint, deployment, model, API version (NULL = default),
    # auth type, key. The key is passed as a parameter, so it never appears in the SQL text.
    for alias, deployment in ((CHAT_MODEL, AZURE_OPENAI_DEPLOYMENT), (EMBED_MODEL, AZURE_EMBED_DEPLOYMENT)):
        cur.execute(
            "SELECT model_registry.model_add(%s, %s, %s, %s, %s, 'subscription-key', %s);",
            (alias, AZURE_OPENAI_ENDPOINT, deployment, deployment, None, AZURE_OPENAI_KEY),
        )
        print(f"Registered {alias:<14} -> {deployment}")
    cur.execute(
        "SELECT alias, deployment_name, auth_type FROM model_registry.model_list_all() ORDER BY alias;"
    )
    for row in cur.fetchall():
        print("  ", row)

banner("Step 3 - Test the aliases from SQL")
with psycopg.connect(**DB_CONFIG) as conn, conn.cursor() as cur:
    cur.execute(
        "SELECT azure_ai.generate(%s, %s);",
        ("In one sentence, what does a legal research assistant do?", CHAT_MODEL),
    )
    print("azure_ai.generate          :", cur.fetchone()[0])
    cur.execute(
        "SELECT azure_openai.create_embeddings(%s, %s)::vector;",
        (EMBED_MODEL, "The city regraded the road and now the property floods."),
    )
    embedding = cur.fetchone()[0]
    if isinstance(embedding, str):
        embedding = json.loads(embedding)
    print(f"azure_openai.create_embeddings: {len(embedding)} dimensions, first 3 = {list(embedding)[:3]}")

print("\nDone. The database is ready. Next: python 02_load_cases.py")
