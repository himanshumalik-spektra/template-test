"""The five research tools that the Contoso Legal agent can call.

Each function is decorated with @tool from Microsoft Agent Framework. The description
and the Annotated[..., Field(description=...)] metadata become the JSON schema that the
model reads to decide when, and with which arguments, to call the tool.

  1. keyword_case_search    BM25 full-text search            (pg_textsearch)
  2. semantic_case_search   vector search with filtering     (AI pipeline chunks + pg_diskann)
  3. precedent_graph_search citation graph traversal         (Apache AGE)
  4. case_analyst_extract   structured facts from opinions   (azure_ai.extract, in the database)
  5. get_weather_evidence   historical rainfall              (Open-Meteo archive API)

Each tool opens a new connection per call, so it reconnects to the new primary
automatically after a HorizonDB failover.

Adapted from Notebook 2 of github.com/microsoft/ignite26-LAB692 (MIT license).
"""
import json
from concurrent.futures import ThreadPoolExecutor, as_completed
from typing import Annotated, List, Literal, Optional

import psycopg
import requests
from agent_framework import tool
from pydantic import Field

from lab_config import BM25_INDEX, CHAT_MODEL, CHUNK_TABLE, DB_CONFIG, EMBED_MODEL, SOURCE_TABLE


# ---------------------------------------------------------------- Tool 1
@tool(description=(
    "BM25 full-text search over Washington case law opinions using pg_textsearch. "
    "Ranks results by BM25 relevance and supports optional filters by court level "
    "and minimum decision date. "
    "Use this first to surface canonical precedents by doctrine name or distinctive terms."
))
def keyword_case_search(
    query: Annotated[str, Field(
        description=(
            "Keyword query over case opinions. "
            "Examples: 'municipal liability flooding', "
            "'surface water drainage regrade', 'street drainage sewer'."
        )
    )],
    court_level: Annotated[Optional[str], Field(
        default=None,
        description=(
            "Optional filter: 'Washington Supreme Court' "
            "or 'Washington Court of Appeals'. None = both courts."
        ),
    )] = None,
    min_year: Annotated[Optional[int], Field(
        default=None,
        description="Optional filter: only return cases decided on or after this year."
    )] = None,
) -> str:
    print("keyword_case_search was called")
    print(f"  query={query!r}  court_level={court_level}  min_year={min_year}  limit=5")

    with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
        # pg_textsearch BM25: the <@> operator needs the query wrapped in
        # to_bm25query('<text>', '<bm25 index name>'). Lower score = more
        # relevant, so we ORDER BY ascending and take the top matches.
        where = []
        params = []
        if court_level:
            where.append("court_level = %s")
            params.append(court_level)
        if min_year:
            where.append("decision_date >= %s")
            params.append(f"{min_year}-01-01")

        where_sql = ("WHERE " + " AND ".join(where)) if where else ""

        cur.execute(
            f"""
            SELECT id, name, decision_date, court_level,
                   (opinion <@> to_bm25query(%s, %s)) AS score, opinion
            FROM cases
            {where_sql}
            ORDER BY opinion <@> to_bm25query(%s, %s)
            LIMIT 5;
            """,
            tuple([query, BM25_INDEX] + params + [query, BM25_INDEX]),
        )
        rows = cur.fetchall()

    if not rows:
        return "No matches"

    lines = []
    for case_id, name, decision_date, level, score, opinion in rows:
        snippet = (opinion or "").replace("\n", " ")[:300]
        lines.append(
            f"{case_id} | {decision_date} | {level} | score={score:.3f} | "
            f"{name}: {snippet}..."
        )
    return "\n".join(lines)


# ---------------------------------------------------------------- Tool 2
VALID_COURT_LEVELS = {"Washington Supreme Court", "Washington Court of Appeals", "Both"}


