"""Exercise 4, Task 1: build the case citation graph with Apache AGE.

Each case becomes a (:case) node and every citation becomes a (a)-[:REF]->(b) edge,
meaning "case a cites case b". The citations come from the structured cites_to field
in temp_cases, so no LLM is needed to rediscover them.

The graph is loaded with a HorizonDB AI pipeline that has a graph sink:
  ai.create_graph (ontology) -> case_graph_source (one JSON document per case)
  -> ai.create_pipeline(..., sink => ai.graph_sink(...)) -> ai.run

Adapted from Notebook 1, Part 2.11 of github.com/microsoft/ignite26-LAB692 (MIT license).
"""
import time

import psycopg
from psycopg.types.json import Jsonb

from lab_config import DB_CONFIG, banner

banner("Build the citation graph case_graph with Apache AGE")

CASE_GRAPH_NAME = "case_graph"
CASE_GRAPH_PIPELINE_NAME = "case_graph_load"
CASE_GRAPH_ONTOLOGY = {
    "nodes": [
        {
            "label": "case",
            "identity": "case_id",
            "properties": ["case_id", "name", "decision_date", "court_level", "opinion"],
        }
    ],
    "edges": [{"label": "REF", "from": "case", "to": "case"}],
}
CASE_GRAPH_MAPPING = {
    "nodes": [
        {"label": "case", "property": "case_id", "from": "case_id"},
        {"label": "case", "property": "name", "from": "name"},
        {"label": "case", "property": "decision_date", "from": "decision_date"},
        {"label": "case", "property": "court_level", "from": "court_level"},
        {"label": "case", "property": "opinion", "from": "opinion"},
    ],
    "each": [
        {
            "path": "citations",
            "edges": [
                {
                    "edge_label": "REF",
                    "from_key": "$.case_id",
                    "to_key": "@.case_id",
                }
            ],
        }
    ],
}

# Shape the existing structured data; do not ask an LLM to rediscover citations.
CASE_GRAPH_DOCUMENTS_SQL = """
    WITH citation_pairs AS (
        SELECT DISTINCT
            raw.data ->> 'id' AS id_from,
            target.data ->> 'id' AS id_to
        FROM public.temp_cases raw
        CROSS JOIN LATERAL
            jsonb_array_elements(raw.data -> 'cites_to') AS citation
        CROSS JOIN LATERAL
            jsonb_array_elements_text(citation -> 'case_ids') AS cited(case_id)
        JOIN public.temp_cases target ON target.data ->> 'id' = cited.case_id
    ),
    citation_lists AS (
        SELECT id_from,
               jsonb_agg(
                   jsonb_build_object('case_id', id_to) ORDER BY id_to
               ) AS citations
        FROM citation_pairs
        GROUP BY id_from
    )
    SELECT c.id::text AS case_id,
           jsonb_build_object(
               'case_id', c.id::text,
               'name', c.name,
               'decision_date', c.decision_date::text,
               'court_level', c.court_level,
               'opinion', c.opinion,
               'citations', COALESCE(refs.citations, '[]'::jsonb)
           ) AS document
    FROM public.cases c
    LEFT JOIN citation_lists refs ON refs.id_from = c.id::text
"""
CASE_GRAPH_SOURCE_SQL = """
    CREATE TABLE IF NOT EXISTS public.case_graph_source (
        graph_row_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        case_id text NOT NULL UNIQUE,
        document jsonb NOT NULL CHECK (jsonb_typeof(document) = 'object'),
        CHECK (document ->> 'case_id' = case_id)
    );
"""
CASE_GRAPH_CREATE_SQL = """
    SELECT ai.create_graph(
        name => %s,
        ontology => %s
    );
"""
CASE_GRAPH_DESCRIPTORS_SQL = """
    SELECT ai.table_source(
               table_name => 'case_graph_source',
               incremental_column => 'graph_row_id',
               schema_name => 'public'
           ),
           ai.graph_sink(
               graph_name => %s,
               mappings => %s,
               source_column => 'document'
           );
"""
CASE_GRAPH_REGISTER_SQL = """
    SELECT ai.create_pipeline(
        name => %s,
        source => ai.table_source(
            table_name => 'case_graph_source',
            incremental_column => 'graph_row_id',
            schema_name => 'public'
        ),
        steps => ARRAY[]::jsonb[],
        sink => ai.graph_sink(
            graph_name => %s,
            mappings => %s,
            source_column => 'document'
        ),
        trigger => 'manual'
    );
"""
CASE_GRAPH_RUNTIME_SQL = """
    SELECT role.rolsuper,
           to_regprocedure('ai._graph_sink_load(bigint,bigint)') IS NOT NULL,
           EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_durable'),
           current_database() = current_setting('pg_durable.database', true)
    FROM pg_roles role
    WHERE role.rolname = current_user;
"""
CASE_GRAPH_STALE_SQL = f"""
    WITH expected AS ({CASE_GRAPH_DOCUMENTS_SQL})
    SELECT existing.case_id
    FROM public.case_graph_source existing
    LEFT JOIN expected USING (case_id)
    WHERE expected.case_id IS NULL
       OR existing.document IS DISTINCT FROM expected.document
    LIMIT 1;
"""
CASE_GRAPH_APPEND_SQL = f"""
    INSERT INTO public.case_graph_source (case_id, document)
    SELECT expected.case_id, expected.document
    FROM ({CASE_GRAPH_DOCUMENTS_SQL}) expected
    WHERE NOT EXISTS (
        SELECT 1 FROM public.case_graph_source existing
        WHERE existing.case_id = expected.case_id
    )
    ORDER BY expected.case_id::integer;
"""

