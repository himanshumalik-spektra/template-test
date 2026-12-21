"""Exercise 3, Task 2: chunk and embed every opinion with a HorizonDB AI pipeline.

1. Creates the sink table public.case_opinion_chunks.
2. Creates the pipeline:  public.cases -> ai.chunk_step -> ai.embed_step -> sink
3. Runs it (manual trigger) and polls ai.status() until it finishes.
4. Enriches the output: maps every chunk back to its source case ID and copies
   court_level and decision_date, which the DiskANN filters use later.
5. Verifies the output before you build indexes on it.

Run with --verify-only to repeat step 5 without rebuilding anything.
"""
import sys
import time

import psycopg

from lab_config import (
    CHUNK_TABLE, DB_CONFIG, EMBED_DIMS, EMBED_MODEL, PIPELINE_NAME, SOURCE_TABLE, banner,
)

POLL_SECONDS = 10
POLL_TIMEOUT_S = 1800
TERMINAL_STATES = {"completed", "succeeded", "failed", "cancelled", "error"}


def show_status(cur) -> dict:
    cur.execute("SELECT * FROM ai.status(%s);", (PIPELINE_NAME,))
    columns = [c.name for c in cur.description]
    rows = cur.fetchall()
    if not rows:
        print("  (ai.status returned no rows yet)")
        return {}
    latest = dict(zip(columns, rows[0]))
    print("  " + "  ".join(f"{k}={v}" for k, v in latest.items()))
    return latest


def create_sink(cur) -> None:
    banner("Step 1 - Create the pipeline sink table")
    try:
        cur.execute("SELECT ai.drop_pipeline(%s);", (PIPELINE_NAME,))
        print(f"Dropped the existing pipeline {PIPELINE_NAME}.")
    except Exception as e:
        print(f"No existing pipeline to drop ({str(e).splitlines()[0]}).")
    cur.execute(f"DROP TABLE IF EXISTS {CHUNK_TABLE} CASCADE;")
    # The pipeline writes doc_id, chunk_index, chunk_text and embedding.
    # metadata, court_level and decision_date are filled by the enrichment step.
    cur.execute(f"""
        CREATE TABLE {CHUNK_TABLE} (
            doc_id        INT,
            chunk_index   INT,
            chunk_text    TEXT,
            embedding     vector({EMBED_DIMS}),
            metadata      JSONB,
            court_level   TEXT,
            decision_date DATE
        );
    """)
    cur.execute(f"CREATE INDEX idx_case_opinion_chunks_doc_id ON {CHUNK_TABLE} (doc_id);")
    cur.execute(
        f"CREATE INDEX idx_case_opinion_chunks_court_date ON {CHUNK_TABLE} (court_level, decision_date);"
    )
    print(f"Created {CHUNK_TABLE} with B-tree indexes for linkage and filters.")


def create_and_run_pipeline(cur) -> None:
    banner("Step 2 - Create the AI pipeline and run it")
    cur.execute(
        """
        SELECT ai.create_pipeline(
            name    => %(name)s,
            source  => ai.table_source(table_name => 'cases', incremental_column => 'id',
                                       schema_name => 'public'),
            steps   => ARRAY[
                ai.chunk_step(input => 'opinion', method => 'token', chunk_size => 512, overlap => 64),
                ai.embed_step(input => 'chunk_text', model => %(embed_model)s, dimensions => %(dims)s)
            ],
            trigger => 'manual',
            sink    => ai.table_sink(table_name => 'case_opinion_chunks', schema_name => 'public')
        );
        """,
        {"name": PIPELINE_NAME, "embed_model": EMBED_MODEL, "dims": EMBED_DIMS},
    )
    print(f"Created pipeline {PIPELINE_NAME}.")
    try:
        cur.execute("SELECT ai.explain(%s);", (PIPELINE_NAME,))
        print("\nCompiled pipeline definition:")
        for row in cur.fetchall():
            print(f"  {row[0]}")
    except Exception as error:
        print(f"(ai.explain unavailable: {str(error).splitlines()[0]})")

    cur.execute("SELECT ai.run(%s);", (PIPELINE_NAME,))
    print(f"\nStarted the first run. Polling every {POLL_SECONDS} seconds (about 5-10 minutes)...")
    start = time.monotonic()
    while True:
        elapsed = int(time.monotonic() - start)
        print(f"\n[{elapsed}s] ai.status('{PIPELINE_NAME}'):")
        status = show_status(cur)
        cur.execute(f"SELECT count(*), count(embedding) FROM {CHUNK_TABLE};")
        rows, embedded = cur.fetchone()
        print(f"  sink rows={rows}  rows with embedding={embedded}")
        state = str(status.get("last_run_status", "")).lower()
        if state in TERMINAL_STATES:
            break
        if elapsed >= POLL_TIMEOUT_S:
            raise TimeoutError("Stopped polling. Check ai.status() and run the script again later.")
        time.sleep(POLL_SECONDS)
    if state not in {"completed", "succeeded"}:
        raise RuntimeError(f"The pipeline ended with state {state!r}. Check ai.pipeline_runs.error.")