@tool(description=(
    "Semantic search over AI Pipeline opinion chunks using the registered lab-embedding "
    "model and DiskANN advanced filtering. Returns up to five unique cases, retaining each "
    "case's best matching chunk. court_level and min_year are required. Use court_level='Both' "
    "and min_year=1900 for broad retrieval. Union these ids with keyword_case_search ids before "
    "calling precedent_graph_search."
))
def semantic_case_search(
    query_text: Annotated[str, Field(
        description="Natural-language fact pattern or legal issue to search for."
    )],
    court_level: Annotated[Literal[
        "Washington Supreme Court", "Washington Court of Appeals", "Both"
    ], Field(
        description=(
            "Required court filter. Use 'Both' for both courts, or select one court level."
        ),
    )],
    min_year: Annotated[int, Field(
        description=(
            "Required minimum decision year. Pass 1900 for an effectively unbounded search."
        )
    )],
) -> str:
    print("semantic_case_search was called")
    print(
        f"  query_text={query_text!r}  court_level={court_level}  "
        f"min_year={min_year}  limit=5  advanced_filtering=ON"
    )

    if court_level not in VALID_COURT_LEVELS:
        return f"Invalid court_level {court_level!r}. Use one of: {sorted(VALID_COURT_LEVELS)}"

    where = [
        "k.embedding IS NOT NULL",
        "k.decision_date >= make_date(%(min_year)s, 1, 1)",
    ]
    params = {
        "query_text": query_text,
        "min_year": min_year,
        "candidate_limit": 100,
        "result_limit": 5,
        "model": EMBED_MODEL,
    }
    if court_level != "Both":
        where.append("k.court_level = %(court_level)s")
        params["court_level"] = court_level

    with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
        cur.execute("SET diskann.enable_filter_hook = 'true';")
        cur.execute("SET diskann.selectivity_min = '0.0';")
        cur.execute("SET diskann.selectivity_threshold = '1.0';")
        cur.execute("SET diskann.filtering_beta = 0.85;")
        cur.execute("SET diskann.l_value_is = 300;")

        cur.execute(
            f"""
            WITH query_embedding AS MATERIALIZED (
                SELECT azure_openai.create_embeddings(
                    deployment_name => %(model)s,
                    input => %(query_text)s
                )::vector AS value
            ),
            candidate_chunks AS MATERIALIZED (
                SELECT
                    k.doc_id,
                    k.chunk_index,
                    k.chunk_text,
                    k.embedding <=> (SELECT value FROM query_embedding) AS distance
                FROM {CHUNK_TABLE} AS k
                WHERE {' AND '.join(where)}
                ORDER BY k.embedding <=> (SELECT value FROM query_embedding)
                LIMIT %(candidate_limit)s
            ),
            best_chunk_per_case AS (
                SELECT DISTINCT ON (doc_id)
                    doc_id, chunk_index, chunk_text, distance
                FROM candidate_chunks
                ORDER BY doc_id, distance
            )
            SELECT
                c.id,
                c.name,
                c.decision_date,
                c.court_level,
                best.distance,
                best.chunk_index,
                best.chunk_text
            FROM best_chunk_per_case AS best
            JOIN {SOURCE_TABLE} AS c ON c.id = best.doc_id
            ORDER BY best.distance
            LIMIT %(result_limit)s;
            """,
            params,
        )
        rows = cur.fetchall()

    if not rows:
        return "No matches"

    lines = []
    for case_id, name, decision_date, level, distance, chunk_index, chunk_text in rows:
        snippet = (chunk_text or "").replace("\n", " ")[:300]
        lines.append(
            f"{case_id} | {decision_date} | {level} | distance={distance:.4f} | "
            f"chunk={chunk_index} | {name}: {snippet}..."
        )
    return "\n".join(lines)