with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    cur.execute("SET search_path = public, ag_catalog, \"$user\";")
    cur.execute("SELECT pg_try_advisory_lock(hashtext(%s));", (CASE_GRAPH_PIPELINE_NAME,))
    if not cur.fetchone()[0]:
        raise RuntimeError("Another case graph cell is running. Wait for it to finish.")

    cur.execute("""
        SELECT required.signature
        FROM unnest(ARRAY[
            'ai.create_graph(text,jsonb)',
            'ai.graph_sink(text,jsonb,text)',
            'ai.table_source(text,text,text)',
            'ai.create_pipeline(text,jsonb,jsonb[],jsonb,text,jsonb)',
            'ai.run(text)', 'ai.result(text)'
        ]) AS required(signature)
        WHERE to_regprocedure(required.signature) IS NULL;
    """)
    missing = [row[0] for row in cur.fetchall()]
    if missing:
        raise RuntimeError("This HorizonDB build is missing: " + ", ".join(missing))
    cur.execute("SELECT 1 FROM pg_extension WHERE extname = 'age';")
    if cur.fetchone() is None:
        raise RuntimeError("AGE is not installed. Run 01_prepare_database.py.")
    cur.execute(CASE_GRAPH_RUNTIME_SQL)
    is_superuser, durable_loader, durable_installed, worker_database_matches = cur.fetchone()
    if is_superuser:
        raise RuntimeError("ai.run rejects superusers. Connect as the nonsuperuser lab role.")
    if durable_loader and (not durable_installed or not worker_database_matches):
        raise RuntimeError(
            "This build uses durable graph loading. Have the administrator enable "
            "pg_durable and configure its workers for this lab database before continuing."
        )

    cur.execute("""
        SELECT (SELECT count(*) FROM public.cases),
               (SELECT count(*) FROM public.temp_cases),
               (SELECT count(DISTINCT data ->> 'id') FROM public.temp_cases),
               EXISTS (
                   SELECT 1
                   FROM public.cases c
                   FULL JOIN public.temp_cases raw ON raw.data ->> 'id' = c.id::text
                   WHERE c.id IS NULL OR raw.data IS NULL
               );
    """)
    case_count, raw_count, distinct_ids, mismatched_ids = cur.fetchone()
    if not case_count or case_count != raw_count or raw_count != distinct_ids or mismatched_ids:
        raise RuntimeError("cases and temp_cases must contain the same unique case IDs. Run 02_load_cases.py.")

    cur.execute("SELECT ontology FROM ai.graphs WHERE name = %s;", (CASE_GRAPH_NAME,))
    registered_graph = cur.fetchone()
    if registered_graph is None:
        cur.execute("SELECT 1 FROM ag_catalog.ag_graph WHERE name = %s;", (CASE_GRAPH_NAME,))
        if cur.fetchone() is not None:
            raise RuntimeError(
                "case_graph already exists outside this pipeline. Use a fresh lab database "
                "or an explicitly reviewed reset; this cell will not delete it."
            )
        cur.execute(CASE_GRAPH_CREATE_SQL, (CASE_GRAPH_NAME, Jsonb(CASE_GRAPH_ONTOLOGY)))
    elif registered_graph[0] != CASE_GRAPH_ONTOLOGY:
        raise RuntimeError("Existing case_graph has a different ontology; it was not changed.")

    cur.execute(CASE_GRAPH_SOURCE_SQL)
    cur.execute("""
        SELECT attname, format_type(atttypid, atttypmod), attidentity::text
        FROM pg_attribute
        WHERE attrelid = 'public.case_graph_source'::regclass
          AND attnum > 0 AND NOT attisdropped
        ORDER BY attnum;
    """)
    if cur.fetchall() != [
        ("graph_row_id", "bigint", "a"), ("case_id", "text", ""), ("document", "jsonb", "")
    ]:
        raise RuntimeError("Existing case_graph_source has an incompatible schema.")

    cur.execute(
        CASE_GRAPH_DESCRIPTORS_SQL, (CASE_GRAPH_NAME, Jsonb(CASE_GRAPH_MAPPING))
    )
    expected_source, expected_sink = cur.fetchone()
    cur.execute("""
        SELECT source_config, steps, sink_config, trigger_type, paused
        FROM ai.pipelines WHERE name = %s;
    """, (CASE_GRAPH_PIPELINE_NAME,))
    registered_pipeline = cur.fetchone()
    if registered_pipeline is None:
        cur.execute(
            CASE_GRAPH_REGISTER_SQL,
            (CASE_GRAPH_PIPELINE_NAME, CASE_GRAPH_NAME, Jsonb(CASE_GRAPH_MAPPING)),
        )
    elif registered_pipeline != (expected_source, [], expected_sink, "manual", False):
        raise RuntimeError("Existing case_graph_load has a different or paused definition.")

    cur.execute("""
        SELECT run_id, status
        FROM ai.result(%s) ORDER BY run_id DESC LIMIT 1;
    """, (CASE_GRAPH_PIPELINE_NAME,))
    previous_run = cur.fetchone()
    previous_run_id = previous_run[0] if previous_run else 0
    if previous_run and previous_run[1] not in {"completed", "failed", "cancelled"}:
        raise RuntimeError("A previous graph run is not terminal. Wait or inspect ai.result().")

    with conn.transaction():
        cur.execute(CASE_GRAPH_STALE_SQL)
        changed_case = cur.fetchone()
        if changed_case:
            raise RuntimeError(
                f"Case {changed_case[0]} or its citations changed. This append-only example "
                "does not retract old graph facts; review reconciliation before continuing."
            )
        cur.execute(CASE_GRAPH_APPEND_SQL)
        print(f"Prepared {cur.rowcount} new cases for incremental graph loading.")

    cur.execute("SELECT ai.run(%s);", (CASE_GRAPH_PIPELINE_NAME,))
    print(f"Dispatched {CASE_GRAPH_PIPELINE_NAME}: {cur.fetchone()[0]}")
    deadline = time.monotonic() + 1800
    while True:
        cur.execute("""
            SELECT run_id, status, rows_processed, error
            FROM ai.result(%s)
            WHERE run_id > %s
            ORDER BY run_id DESC LIMIT 1;
        """, (CASE_GRAPH_PIPELINE_NAME, previous_run_id))
        run = cur.fetchone()
        if run:
            print(f"Run {run[0]}: {run[1]}; source rows processed: {run[2]}")
            if run[1] == "completed":
                break
            if run[1] in {"failed", "cancelled"}:
                raise RuntimeError(f"Graph run {run[0]} ended {run[1]}: {run[3]}")
        if time.monotonic() >= deadline:
            raise TimeoutError(
                "Stopped polling; the graph run may still be active. Inspect ai.result() "
                "before rerunning or resetting anything."
            )
        time.sleep(5)

    cur.execute("""
        SELECT count(*), COALESCE(sum(jsonb_array_length(document -> 'citations')), 0)
        FROM public.case_graph_source;
    """)
    expected_nodes, expected_edges = cur.fetchone()
    cur.execute("""
        SELECT node_count
        FROM ag_catalog.cypher('case_graph', $$
            MATCH (n:case) RETURN count(n)
        $$) AS (node_count ag_catalog.agtype);
    """)
    actual_nodes = int(str(cur.fetchone()[0]))
    cur.execute("""
        SELECT edge_count
        FROM ag_catalog.cypher('case_graph', $$
            MATCH (:case)-[e:REF]->(:case) RETURN count(e)
        $$) AS (edge_count ag_catalog.agtype);
    """)
    actual_edges = int(str(cur.fetchone()[0]))
    if (actual_nodes, actual_edges) != (expected_nodes, expected_edges):
        raise RuntimeError(
            f"Graph counts differ: expected {expected_nodes} nodes / {expected_edges} edges, "
            f"got {actual_nodes} / {actual_edges}. Inspect the graph; do not reset automatically."
        )
    print(f"Done. case_graph is ready: {actual_nodes} case nodes, {actual_edges} unique REF edges.")

print("Next: python 05_build_search_indexes.py")