def enrich_output(cur) -> None:
    """Replace the pipeline's internal doc_id with public.cases.id and copy the filter columns.

    In this preview, the chunk step emits an internal ordinal as doc_id and doesn't carry
    source columns through. Each document is mapped to exactly one source opinion (via its
    whitespace-normalized first chunk); the update runs only if every mapping is unique.
    """
    banner("Step 3 - Enrich the chunks with case IDs and filter metadata")
    mapping_cte = f"""
        WITH probes AS MATERIALIZED (
            SELECT DISTINCT ON (doc_id)
                   doc_id AS pipeline_doc_id,
                   btrim(regexp_replace(chunk_text, '[[:space:]]+', ' ', 'g')) AS normalized
            FROM {CHUNK_TABLE}
            ORDER BY doc_id, chunk_index
        ),
        sources AS MATERIALIZED (
            SELECT id, court_level, decision_date,
                   btrim(regexp_replace(opinion, '[[:space:]]+', ' ', 'g')) AS normalized
            FROM {SOURCE_TABLE}
        ),
        mapping AS MATERIALIZED (
            SELECT probes.pipeline_doc_id, sources.id AS case_id,
                   sources.court_level, sources.decision_date, sources.normalized
            FROM probes
            JOIN sources ON probes.normalized <> ''
              AND position(probes.normalized IN sources.normalized) > 0
        )
    """
    with cur.connection.transaction():
        cur.execute(f"LOCK TABLE {SOURCE_TABLE} IN SHARE MODE;")
        cur.execute(f"LOCK TABLE {CHUNK_TABLE} IN SHARE ROW EXCLUSIVE MODE;")
        cur.execute(mapping_cte + f"""
            SELECT count(DISTINCT pipeline_doc_id), count(*), count(DISTINCT case_id),
                   (SELECT count(DISTINCT doc_id) FROM {CHUNK_TABLE}),
                   (SELECT count(*) FROM {SOURCE_TABLE})
            FROM mapping;
        """)
        mapped_docs, mapping_rows, mapped_cases, pipeline_docs, source_cases = cur.fetchone()
        if not (0 < mapped_docs == mapping_rows == mapped_cases == pipeline_docs == source_cases):
            raise RuntimeError(
                "Could not map every pipeline document to exactly one case: "
                f"mapped={mapped_docs}, candidates={mapping_rows}, cases={mapped_cases}, "
                f"expected={pipeline_docs}, source_cases={source_cases}. No rows changed."
            )
        cur.execute(mapping_cte + f"""
            SELECT count(*)
            FROM {CHUNK_TABLE} AS chunks
            LEFT JOIN mapping ON chunks.doc_id = mapping.pipeline_doc_id
            WHERE mapping.case_id IS NULL
               OR chunks.chunk_index IS NULL
               OR chunks.chunk_text IS NULL
               OR btrim(regexp_replace(chunks.chunk_text, '[[:space:]]+', ' ', 'g')) = ''
               OR position(btrim(regexp_replace(chunks.chunk_text, '[[:space:]]+', ' ', 'g'))
                           IN mapping.normalized) = 0;
        """)
        invalid = cur.fetchone()[0]
        if invalid:
            raise RuntimeError(f"{invalid} chunks don't match their source opinion. No rows changed.")
        cur.execute(mapping_cte + f"""
            UPDATE {CHUNK_TABLE} AS chunks
            SET doc_id        = mapping.case_id,
                metadata      = jsonb_build_object('source_case_id', mapping.case_id),
                court_level   = mapping.court_level,
                decision_date = mapping.decision_date
            FROM mapping
            WHERE chunks.doc_id = mapping.pipeline_doc_id;
        """)
        print(f"Enriched {cur.rowcount} chunks with verified case IDs, court and decision date.")