# ---------------------------------------------------------------- Tool 3
@tool(description=(
    "Traverse the Washington case citation graph stored in Apache AGE (graph name: case_graph). "
    "Edges are (a)-[:REF]->(b) meaning 'a cites b'. "
    "Given input case ids (from keyword_case_search and semantic_case_search), "
    "returns the TOP 10 most relevant related precedent cases (by centrality score) via a "
    "2-hop bidirectional citation traversal (follows both 'cites' and 'cited-by' edges), "
    "enriched with metadata from the relational cases table. "
    "Washington Supreme Court cases are always boosted in the ranking as binding precedent."
))
def precedent_graph_search(
    input_case_ids: Annotated[List[int], Field(
        description=(
            "List of input case ids from Tool 1 and/or Tool 2. "
            "Pass the union of ids from both tools for best coverage."
        )
    )],
) -> str:
    # Cap the number of related cases returned, so Tool 4 (extract) doesn't
    # get flooded with low-relevance hits. We rank by `score` (see below)
    # and take the top N.
    TOP_K = 10

    # Court-weight boost for Washington Supreme Court (binding precedent).
    # Always applied — there is no opt-out, because binding precedent
    # should always outrank persuasive Court of Appeals authority when
    # path counts are otherwise comparable.
    SUPREME_COURT_BOOST = 2

    # Fixed traversal parameters — kept inside the function so the LLM
    # doesn't have to think about them and the lab demo stays consistent.
    #
    #   HOPS = 2  → up to cite-of-cite expansion. 1 would be direct
    #               citations only (often too narrow). 3 starts pulling
    #               in weakly-related cases and dramatically increases
    #               result size.
    #   DIRECTION = "both" → follow both outgoing edges (input cites prior
    #               authority) AND incoming edges (later cases cite the
    #               input). The union gives the most complete picture of
    #               the line of authority around the input cluster.
    HOPS = 2

    print("precedent_graph_search was called")
    print(f"  inputs={len(input_case_ids)}  direction=both  hops={HOPS}  top_k={TOP_K}  supreme_boost={SUPREME_COURT_BOOST}")

    if not input_case_ids:
        return "No input_case_ids provided."

    # Graph stores case_id as text property, created from temp_cases.data->>'id'
    # Your helper functions store it as text, so we compare using string literals.
    input_literals = ", ".join([f"'{int(i)}'" for i in sorted(set(input_case_ids))])

    # Build Cypher fragments for both directions of the REF edge.
    # REF direction: (a)-[:REF]->(b) means "a cites b"
    #   - "cites":    input -> authority          (outgoing from input)
    #   - "cited_by": later_case -> input         (incoming to input,
    #                                              traversed by matching
    #                                              (t)-[:REF*]->(s))
    # We always run both and aggregate path counts together.
    cypher_queries = [
        f"""
            SELECT * FROM cypher('case_graph', $$
                MATCH (s:case)-[:REF*1..{HOPS}]->(t:case)
                WHERE s.case_id IN [{input_literals}]
                RETURN t.case_id AS related_id, count(*) AS paths
            $$) AS (related_id agtype, paths agtype);
        """,
        f"""
            SELECT * FROM cypher('case_graph', $$
                MATCH (t:case)-[:REF*1..{HOPS}]->(s:case)
                WHERE s.case_id IN [{input_literals}]
                RETURN t.case_id AS related_id, count(*) AS paths
            $$) AS (related_id agtype, paths agtype);
        """,
    ]

    # Execute graph traversal and aggregate path counts.
    related_paths = {}  # related_id(int) -> paths(int)
    try:
        with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
            # AGE session setup            
            cur.execute("SET search_path = public, ag_catalog, \"$user\";")

            for q in cypher_queries:
                cur.execute(q)
                for related_id_ag, paths_ag in cur.fetchall():
                    # AGE returns agtype; psycopg gives it as Python str like '"123"' or '123'
                    rid_str = str(related_id_ag).strip('"')
                    if not rid_str.isdigit():
                        continue
                    rid = int(rid_str)

                    # Skip inputs in the related set; we only want expansions
                    if rid in input_case_ids:
                        continue

                    p = int(str(paths_ag).strip('"')) if str(paths_ag).strip('"').isdigit() else 1
                    related_paths[rid] = related_paths.get(rid, 0) + p

    except Exception as e:
        return f"Graph query failed. Is case_graph created and populated? Error: {e}"

    if not related_paths:
        return "No related cases found from the citation graph for the provided inputs."

    related_ids = list(related_paths.keys())

    # Enrich from relational table so Tool 4 can immediately extract from opinion text.
    # Also compute a simple ranking score: paths (centrality proxy) + court weighting.
    try:
        with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
            cur.execute(
                """
                SELECT id, name, decision_date, court_level, opinion
                FROM public.cases
                WHERE id = ANY(%s);
                """,
                (related_ids,)
            )
            rows = cur.fetchall()
    except Exception as e:
        return f"Failed to fetch case metadata from relational table. Error: {e}"

    # Court weighting: WA Supreme Court always gets the binding-precedent
    # boost; Court of Appeals (and anything else) gets 0.
    def court_weight(level: str) -> int:
        if level == "Washington Supreme Court":
            return SUPREME_COURT_BOOST
        return 0

    # ──────────────────────────────────────────────────────────────────
    # Score = paths + court_weight
    #
    #   paths        = count of distinct multi-hop citation paths from
    #                  any input to this case (a centrality proxy — more
    #                  paths = the case sits closer to the input cluster
    #                  in the citation graph).
    #   court_weight = +2 if Washington Supreme Court, else 0. Coarse
    #                  boost for binding precedent over Court of Appeals.
    #                  Always applied (no opt-out).
    #
    # Ties on `score` are broken by raw `paths`.
    # ──────────────────────────────────────────────────────────────────
    ranked = []
    for case_id, name, decision_date, court_level, opinion in rows:
        paths = related_paths.get(case_id, 0)
        score = paths + court_weight(court_level)
        snippet = (opinion or "").replace("\n", " ")[:240]
        ranked.append((score, paths, case_id, decision_date, court_level, name, snippet))

    ranked.sort(key=lambda x: (x[0], x[1]), reverse=True)

    # Keep only the top-K highest-scoring related cases. This bounds the
    # payload size handed off to Tool 4 (extract) and to the LLM context
    # window, while still keeping the most central / binding precedents.
    total_related = len(ranked)
    ranked = ranked[:TOP_K]

    print(f"  related_count_total={total_related}  returned_top_k={len(ranked)}")

    # Return a parseable, stable text format:
    # - first section: ids only (for Tool 4 handoff) — already trimmed to top-K
    # - second section: human-readable justification
    top_ids = [str(r[2]) for r in ranked]
    lines = []
    lines.append("RELATED_CASE_IDS: " + ", ".join(top_ids))
    lines.append("")
    lines.append(f"Related cases (top {len(ranked)} of {total_related}, ranked by score):")
    for score, paths, case_id, decision_date, court_level, name, snippet in ranked:
        lines.append(
            f"{case_id} | {decision_date} | {court_level} | paths={paths} | score={score} | {name}: {snippet}..."
        )

    return "\n".join(lines)


