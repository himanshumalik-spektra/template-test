"""Exercise 4, Task 2: build the BM25 full-text index and the DiskANN vector index.

- BM25 (pg_textsearch) on public.cases.opinion, for keyword and doctrine searches.
- DiskANN (pg_diskann) on public.case_opinion_chunks.embedding, for semantic searches
  that also filter on court_level and decision_date while the index is traversed.
"""
import psycopg

from lab_config import CHUNK_TABLE, DB_CONFIG, DISKANN_INDEX, EMBED_MODEL, SOURCE_TABLE, BM25_INDEX, banner

banner("Step 1 - BM25 full-text index (pg_textsearch)")
with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    cur.execute("SELECT extversion FROM pg_extension WHERE extname = 'pg_textsearch';")
    row = cur.fetchone()
    if not row:
        raise RuntimeError("pg_textsearch isn't installed. Run 01_prepare_database.py.")
    print(f"pg_textsearch version {row[0]}")

    cur.execute(f"DROP INDEX IF EXISTS {BM25_INDEX};")
    cur.execute(f"""
        CREATE INDEX {BM25_INDEX} ON {SOURCE_TABLE}
        USING bm25 (opinion) WITH (text_config = 'english');
    """)
    print(f"Created {BM25_INDEX} on {SOURCE_TABLE}(opinion).")

    # The <@> operator returns a BM25 score where LOWER means more relevant
    cur.execute(f"""
        SELECT id, name, opinion <@> 'surface water drainage' AS score
        FROM {SOURCE_TABLE}
        ORDER BY opinion <@> 'surface water drainage'
        LIMIT 5;
    """)
    print("\nTop 5 cases for 'surface water drainage':")
    for case_id, name, score in cur.fetchall():
        print(f"  [{case_id}] {name}  score={score:.4f}")

banner("Step 2 - DiskANN vector index (pg_diskann)")
with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    cur.execute(f"DROP INDEX IF EXISTS {DISKANN_INDEX};")
    # Try the compressed (spherical quantization) build first, then full precision
    variants = [
        ("spherical quantization", f"""
            CREATE INDEX {DISKANN_INDEX} ON {CHUNK_TABLE}
            USING diskann (embedding vector_cosine_ops) WITH (spherical_quantized = true);"""),
        ("full precision", f"""
            CREATE INDEX {DISKANN_INDEX} ON {CHUNK_TABLE}
            USING diskann (embedding vector_cosine_ops);"""),
    ]
    built = None
    for label, ddl in variants:
        try:
            cur.execute(ddl)
            built = label
            break
        except Exception as e:
            print(f"  {label} build unavailable: {str(e).splitlines()[0]}")
    if built is None:
        raise RuntimeError("Could not build the DiskANN index. Did 03_build_ai_pipeline.py pass?")

    cur.execute("""
        SELECT c.relname, i.indisvalid, pg_get_indexdef(i.indexrelid)
        FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
        WHERE c.relname = %s;
    """, (DISKANN_INDEX,))
    name, valid, definition = cur.fetchone()
    print(f"Created {name} ({built}), valid={valid}")
    print(f"  {definition}")

banner("Step 3 - Semantic search with DiskANN filtering")
with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    # Turn on DiskANN advanced filtering so WHERE predicates apply during the index scan
    cur.execute("SET diskann.enable_filter_hook = 'true';")
    cur.execute(
        f"""
        WITH q AS MATERIALIZED (SELECT azure_openai.create_embeddings(%s, %s)::vector AS qv)
        SELECT k.doc_id, c.name, k.decision_date, k.embedding <=> (SELECT qv FROM q) AS distance
        FROM {CHUNK_TABLE} k JOIN {SOURCE_TABLE} c ON c.id = k.doc_id
        WHERE k.court_level = 'Washington Supreme Court'
          AND k.decision_date >= DATE '1950-01-01'
        ORDER BY k.embedding <=> (SELECT qv FROM q)
        LIMIT 5;
        """,
        (EMBED_MODEL, "water from a public road drains onto private land after regrading"),
    )
    print("Washington Supreme Court cases since 1950, closest to the fact pattern:")
    for doc_id, name, decided, distance in cur.fetchall():
        print(f"  [{doc_id}] {decided} {name}  distance={distance:.4f}")

print("\nDone. HorizonDB now serves relational, BM25, vector and graph queries.")
print("Next: python 06_test_tools.py")