def verify(cur) -> bool:
    banner("Step 4 - Verify the pipeline output")
    results = []

    def check(ok, label):
        results.append(bool(ok))
        print(f"{'[PASS]' if ok else '[FAIL]'} {label}")

    cur.execute(f"SELECT count(*) FROM {SOURCE_TABLE};")
    sources = cur.fetchone()[0]
    check(sources > 0, f"Source cases: {sources}")
    cur.execute(f"SELECT count(*), count(DISTINCT doc_id) FROM {CHUNK_TABLE};")
    chunks, cases_with_chunks = cur.fetchone()
    check(chunks > 0, f"Chunks: {chunks} across {cases_with_chunks} cases")
    cur.execute(f"SELECT count(*) FROM {CHUNK_TABLE} WHERE embedding IS NULL;")
    check(cur.fetchone()[0] == 0, "Every chunk has an embedding")
    cur.execute(f"SELECT DISTINCT vector_dims(embedding) FROM {CHUNK_TABLE} WHERE embedding IS NOT NULL;")
    dims = sorted(r[0] for r in cur.fetchall())
    check(dims == [EMBED_DIMS], f"Embedding dimensions: {dims}")
    cur.execute(f"SELECT count(*) FROM {CHUNK_TABLE} WHERE court_level IS NULL OR decision_date IS NULL;")
    check(cur.fetchone()[0] == 0, "Every chunk has court and date filter metadata")
    cur.execute(f"""
        SELECT count(*) FROM {SOURCE_TABLE} c
        WHERE NOT EXISTS (SELECT 1 FROM {CHUNK_TABLE} k WHERE k.doc_id = c.id);
    """)
    check(cur.fetchone()[0] == 0, "Every case has at least one chunk")
    cur.execute(f"""
        SELECT count(*) FROM {CHUNK_TABLE} k LEFT JOIN {SOURCE_TABLE} c ON c.id = k.doc_id
        WHERE c.id IS NULL;
    """)
    check(cur.fetchone()[0] == 0, "No orphaned chunks")

    print("\nSample semantic search (exact scan, before the DiskANN index exists):")
    cur.execute(
        f"""
        WITH q AS MATERIALIZED (SELECT azure_openai.create_embeddings(%s, %s)::vector AS qv)
        SELECT k.doc_id, c.name, k.chunk_index, k.embedding <=> (SELECT qv FROM q) AS distance
        FROM {CHUNK_TABLE} k JOIN {SOURCE_TABLE} c ON c.id = k.doc_id
        ORDER BY k.embedding <=> (SELECT qv FROM q)
        LIMIT 5;
        """,
        (EMBED_MODEL, "the city regraded the road and now the property floods"),
    )
    for doc_id, name, idx, distance in cur.fetchall():
        print(f"  case {doc_id} | chunk {idx} | distance={distance:.4f} | {name}")
    return all(results)


with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    if "--verify-only" not in sys.argv:
        create_sink(cur)
        create_and_run_pipeline(cur)
        enrich_output(cur)
    ok = verify(cur)

print("\nDone. All checks passed. Next: python 04_build_citation_graph.py" if ok
      else "\nOne or more checks failed. Fix them before you continue.")