# ---------------------------------------------------------------- Tool 4
@tool(description=(
    "Extract structured legal facts from one or more case opinions using azure_ai.extract "
    "with the registered lab-chat alias. Returns JSON per case. Use after graph expansion."
))
def case_analyst_extract(
    case_ids: Annotated[List[int], Field(
        description=(
            "Case ids to analyze, typically from precedent_graph_search's RELATED_CASE_IDS."
        )
    )]
) -> str:
    print("case_analyst_extract was called")
    print(f"  case_ids={len(case_ids)}  model={CHAT_MODEL}")

    if not case_ids:
        return "CASE_BRIEFS_JSON: []"

    fields = ["holding", "issues", "statutes_cited", "disposition"]
    print(f"  fields={','.join(fields)}")
    max_opinion_chars = 1200

    with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
        cur.execute(
            f"""
            SELECT id, name, decision_date, court_level, opinion
            FROM {SOURCE_TABLE}
            WHERE id = ANY(%s);
            """,
            (case_ids,),
        )
        rows = cur.fetchall()

    if not rows:
        return "CASE_BRIEFS_JSON: []"

    extract_sql = "SELECT azure_ai.extract(%s::text, %s::text[], %s::text);"

    def _extract_one(row):
        case_id, name, decision_date, level, opinion = row
        try:
            with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
                cur.execute(
                    extract_sql,
                    ((opinion or "")[:max_opinion_chars], fields, CHAT_MODEL),
                )
                extracted = cur.fetchone()[0]
        except Exception as exc:
            extracted = {"error": "extraction_failed", "reason": str(exc)}

        return {
            "id": case_id,
            "name": name,
            "decision_date": str(decision_date),
            "court_level": level,
            "extracted": extracted,
        }

    with ThreadPoolExecutor(max_workers=len(rows)) as pool:
        futures = {pool.submit(_extract_one, row): row[0] for row in rows}
        results = []
        for future in as_completed(futures):
            card = future.result()
            results.append(card)
            safe_name = (card.get("name") or "").replace("|", "/")[:60]
            print(f"  extracted_case={card.get('id')}|{safe_name}", flush=True)

    id_order = {case_id: position for position, case_id in enumerate(case_ids)}
    results.sort(key=lambda card: id_order.get(card["id"], 1_000_000))
    return "CASE_BRIEFS_JSON: " + json.dumps(results, indent=2, default=str)


# ---------------------------------------------------------------- Tool 5
# Note the word "OPTIONAL" in the description plus the explicit list of
# trigger words (rain, weather, water, storms, flooding, drainage,
# precipitation). That sentence is the agent's user manual for *when*
# to call this tool. The LLM reads it and decides whether the user's
# question warrants pulling weather evidence at all.
@tool(description=(
    "Retrieve historical precipitation data for a location and date range to support "
    "weather-related legal claims (rain, flooding, storm damage, drainage disputes). "
    "Uses the Open-Meteo Archive API. This tool is OPTIONAL - only call it when the "
    "legal question involves rain, weather, water, storms, flooding, drainage, or precipitation."
))
def get_weather_evidence(
    # latitude / longitude / start_date are REQUIRED so the LLM has to
    # commit to a specific location and date before calling. end_date is
    # optional and defaults to start_date, which lets the model ask for
    # a single day without having to think about a range.
    latitude: Annotated[float, Field(
        description="Latitude of the location (WGS84). Example: 47.6062 for Seattle."
    )],
    longitude: Annotated[float, Field(
        description="Longitude of the location (WGS84). Example: -122.3321 for Seattle."
    )],
    start_date: Annotated[str, Field(
        description="Start date in YYYY-MM-DD format."
    )],
    end_date: Annotated[Optional[str], Field(
        default=None,
        description="End date in YYYY-MM-DD format. Defaults to start_date (single day)."
    )] = None,
) -> str:
    # Trace lines for the Gradio "Tool Trace" panel later in the notebook.
    print("get_weather_evidence was called")
    print(f"  lat={latitude}  lon={longitude}  start={start_date}  end={end_date or start_date}")

    # Single-day query convenience: if the model only supplied a start
    # date, treat the range as that one day.
    if end_date is None:
        end_date = start_date

    # Step 1: Build the Open-Meteo Archive API request.
    # Free, no API key required. We only ask for daily precipitation_sum
    # to keep the payload small and the LLM context window happy.
    url = "https://archive-api.open-meteo.com/v1/archive"
    params = {
        "latitude": latitude,
        "longitude": longitude,
        "start_date": start_date,
        "end_date": end_date,
        "daily": "precipitation_sum",
        "timezone": "UTC",
    }

    # Step 2: Fire the request with a 10-second timeout so a slow network
    # cannot stall the entire agent run. Any failure (timeout, HTTP error,
    # bad JSON) is caught and surfaced as a WEATHER_EVIDENCE_ERROR string
    # rather than a Python exception - the agent can then carry on with
    # what it already has from Tools 1-4.
    try:
        resp = requests.get(url, params=params, timeout=10)
        resp.raise_for_status()
        data = resp.json()
    except Exception as e:
        return f"WEATHER_EVIDENCE_ERROR: Failed to retrieve weather data: {e}"

    # Step 3: Parse the parallel arrays Open-Meteo returns (dates[] and
    # precipitation_sum[]). Defensive .get(...) chains so a malformed
    # response gracefully degrades to "no data" instead of crashing.
    dates = data.get("daily", {}).get("time", [])
    precip = data.get("daily", {}).get("precipitation_sum", [])

    if not dates:
        return "WEATHER_EVIDENCE: No data returned for the given parameters."

    # Step 4: Aggregate. None values are treated as zero so a single
    # missing day does not poison the total. We also count "days with
    # any rain" because it is a useful summary statistic for a brief.
    records = []
    total_mm = 0.0
    for d, p in zip(dates, precip):
        rain = p if p is not None else 0.0
        total_mm += rain
        records.append({"date": d, "precipitation_mm": rain})

    # Step 5: Build the summary payload. For short ranges we include
    # every daily record. For longer ranges (>14 days) we keep only the
    # first 7 and last 7 days plus the aggregate totals, so the JSON
    # stays small even for "the whole rainy season" style queries.
    summary = {
        "location": {"latitude": latitude, "longitude": longitude},
        "period": {"start": start_date, "end": end_date},
        "total_precipitation_mm": round(total_mm, 2),
        "days_with_rain": sum(1 for r in records if r["precipitation_mm"] > 0),
        "total_days": len(records),
        "daily_records": records if len(records) <= 14 else records[:7] + records[-7:],
    }

    # Stable header prefix so the agent (and the Gradio UI parser) can
    # pick this payload out of the conversation later, exactly like the
    # CASE_BRIEFS_JSON: header used by Tool 4.
    return "WEATHER_EVIDENCE_JSON: " + json.dumps(summary, ensure_ascii=False)


ALL_TOOLS = [
    keyword_case_search,
    semantic_case_search,
    precedent_graph_search,
    case_analyst_extract,
    get_weather_evidence,
]
